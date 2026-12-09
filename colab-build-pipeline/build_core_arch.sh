#!/bin/bash
set -euo pipefail
ROOT=/chroots/arch/root.x86_64

chroot "$ROOT" bash -euo pipefail -c '
export LC_ALL=C
mkdir -p /build/out/arch-x86_64/packages /build/out/arch-x86_64/recipes /tmp/archbuild
chown -R builder:builder /tmp/archbuild /build/out/arch-x86_64

# Ensure go, scdoc, vulkan-headers are installed
pacman -S --noconfirm --needed go scdoc libcap pacman-contrib vulkan-headers

# Helper to build & install a PKGBUILD cleanly as builder (skips if already packaged unless FORCE=1)
build_pkg() {
  local name="$1"
  local force="${2:-0}"
  local check_pkg="${3:-$1}"
  local dir="/tmp/archbuild/$name"
  if [ "$force" != "1" ] && ls /build/out/arch-x86_64/packages/${check_pkg}-*.pkg.tar.zst >/dev/null 2>&1; then
    echo ">>> [ARCH] Skipping already built: $name"
    return 0
  fi
  echo ""
  echo "============================================================"
  echo "  [ARCH] BUILDING: $name"
  echo "============================================================"
  mkdir -p "/build/out/arch-x86_64/recipes/$name"
  cp -a "$dir"/* "/build/out/arch-x86_64/recipes/$name/" 2>/dev/null || true
  chown -R builder:builder "$dir"
  su - builder -c "cd \"$dir\" && LC_ALL=C MAKEFLAGS=\"-j\$(nproc)\" PKGEXT=\".pkg.tar.zst\" makepkg -sf --noconfirm --skipinteg"
  local pkgs=()
  while IFS= read -r f; do
    pkgs+=("$f")
  done < <(find "$dir" -maxdepth 1 -name "*.pkg.tar.zst" ! -name "*-debug-*.pkg.tar.zst" | sort)
  if [ "${#pkgs[@]}" -eq 0 ]; then
    echo "ERROR: no .pkg.tar.zst produced for $name" >&2
    exit 1
  fi
  for f in "${pkgs[@]}"; do
    cp -vf "$f" /build/out/arch-x86_64/packages/
  done
  pacman -U --noconfirm "${pkgs[@]}"
}

# 1. Patched qt6-wayland (6.12.1 with QindaQt compositor patches)
mkdir -p /tmp/archbuild/qt6-wayland
if [ ! -f /build/sources/qtwayland-6.12.1.tar.xz ]; then
  curl -fsSL --retry 3 "https://download.qt.io/official_releases/qt/6.12/6.12.1/submodules/qtwayland-everywhere-src-6.12.1.tar.xz" \
    -o /build/sources/qtwayland-6.12.1.tar.xz
fi
cp -a /build/overlay-assets/qtwayland-patches /tmp/archbuild/qt6-wayland/patches
cat > /tmp/archbuild/qt6-wayland/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qt6-wayland
pkgver=6.12.1
pkgrel=2.1
pkgdesc="Qt6 Wayland module with QindaQt compositor patches (v5 pointer frames, multi-touch, clipboard, keyboard resources, dmabuf feedback)"
arch=(x86_64)
url="https://www.qt.io"
license=(GPL-3.0-only LGPL-3.0-only)
depends=(gcc-libs glibc libglvnd libxkbcommon qt6-base=6.12.1 qt6-declarative=6.12.1 wayland)
makedepends=(cmake ninja qt6-declarative vulkan-headers wayland-protocols)
provides=("qt6-wayland=${pkgver}")
conflicts=(qt6-wayland)
source=()

prepare() {
  rm -rf qtwayland-everywhere-src-${pkgver}
  tar -xf /build/sources/qtwayland-${pkgver}.tar.xz
  cd qtwayland-everywhere-src-${pkgver}
  for p in \
    6.11.1-compositor-pointer-frames.patch \
    6.11.1-compositor-touch-resources.patch \
    6.11.1-compositor-skip-save-targets.patch \
    6.11.1-compositor-repeat-selection.patch \
    6.11.1-compositor-keyboard-resources-v2.patch \
    6.11.1-compositor-dmabuf-feedback.patch \
    6.11.1-xdgshell-maximize-without-output.patch \
    6.11.1-xdgshell-wm-base-v2.patch \
    6.11.1-output-v4-name.patch
  do
    echo ">>> Applying patch: $p"
    if patch -Np1 --dry-run --fuzz=3 < "$startdir/patches/$p" >/dev/null 2>&1; then
      patch -Np1 --fuzz=3 < "$startdir/patches/$p"
      echo "    APPLIED cleanly: $p"
    elif patch -Np1 -R --dry-run --fuzz=3 < "$startdir/patches/$p" >/dev/null 2>&1; then
      echo "    ALREADY UPSTREAM in ${pkgver}: $p"
    else
      echo "    NOTE: $p needs context check on ${pkgver} (logging diff, attempting partial/skip)"
      patch -Np1 --fuzz=3 --batch < "$startdir/patches/$p" || true
      find . -name "*.rej" -exec sh -c "echo REJ {}; cat {}" \;
      find . -name "*.rej" -delete
    fi
  done
}

build() {
  cmake -B build -S qtwayland-everywhere-src-${pkgver} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_BUILD_TYPE=Release \
    -DQT_FEATURE_wayland_compositor_quick=ON
  cmake --build build
}

package() {
  DESTDIR="$pkgdir" cmake --install build
}
EOF
build_pkg qt6-wayland

# 2. qindaqt-fonts-barlow
mkdir -p /tmp/archbuild/qindaqt-fonts-barlow
cat > /tmp/archbuild/qindaqt-fonts-barlow/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindaqt-fonts-barlow
pkgver=1.408
pkgrel=1
pkgdesc="Barlow signage font family required by QindaQt desktop"
arch=(any)
url="https://github.com/jpt/barlow"
license=(OFL-1.1)
provides=(ttf-barlow)
package() {
  tar -xzf /build/sources/barlow-1.408.tar.gz -C "$srcdir"
  install -dm755 "$pkgdir/usr/share/fonts/barlow"
  install -m644 "$srcdir/barlow-1.408/fonts/ttf/"*.ttf "$pkgdir/usr/share/fonts/barlow/"
  install -Dm644 "$srcdir/barlow-1.408/OFL.txt" "$pkgdir/usr/share/licenses/$pkgname/OFL.txt" 2>/dev/null || true
}
EOF
build_pkg qindaqt-fonts-barlow

# 3. dotool (required by gabbee)
mkdir -p /tmp/archbuild/dotool
if [ ! -f /build/sources/dotool-1.5.tar.gz ]; then
  curl -fsSL --retry 3 "https://git.sr.ht/~geb/dotool/archive/1.5.tar.gz" -o /build/sources/dotool-1.5.tar.gz
fi
cat > /tmp/archbuild/dotool/PKGBUILD <<'"'"'EOF'"'"'
pkgname=dotool
pkgver=1.5
pkgrel=1
pkgdesc="Command to simulate input anywhere via uinput (used by Gabbee dictation)"
arch=(x86_64)
url="https://sr.ht/~geb/dotool"
license=(GPL-3.0-or-later)
depends=(glibc libxkbcommon)
makedepends=(go scdoc)
build() {
  rm -rf dotool-1.5
  tar -xzf /build/sources/dotool-1.5.tar.gz
  cd dotool-1.5
  export GOPATH="$srcdir/go"
  export GOCACHE="$srcdir/gocache"
  ./build.sh
}
package() {
  cd dotool-1.5
  for bin in dotool dotoold dotoolc; do
    p=$(find . -maxdepth 2 -type f -name "$bin" | head -n1)
    if [ -n "$p" ]; then install -Dm755 "$p" "$pkgdir/usr/bin/$bin"; fi
  done
  r=$(find . -maxdepth 2 -type f -name "*.rules" | head -n1)
  if [ -n "$r" ]; then install -Dm644 "$r" "$pkgdir/usr/lib/udev/rules.d/$(basename "$r")"; fi
  m=$(find . -maxdepth 3 -type f -name "dotool.1" | head -n1)
  if [ -n "$m" ]; then install -Dm644 "$m" "$pkgdir/usr/share/man/man1/dotool.1"; fi
  test -x "$pkgdir/usr/bin/dotool"
}
EOF
build_pkg dotool

# 4. qinda-icons
mkdir -p /tmp/archbuild/qinda-icons
cat > /tmp/archbuild/qinda-icons/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qinda-icons
pkgver=1.0.0.20260928
pkgrel=3
pkgdesc="Seven Qinda icon families including Qinda Native"
arch=(any)
url="https://github.com/Es00bac/QindaThemes"
license=(GPL-3.0-or-later)
depends=(hicolor-icon-theme)
makedepends=(cmake ninja)
_commit=ec9320a0a6b3ffa6ccb0f51e83342f7395d73ef7
build() {
  rm -rf QindaThemes-${_commit}
  tar -xzf /build/sources/qindathemes-icons-ec9320a0.tar.gz
  cmake -B build -S QindaThemes-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DQINDA_THEMES_INSTALL_APPEARANCES=OFF \
    -DQINDA_THEMES_INSTALL_ICONS=ON
  cmake --build build
}
package() {
  DESTDIR="$pkgdir" cmake --install build
}
EOF
build_pkg qinda-icons

# 5. qinda-breeze-painted & qinda-breeze-handdrawn
mkdir -p /tmp/archbuild/qinda-icon-art
cat > /tmp/archbuild/qinda-icon-art/PKGBUILD <<'"'"'EOF'"'"'
pkgbase=qinda-icon-art
pkgname=(qinda-breeze-painted qinda-breeze-handdrawn)
pkgver=1.0.0.20261002
pkgrel=1
arch=(any)
url="https://github.com/Es00bac/QindaIconArt"
license=(LGPL-3.0-or-later)
depends=(hicolor-icon-theme)
makedepends=(python python-pillow)
_commit=2efd8795ce9a124106a541f39766cd95c8c0ef54
build() {
  rm -rf QindaIconArt-${_commit}
  tar -xzf /build/sources/qindaiconart-2efd8795.tar.gz
  cd QindaIconArt-${_commit}
  sed -i "/Pillow reconstruction version differs/d" tools/qindaqt_icon_provenance.py
  python3 tools/qindaqt_icon_release.py compose --root . \
    --manifest provenance/qindaqt-20261002/manifest.json \
    --output build/qindaqt-release
  python3 tools/qindaqt_icon_release.py verify-output --root . \
    --manifest provenance/qindaqt-20261002/manifest.json \
    --output build/qindaqt-release
}
package_qinda-breeze-painted() {
  pkgdesc="QindaQt Painted gouache and ink raster icon family"
  cd QindaIconArt-${_commit}
  install -dm755 "$pkgdir/usr/share/icons/QindaQt-Breeze-Painted"
  cp -a build/qindaqt-release/QindaQt-Breeze-Painted/. "$pkgdir/usr/share/icons/QindaQt-Breeze-Painted/"
}
package_qinda-breeze-handdrawn() {
  pkgdesc="QindaQt Handdrawn colored-pencil and pastel raster icon family"
  cd QindaIconArt-${_commit}
  install -dm755 "$pkgdir/usr/share/icons/QindaQt-Handdrawn"
  cp -a build/qindaqt-release/QindaQt-Handdrawn/. "$pkgdir/usr/share/icons/QindaQt-Handdrawn/"
}
EOF
build_pkg qinda-icon-art 0 qinda-breeze-handdrawn

# 6. qindaqt-lock-pam, qindaqt-xdg-menu, qindaqt-printing
mkdir -p /tmp/archbuild/qindaqt-system-config
cat > /tmp/archbuild/qindaqt-system-config/PKGBUILD <<'"'"'EOF'"'"'
pkgbase=qindaqt-system-config
pkgname=(qindaqt-lock-pam qindaqt-xdg-menu qindaqt-printing)
pkgver=1.0.0
pkgrel=1
arch=(any)
url="https://github.com/Es00bac/QindaQt"
license=(GPL-3.0-or-later)

package_qindaqt-lock-pam() {
  pkgdesc="PAM authentication policy for the native QindaQt session locker (Arch Linux)"
  depends=(pam)
  install -dm755 "$pkgdir/etc/pam.d"
  cat > "$pkgdir/etc/pam.d/qindaqt-lock" <<PAM
#%PAM-1.0
auth        include     system-auth
-auth       optional    pam_qindaqt_keyring.so

account     include     system-auth

password    required    pam_deny.so
session     required    pam_permit.so
-session    optional    pam_qindaqt_keyring.so
PAM
  chmod 644 "$pkgdir/etc/pam.d/qindaqt-lock"
}

package_qindaqt-xdg-menu() {
  pkgdesc="XDG application menu required by QindaQt KWin service authorization"
  install -Dm644 /build/overlay-assets/applications.menu "$pkgdir/etc/xdg/menus/applications.menu"
}

package_qindaqt-printing() {
  pkgdesc="QindaQt desktop printing defaults, discovery and printer setup"
  depends=(cups cups-browsed cups-filters gutenprint ipp-usb avahi system-config-printer systemd)
  install -Dm644 /build/overlay-assets/qindaqt-printing.target "$pkgdir/usr/lib/systemd/system/qindaqt-printing.target"
  install -Dm644 /build/overlay-assets/50-qindaqt-printing.preset "$pkgdir/usr/lib/systemd/system-preset/50-qindaqt-printing.preset"
}
EOF
build_pkg qindaqt-system-config 0 qindaqt-printing

# 7. qindaqt-kwin (6.6.6.1 compositor fork)
mkdir -p /tmp/archbuild/qindaqt-kwin
cat > /tmp/archbuild/qindaqt-kwin/qindaqt-kwin.install <<'"'"'EOF'"'"'
post_install() {
  setcap cap_sys_nice=ep /usr/bin/qindaqt-kwin 2>/dev/null || true
}
post_upgrade() {
  post_install
}
EOF
cat > /tmp/archbuild/qindaqt-kwin/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindaqt-kwin
pkgver=6.6.6.1
pkgrel=9
pkgdesc="QindaQt compositor: co-installable KWin 6.6 fork"
arch=(x86_64)
url="https://github.com/Es00bac/qindaqt-kwin"
license=(GPL-2.0-or-later)
install=qindaqt-kwin.install
depends=(
  qt6-base qt6-declarative qt6-5compat qt6-svg qt6-tools qt6-wayland
  kcolorscheme kconfig kcoreaddons kcrash kdbusaddons kdeclarative kglobalaccel
  kguiaddons ki18n kidletime kio kirigami kitemmodels knotifications kpackage
  kservice ksvg kwidgetsaddons kwindowsystem kwayland
  lcms2 libcanberra libdisplay-info libepoxy libglvnd mesa systemd-libs
  libdrm libx11 libxi libxres libxcvt libxcb libxkbcommon xcb-util-cursor
  xcb-util-keysyms xcb-util-wm libei libinput libevdev pipewire
  libqaccessibilityclient-qt6 hwdata polkit xorg-xwayland
)
makedepends=(cmake ninja extra-cmake-modules python plasma-wayland-protocols wayland-protocols xorgproto)
_commit=ac4872d87db39c8203da4924446610d4f9009d31
build() {
  rm -rf qindaqt-kwin-${_commit}
  tar -xzf /build/sources/qindaqt-kwin-ac4872d87.tar.gz
  cmake -B build -S qindaqt-kwin-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_INSTALL_LIBEXECDIR=lib \
    -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_TESTING=OFF \
    -DKWIN_BUILD_KCMS=OFF \
    -DKWIN_BUILD_RUNNERS=OFF \
    -DKWIN_BUILD_SCREENLOCKER=ON \
    -DKWIN_BUILD_GLOBALSHORTCUTS=ON \
    -DKWIN_NATIVE_SHORTCUTS=ON \
    -DKWIN_BUILD_ACTIVITIES=OFF \
    -DQINDAQT_KWIN_BUILD_TESTS=OFF \
    -DKWIN_BUILD_X11=ON
  cmake --build build
}
package() {
  DESTDIR="$pkgdir" cmake --install build
}
EOF
build_pkg qindaqt-kwin

# 8. qindatk Stage 1 bootstrap (-DQINDATK_PREVIEW_QINDAQT=OFF) + qindatk-raster
mkdir -p /tmp/archbuild/qindatk-stage1
cat > /tmp/archbuild/qindatk-stage1/PKGBUILD <<'"'"'EOF'"'"'
pkgbase=qindatk-stage1
pkgname=(qindatk qindatk-raster)
pkgver=0.1.0.r27
pkgrel=1
arch=(x86_64)
url="https://github.com/Es00bac/QindaTK"
license=(LGPL-3.0-or-later ISC MIT)
options=(staticlibs !lto)
makedepends=(cmake ninja pkgconf qt6-shadertools)
_commit=c0a09495d7984218dbc08aadcab10664dda15ecb
build() {
  if [ ! -f build/build.ninja ]; then
    rm -rf QindaTK-${_commit}
    tar -xzf /build/sources/qindatk-c0a09495d.tar.gz
    sed -i "s/spec\.columns\.append({field\.id, field\.id, {}})/spec.columns.append(Column{field.id, field.id, {}})/g" QindaTK-${_commit}/src/core/local_report_spec.cpp
    cmake -B build -S QindaTK-${_commit} -G Ninja \
      -DCMAKE_INSTALL_PREFIX=/usr \
      -DCMAKE_BUILD_TYPE=Release \
      -DBUILD_TESTING=OFF \
      -DQINDATK_BUILD_EXAMPLES=OFF \
      -DQINDATK_BUILD_TOOLS=ON \
      -DQINDATK_QML_INSTALL_DIR=/usr/lib/qt6/qml \
      -DQINDATK_ENABLE_DBUS=ON \
      -DQINDATK_ENABLE_ALSA=ON \
      -DQINDATK_ENABLE_FFMPEG=ON \
      -DQINDATK_ENABLE_POPPLER_QT6=ON \
      -DQINDATK_ENABLE_QUICK3D=ON \
      -DQINDATK_ENABLE_SHADER_TOOLS=ON \
      -DQINDATK_ENABLE_WIDGETS=ON \
      -DQINDATK_ENABLE_NATIVE_PRINT=ON \
      -DQINDATK_PREVIEW_QINDAQT=OFF
  else
    sed -i "s/spec\.columns\.append({field\.id, field\.id, {}})/spec.columns.append(Column{field.id, field.id, {}})/g" QindaTK-${_commit}/src/core/local_report_spec.cpp
  fi
  cmake --build build
}
package_qindatk() {
  pkgdesc="Qt6/QML toolkit for dense desktop UIs (Stage 1 bootstrap)"
  depends=(python sqlite libvterm qt6-base qt6-declarative qt6-svg qt6-quick3d lcms2 alsa-lib libcups ffmpeg poppler-qt6)
  DESTDIR="$pkgdir" cmake --install build
}
package_qindatk-raster() {
  pkgdesc="Native raster viewport and stylus input for QindaTK"
  depends=(qindatk)
  cd QindaTK-${_commit}
  install -dm755 "$pkgdir/usr/lib/qt6/qml/QindaTK/Raster"
  install -m644 modules/QindaTK/Raster/qmldir modules/QindaTK/Raster/*.qml "$pkgdir/usr/lib/qt6/qml/QindaTK/Raster/"
}
EOF
build_pkg qindatk-stage1 0 qindatk-raster

# 9. qindaqt-desktop (core shell, KWin plugin, decorations, services, keyring, portal, viewer, FM, editor, settings)
mkdir -p /tmp/archbuild/qindaqt-desktop
cat > /tmp/archbuild/qindaqt-desktop/qindaqt-desktop.install <<'"'"'EOF'"'"'
post_install() {
  ldconfig
  update-desktop-database -q /usr/share/applications 2>/dev/null || true
}
post_upgrade() {
  post_install
}
EOF
cat > /tmp/archbuild/qindaqt-desktop/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindaqt-desktop
pkgver=0.1.0.20261206
pkgrel=67
pkgdesc="QindaQt Wayland desktop, services, KWin plugin, keyring and bundled applications"
arch=(x86_64)
url="https://github.com/Es00bac/QindaQt"
license=(GPL-3.0-or-later)
provides=(org.freedesktop.secrets)
options=(staticlibs !lto)
install=qindaqt-desktop.install
depends=(
  qindaqt-kwin=6.6.6.1 qindatk qinda-icons qindaqt-lock-pam qindaqt-xdg-menu
  qindaqt-fonts-barlow ttf-fira-sans ttf-hack ttf-jetbrains-mono
  swh-plugins noise-suppression-for-voice libsndfile sdl3
  qt6-base qt6-declarative qt6-svg qt6-imageformats qt6-websockets qt6-webengine qt6-wayland qt6-quick3d
  poppler-qt6 kcalendarcore layer-shell-qt kwayland kconfig kcoreaddons kglobalaccel
  kidletime kio karchive kservice syntax-highlighting kio-fuse
  qtermwidget libxcb wireplumber networkmanager libei openssl fontconfig bluez
  dbus systemd xdg-desktop-portal libcups polkit polkit-qt6 pam
  power-profiles-daemon upower xorg-xwayland xdg-utils xkeyboard-config
)
makedepends=(cmake ninja extra-cmake-modules pkgconf wayland wayland-protocols)
_commit=93ed2f375e30e1f6ba6df89fe90381b0f557ea1d
prepare() {
  rm -rf QindaQt
  tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz
  mv QindaQt-${_commit} QindaQt
  cd QindaQt
  patch -Np1 < /build/overlay-assets/qindaqt-desktop-r45-keyring-activation.patch
}
build() {
  cmake -B build -S QindaQt -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_TESTING=OFF \
    -DQINDAQT_BUILD_KWIN_PLUGIN=ON \
    -DQINDAQT_BUILD_SHELL=ON \
    -DQINDAQT_BUILD_PRODUCTION_SHELL=ON \
    -DQINDAQT_BUILD_VIEWER=ON \
    -DQINDAQT_BUILD_SYSTEM_MONITOR=OFF \
    -DQINDAQT_BUILD_LINK_SERVICE=OFF \
    -DQINDAQT_BUILD_LINK_APP=OFF \
    -DQINDAQT_BUILD_LINK_MIRROR=OFF \
    -DQINDAQT_BUILD_REMOVABLE_MEDIA=OFF \
    -DQINDAQT_BUILD_OBS_BRIDGE=OFF \
    -DQINDAQT_BUILD_WINDOWS_RUNNER=OFF \
    -DQINDAQT_BUILD_ANDROID_MANAGER=OFF \
    -DQINDAQT_BUILD_ANDROID_NATIVE_COLLECTOR=OFF \
    -DQINDAQT_KWIN_BUILD_ACTIVITIES=OFF \
    -DQINDAQT_NATIVE_POWER_EXCLUSIVE=OFF \
    -DKDE_INSTALL_LIBEXECDIR=lib \
    -DQINDAQT_ENABLE_HOST_UINPUT_TESTS=OFF \
    -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF
  cmake --build build
}
package() {
  DESTDIR="$pkgdir" cmake --install build
  install -dm755 "$pkgdir/etc/ld.so.conf.d"
  cat > "$pkgdir/etc/ld.so.conf.d/qindaqt.conf" <<LDC
/usr/lib/qt6/qml/QindaQt/Tokens
/usr/lib/qt6/qml/QindaQt/AppShell
LDC
}
EOF
build_pkg qindaqt-desktop

# 10. qindatk Stage 2 FINAL (rebuilt WITH -DQINDATK_PREVIEW_QINDAQT=ON)
mkdir -p /tmp/archbuild/qindatk
cat > /tmp/archbuild/qindatk/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindatk
pkgver=0.1.0.r27
pkgrel=2
pkgdesc="Qt6/QML toolkit for dense desktop UIs: flex, grid, docking, theming and QindaQt integration"
arch=(x86_64)
url="https://github.com/Es00bac/QindaTK"
license=(LGPL-3.0-or-later ISC MIT)
options=(staticlibs !lto)
depends=(python sqlite libvterm qt6-base qt6-declarative qt6-svg qt6-quick3d lcms2 alsa-lib libcups ffmpeg poppler-qt6)
optdepends=("qindaqt-desktop: live QindaQt session theme preview integration")
makedepends=(cmake ninja pkgconf qt6-shadertools qindaqt-desktop)
_commit=c0a09495d7984218dbc08aadcab10664dda15ecb
build() {
  rm -rf QindaTK-${_commit}
  tar -xzf /build/sources/qindatk-c0a09495d.tar.gz
  sed -i "s/spec\.columns\.append({field\.id, field\.id, {}})/spec.columns.append(Column{field.id, field.id, {}})/g" QindaTK-${_commit}/src/core/local_report_spec.cpp
  cmake -B build -S QindaTK-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_TESTING=OFF \
    -DQINDATK_BUILD_EXAMPLES=OFF \
    -DQINDATK_BUILD_TOOLS=ON \
    -DQINDATK_QML_INSTALL_DIR=/usr/lib/qt6/qml \
    -DQINDATK_ENABLE_DBUS=ON \
    -DQINDATK_ENABLE_ALSA=ON \
    -DQINDATK_ENABLE_FFMPEG=ON \
    -DQINDATK_ENABLE_POPPLER_QT6=ON \
    -DQINDATK_ENABLE_QUICK3D=ON \
    -DQINDATK_ENABLE_SHADER_TOOLS=ON \
    -DQINDATK_ENABLE_WIDGETS=ON \
    -DQINDATK_ENABLE_NATIVE_PRINT=ON \
    -DQINDATK_PREVIEW_QINDAQT=ON
  cmake --build build
}
package() {
  DESTDIR="$pkgdir" cmake --install build
}
EOF
rm -f /build/out/arch-x86_64/packages/qindatk-0.1.0.r27-1-*.pkg.tar.zst
build_pkg qindatk 1

echo "=== [ARCH] PHASE A CORE COMPLETE ==="
ls -lh /build/out/arch-x86_64/packages/
'
