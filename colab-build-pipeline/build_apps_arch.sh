#!/bin/bash
set -euo pipefail
ROOT=/chroots/arch/root.x86_64

chroot "$ROOT" bash -euo pipefail -c '
export LC_ALL=C
mkdir -p /build/out/arch-x86_64/packages /build/out/arch-x86_64/recipes /tmp/archbuild
pacman -S --noconfirm --needed python-adblock noise-suppression-for-voice wqy-microhei 7zip android-tools libreoffice-fresh python-pyqt6 python-dotenv python-requests python-websockets python-secretstorage python-jeepney python-dbus python-gobject wl-clipboard ibus libcanberra nftables sddm || true

build_pkg() {
  local name="$1"
  local dir="/tmp/archbuild/$name"
  if ls /build/out/arch-x86_64/packages/${name}-*.pkg.tar.zst >/dev/null 2>&1; then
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

# 1. qindaqt-system-monitor
mkdir -p /tmp/archbuild/qindaqt-system-monitor
cat > /tmp/archbuild/qindaqt-system-monitor/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindaqt-system-monitor
pkgver=0.1.0.20261116
pkgrel=2
pkgdesc="QindaQt system monitor: dense QindaTK dashboard with detachable panels"
arch=(x86_64)
url="https://github.com/Es00bac/QindaQt"
license=(GPL-3.0-or-later)
depends=(qindaqt-desktop qindatk qt6-base qt6-declarative qt6-svg fontconfig)
_commit=93ed2f375e30e1f6ba6df89fe90381b0f557ea1d
build() {
  rm -rf QindaQt-${_commit}
  tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz
  cmake -B build -S QindaQt-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF \
    -DQINDAQT_BUILD_SHELL=OFF -DQINDAQT_BUILD_PRODUCTION_SHELL=OFF -DQINDAQT_BUILD_KWIN_PLUGIN=OFF \
    -DQINDAQT_BUILD_VIEWER=OFF -DQINDAQT_BUILD_SYSTEM_MONITOR=ON \
    -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF -DKDE_INSTALL_LIBEXECDIR=lib
  cmake --build build --target qindaqt-system-monitor
}
package() {
  DESTDIR="$pkgdir" cmake --install build --component SystemMonitor
}
EOF
build_pkg qindaqt-system-monitor

# 2. qindaqt-removable-media
mkdir -p /tmp/archbuild/qindaqt-removable-media
cat > /tmp/archbuild/qindaqt-removable-media/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindaqt-removable-media
pkgver=0.1.0.20261115
pkgrel=2
pkgdesc="QindaQt graphical removable-media prompts, mounting and safe removal"
arch=(x86_64)
url="https://github.com/Es00bac/QindaQt"
license=(GPL-3.0-or-later)
depends=(qindaqt-desktop qt6-base qt6-declarative udisks2 dosfstools exfatprogs e2fsprogs)
_commit=93ed2f375e30e1f6ba6df89fe90381b0f557ea1d
build() {
  rm -rf QindaQt-${_commit}
  tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz
  cmake -B build -S QindaQt-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF \
    -DKDE_INSTALL_LIBEXECDIR=lib \
    -DQINDAQT_BUILD_KWIN_PLUGIN=OFF -DQINDAQT_BUILD_SHELL=OFF -DQINDAQT_BUILD_PRODUCTION_SHELL=OFF \
    -DQINDAQT_BUILD_VIEWER=OFF -DQINDAQT_BUILD_SYSTEM_MONITOR=OFF \
    -DQINDAQT_BUILD_QINDALUTRIS=OFF -DQINDAQT_BUILD_OBS_BRIDGE=OFF \
    -DQINDAQT_BUILD_REMOVABLE_MEDIA=ON -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF
  cmake --build build --target qindaqt-removable-media
}
package() {
  DESTDIR="$pkgdir" cmake --install build --component RemovableMedia
  install -Dm644 /build/overlay-assets/qindaqt-removable-media.desktop \
    "$pkgdir/etc/xdg/autostart/qindaqt-removable-media.desktop"
}
EOF
build_pkg qindaqt-removable-media

# 3. qindalink
mkdir -p /tmp/archbuild/qindalink
cat > /tmp/archbuild/qindalink/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindalink
pkgver=0.1.0.20261116
pkgrel=1
pkgdesc="QindaLink: phone companion for QindaQt desktop (messages, notifications, apps, mirror)"
arch=(x86_64)
url="https://github.com/Es00bac/QindaQt"
license=(GPL-3.0-or-later)
depends=(qindaqt-desktop qindatk ffmpeg android-tools openssl qt6-base qt6-declarative qt6-svg fontconfig dbus systemd)
_commit=93ed2f375e30e1f6ba6df89fe90381b0f557ea1d
build() {
  rm -rf QindaQt-${_commit}
  tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz
  sed -i "s|X509_NAME \*name = X509_get_subject_name(cert\.get());|X509_NAME *name = X509_NAME_new();|; s|X509_set_issuer_name(cert\.get(), name);|X509_set_subject_name(cert.get(), name); X509_set_issuer_name(cert.get(), name); X509_NAME_free(name);|" QindaQt-${_commit}/src/services/link_transport/src/identity.cpp
  cmake -B build -S QindaQt-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF \
    -DQINDAQT_BUILD_KWIN_PLUGIN=OFF -DQINDAQT_BUILD_SHELL=OFF -DQINDAQT_BUILD_PRODUCTION_SHELL=OFF \
    -DQINDAQT_BUILD_VIEWER=OFF -DQINDAQT_BUILD_SYSTEM_MONITOR=OFF -DQINDAQT_BUILD_REMOVABLE_MEDIA=OFF \
    -DQINDAQT_BUILD_OBS_BRIDGE=OFF -DQINDAQT_BUILD_WINDOWS_RUNNER=OFF \
    -DQINDAQT_BUILD_ANDROID_MANAGER=OFF -DQINDAQT_BUILD_ANDROID_NATIVE_COLLECTOR=OFF \
    -DQINDAQT_BUILD_LINK_SERVICE=ON -DQINDAQT_BUILD_LINK_APP=ON -DQINDAQT_BUILD_LINK_MIRROR=ON \
    -DKDE_INSTALL_LIBEXECDIR=lib -DQINDAQT_ENABLE_HOST_UINPUT_TESTS=OFF -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF
  cmake --build build --target qindaqt-link-service qindaqt-link qindaqt-link-mirror
}
package() {
  for comp in QindaQtLink QindaLinkApp LinkMirror; do
    DESTDIR="$pkgdir" cmake --install build --component "$comp"
  done
  rm -rf "$pkgdir"/usr/include/qindaqt/services/link_* "$pkgdir"/usr/lib/libqindaqt_link_*.a 2>/dev/null || true
  rmdir --ignore-fail-on-non-empty -p "$pkgdir/usr/include/qindaqt/services" 2>/dev/null || true
}
EOF
build_pkg qindalink

# 4. qinda-seven
mkdir -p /tmp/archbuild/qinda-seven
cat > /tmp/archbuild/qinda-seven/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qinda-seven
pkgver=1.0.0.20260928
pkgrel=3
pkgdesc="Seven QindaQt themes with paired decorations and KDE color schemes"
arch=(any)
url="https://github.com/Es00bac/QindaThemes"
license=(custom)
depends=(qindaqt-desktop qinda-icons)
_commit=7387de435541c29db07a455fb045ab1c8946a953
build() {
  rm -rf QindaThemes-${_commit}
  tar -xzf /build/sources/qindathemes-seven-7387de43.tar.gz
  cmake -B build -S QindaThemes-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr -DQINDA_THEMES_INSTALL_APPEARANCES=ON -DQINDA_THEMES_INSTALL_ICONS=OFF
  cmake --build build
}
package() {
  DESTDIR="$pkgdir" cmake --install build
}
EOF
build_pkg qinda-seven

# 5. qqterm (QQ_Term 0.4.0)
mkdir -p /tmp/archbuild/qqterm
cat > /tmp/archbuild/qqterm/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qqterm
pkgver=0.4.0
pkgrel=1
pkgdesc="QQ_Term - QindaTK terminal for the QindaQt desktop"
arch=(x86_64)
url="https://github.com/Es00bac/QindaQt_Apps"
license=(GPL-3.0-or-later)
depends=(qindaqt-desktop qindatk qt6-base qt6-declarative kwindowsystem wqy-microhei)
_commit=215554ed20982ae9419884176376f693ce1d5272
build() {
  rm -rf QindaQt_Apps-${_commit}
  tar -xzf /build/sources/qqterm-215554ed2.tar.gz
  cmake -B build -S QindaQt_Apps-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
  cmake --build build
}
package() {
  DESTDIR="$pkgdir" cmake --install build
}
EOF
build_pkg qqterm

# 6. qqmpv
mkdir -p /tmp/archbuild/qqmpv
cat > /tmp/archbuild/qqmpv/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qqmpv
pkgver=0.1.0.20260920
pkgrel=1
pkgdesc="QindaMPV media player with QindaTK UI and QindaQt global menus"
arch=(x86_64)
url="https://github.com/Es00bac/QindaMPV"
license=(GPL-3.0-or-later)
depends=(qindaqt-desktop qindatk qt6-base qt6-declarative mpv)
_commit=26552d25069cc88ecc604223678000076a84aa3e
build() {
  rm -rf QindaMPV-${_commit}
  tar -xzf /build/sources/qindampv-26552d25.tar.gz
  cmake -B build -S QindaMPV-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
  cmake --build build
}
package() {
  DESTDIR="$pkgdir" cmake --install build
}
EOF
build_pkg qqmpv

# 7. qindaarchive
mkdir -p /tmp/archbuild/qindaarchive
cat > /tmp/archbuild/qindaarchive/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindaarchive
pkgver=0.1.2
pkgrel=1
pkgdesc="Native QindaTK archive manager for ZIP, 7z, RAR, tar and more"
arch=(x86_64)
url="https://github.com/Es00bac/QindaArchive"
license=(LGPL-3.0-or-later)
depends=(qindatk qt6-base qt6-declarative libarchive 7zip)
optdepends=("unrar: RAR read support" "squashfs-tools: SquashFS/AppImage support" "cabextract: CAB support")
_commit=449554c49fd219e5464d75ed909edd95bfa56f14
build() {
  rm -rf QindaArchive-${_commit}
  tar -xzf /build/sources/qindaarchive-449554c4.tar.gz
  cmake -B build -S QindaArchive-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
  cmake --build build
}
package() {
  DESTDIR="$pkgdir" cmake --install build
}
EOF
build_pkg qindaarchive

# 8. qindafirewall
mkdir -p /tmp/archbuild/qindafirewall
cat > /tmp/archbuild/qindafirewall/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindafirewall
pkgver=0.1.0.20261031
pkgrel=4
pkgdesc="QindaFirewall - firewall settings and break-in alerts in plain English"
arch=(x86_64)
url="https://github.com/Es00bac/QindaFirewall"
license=(GPL-3.0-or-later)
depends=(qindaqt-desktop qindatk qt6-base qt6-declarative polkit iproute2 hwdata systemd nftables)
optdepends=("ufw: alternative firewall backend")
_commit=5d871924c9f70ecd6c3e0b446299787581dcd9af
build() {
  rm -rf QindaFirewall-${_commit}
  tar -xzf /build/sources/qindafirewall-5d871924c.tar.gz
  cmake -B build -S QindaFirewall-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
  cmake --build build
}
package() {
  DESTDIR="$pkgdir" cmake --install build
}
EOF
build_pkg qindafirewall

# 9. qindaoffice
mkdir -p /tmp/archbuild/qindaoffice
cat > /tmp/archbuild/qindaoffice/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindaoffice
pkgver=0.1.0.20261121
pkgrel=1
pkgdesc="QindaQt Office: Write, Calc, Show, Note, Mail, Books, Base, Diagram, Plan"
arch=(x86_64)
url="https://github.com/Es00bac/QindaOffice"
license=(GPL-3.0-or-later Apache-2.0 MIT)
depends=(
  qindaqt-desktop qindatk qindaqt-printing
  qt6-base qt6-declarative qt6-svg qt6-websockets qt6-multimedia
  pipewire karchive sonnet qtkeychain-qt6 sqlite poppler-qt6 libreoffice-fresh
)
_commit=e9508ac308458b357e48a5ce1e5d031205654319
_qxlsx=4e82d6c0726dcc39020cc5491d0de77f787c18ef
prepare() {
  if [ ! -d QindaOffice-${_commit} ]; then
    rm -rf QXlsx-${_qxlsx}
    tar -xzf /build/sources/qindaoffice-e9508ac30.tar.gz
    tar -xzf /build/sources/qxlsx-4e82d6c07.tar.gz
    rmdir QindaOffice-${_commit}/third_party/QXlsx 2>/dev/null || rm -rf QindaOffice-${_commit}/third_party/QXlsx
    mv QXlsx-${_qxlsx} QindaOffice-${_commit}/third_party/QXlsx
  fi
  # Qt 6.12 disambiguation for braced-init QList::append({...})
  sed -i "s|changes\.append({cache, {}, {}})|changes.append(SelectorChange{cache, {}, {}})|g" QindaOffice-${_commit}/libs/calc_engine/src/selector_author.cpp
  sed -i "s|changes\.append({changed, {}, {}})|changes.append(SelectorChange{changed, {}, {}})|g; s|out->append({changed, {}, {}})|out->append(SelectorChange{changed, {}, {}})|g" QindaOffice-${_commit}/libs/calc_engine/src/selector_sync.cpp
  sed -i "s|request\.messages\.append({|request.messages.append(decltype(request.messages)::value_type{|g; s|m_history\.append({|m_history.append(decltype(m_history)::value_type{|g; s|chat\.messages\.append({|chat.messages.append(decltype(chat.messages)::value_type{|g; s|out\.messages\.append({|out.messages.append(decltype(out.messages)::value_type{|g" \
    QindaOffice-${_commit}/libs/office_ai/src/*.cpp \
    QindaOffice-${_commit}/apps/qindashow/src/show_ai.cpp
}
build() {
  if [ ! -f build/build.ninja ]; then
    cmake -B build -S QindaOffice-${_commit} -G Ninja \
      -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release \
      -DBUILD_TESTING=OFF -DQQO_WITH_CHARTS=ON
  fi
  cmake --build build
}
package() {
  DESTDIR="$pkgdir" cmake --install build
  install -Dm644 QindaOffice-${_commit}/third_party/QXlsx/LICENSE \
    "$pkgdir/usr/share/licenses/QindaOffice/QXlsx/LICENSE"
}
EOF
build_pkg qindaoffice

# 10. qindafox-bin (155.0.1 runtime + natively compiled qindafox-launcher)
mkdir -p /tmp/archbuild/qindafox-bin
cat > /tmp/archbuild/qindafox-bin/PKGBUILD <<'"'"'EOF'"'"'
pkgname=qindafox-bin
pkgver=155.0.1
pkgrel=2
pkgdesc="Firefox 155.0.1 adapted for QindaQt / QindaWeb with native launcher"
arch=(x86_64)
url="https://github.com/Es00bac/QindaQt_Apps"
license=(MPL-2.0 GPL-2.0-only LGPL-2.1-only GPL-3.0-or-later)
options=(!strip)
depends=(
  qt6-base gtk3 cairo gdk-pixbuf2 pango glib2 alsa-lib fontconfig freetype2
  ffmpeg dbus psmisc libx11 libxcomposite libxcursor libxdamage libxext
  libxfixes libxi libxrandr libxrender libxcb at-spi2-core
)
build() {
  rm -rf qfox-src qfox-build
  cp -a /build/overlay-assets/qindafox-src qfox-src
  cmake -B qfox-build -S qfox-src -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF \
    -DQINDAFOX_FIREFOX_DIR=/opt/qindafox
  cmake --build qfox-build --target qindafox
}
package() {
  install -dm755 "$pkgdir/opt"
  tar --zstd -xf /build/qindafox-runtime-155.0.1.tar.zst -C "$pkgdir/opt"
  echo "This installation is managed by pacman." > "$pkgdir/opt/qindafox/is-packaged-app"
  install -Dm755 qfox-build/qindafox "$pkgdir/usr/libexec/qindafox/qindafox-launcher"
  install -Dm755 /build/overlay-assets/qindafox-profile-launcher "$pkgdir/usr/libexec/qindafox/qindafox-profile-launcher"
  install -dm755 "$pkgdir/usr/bin"
  ln -s ../libexec/qindafox/qindafox-profile-launcher "$pkgdir/usr/bin/qindafox"
  install -Dm644 qfox-src/data/org.qindaqt.QindaFox.desktop "$pkgdir/usr/share/applications/org.qindaqt.QindaFox.desktop"
  for sz in 16 32 48 64 128 256 512; do
    install -Dm644 "qfox-src/data/icons/hicolor/${sz}x${sz}/apps/qindafox.png" \
      "$pkgdir/usr/share/icons/hicolor/${sz}x${sz}/apps/qindafox.png"
  done
}
EOF
build_pkg qindafox-bin

# 11. qindaweb + qindaweb-agent
mkdir -p /tmp/archbuild/qindaweb
cat > /tmp/archbuild/qindaweb/PKGBUILD <<'"'"'EOF'"'"'
pkgbase=qindaweb
pkgname=(qindaweb qindaweb-agent)
pkgver=0.4.0.alpha1
pkgrel=8
arch=(x86_64)
url="https://github.com/Es00bac/QindaWeb"
license=(GPL-3.0-or-later LGPL-2.0-or-later MIT)
_commit=4019c50b5abd984785a693a3132c1e7e47087203
build() {
  rm -rf QindaWeb-${_commit}
  tar -xzf /build/sources/qindaweb-4019c50b5.tar.gz
  cmake -B build -S QindaWeb-${_commit} -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_TESTING=OFF \
    -DQINDAWEB_PYTHON=/usr/bin/python3 \
    -DPython3_EXECUTABLE=/usr/bin/python3 \
    -DQINDAWEB_REQUIRE_DESKTOP_SDK=ON
  cmake --build build
}
package_qindaweb() {
  pkgdesc="Native QindaTK Gecko browser with tablet controls and QindaQt integration"
  depends=(
    python python-adblock qindatk qindaqt-desktop qindafox-bin=155.0.1
    wayland libxkbcommon qt6-base qt6-declarative qt6-wayland qt6-websockets
    kwayland bubblewrap dbus polkit
  )
  DESTDIR="$pkgdir" cmake --install build
  test -f "$pkgdir/usr/share/qindaweb/bridge/Bridge.sys.mjs"
  chmod -R go-w "$pkgdir/usr/share/qindaweb/bridge"
}
package_qindaweb-agent() {
  pkgdesc="Native QindaWeb browser controls for agent clients"
  arch=(any)
  depends=(qindatk qindaweb)
  install -dm755 "$pkgdir/usr/share/qindaweb-agent"
  cp -a /build/overlay-assets/qindaweb-agent/data/agent/. "$pkgdir/usr/share/qindaweb-agent/"
}
EOF
build_pkg qindaweb

# 12. gabbee
mkdir -p /tmp/archbuild/gabbee
cat > /tmp/archbuild/gabbee/PKGBUILD <<'"'"'EOF'"'"'
pkgname=gabbee
pkgver=0.1.0.20261120
pkgrel=1
pkgdesc="Push-to-talk dictation, QindaQt Voice1, and bounded desktop recovery"
arch=(any)
url="https://github.com/Es00bac/gabbee"
license=(GPL-3.0-or-later)
depends=(
  python python-pyqt6 python-dotenv python-requests python-websockets
  python-secretstorage python-jeepney python-dbus python-gobject
  at-spi2-core pipewire wl-clipboard ibus dotool openssh systemd libcanberra
)
makedepends=(python-build python-installer python-setuptools python-wheel)
_commit=2701fd4997a6b29083d2fe5c46cec51eecc23965
build() {
  rm -rf gabbee-${_commit}
  tar -xzf /build/sources/gabbee-2701fd49.tar.gz
  cd gabbee-${_commit}
  python -m build --wheel --no-isolation
}
package() {
  cd gabbee-${_commit}
  python -m installer --destdir="$pkgdir" dist/*.whl
  install -Dm644 gabbee.png "$pkgdir/usr/share/icons/hicolor/256x256/apps/gabbee.png"
  install -Dm644 share/ibus/component/gabbee.xml "$pkgdir/usr/share/ibus/component/gabbee.xml"
  install -Dm644 share/applications/gabbee-bar.desktop "$pkgdir/usr/share/applications/gabbee-bar.desktop"
  install -Dm644 share/dbus-1/services/org.qindaqt.Voice1.service "$pkgdir/usr/share/dbus-1/services/org.qindaqt.Voice1.service"
  install -Dm644 /build/overlay-assets/gabbee-voice-watchdog.service "$pkgdir/usr/lib/systemd/user/gabbee-voice-watchdog.service"
  install -Dm644 share/systemd/user/gabbee-voice-watchdog.timer "$pkgdir/usr/lib/systemd/user/gabbee-voice-watchdog.timer"
  install -dm755 "$pkgdir/usr/lib/systemd/user/timers.target.wants"
  ln -s ../gabbee-voice-watchdog.timer "$pkgdir/usr/lib/systemd/user/timers.target.wants/gabbee-voice-watchdog.timer"
  install -Dm644 share/systemd/user/xdg-desktop-portal.service.d/90-gabbee-physical-session.conf \
    "$pkgdir/usr/lib/systemd/user/xdg-desktop-portal.service.d/90-gabbee-physical-session.conf"
}
EOF
build_pkg gabbee

# 13. qindaqt-sddm-pam helper & qindaqt-full metapackage
mkdir -p /tmp/archbuild/qindaqt-full
cat > /tmp/archbuild/qindaqt-full/PKGBUILD <<'"'"'EOF'"'"'
pkgbase=qindaqt-full
pkgname=(qindaqt-sddm-pam qindaqt-full)
pkgver=2026.12.08
pkgrel=1
arch=(any)
url="https://github.com/Es00bac/QindaQt"
license=(GPL-3.0-or-later)

package_qindaqt-sddm-pam() {
  pkgdesc="SDDM PAM integration helper for pam_qindaqt_keyring"
  depends=(sddm qindaqt-desktop)
  install -dm755 "$pkgdir/usr/bin"
  cat > "$pkgdir/usr/bin/qindaqt-configure-sddm-pam" <<SCRIPT
#!/bin/sh
set -eu
for f in /etc/pam.d/sddm /etc/pam.d/sddm-autologin; do
  [ -f "\$f" ] || continue
  if ! grep -q "pam_qindaqt_keyring.so" "\$f"; then
    cp -n "\$f" "\${f}.qindaqt-bak"
    printf "\n# Added by qindaqt-configure-sddm-pam\n-auth       optional    pam_qindaqt_keyring.so\n-session    optional    pam_qindaqt_keyring.so\n" >> "\$f"
    echo "Updated \$f for QindaQt keyring auto-unlock."
  fi
done
SCRIPT
  chmod 0755 "$pkgdir/usr/bin/qindaqt-configure-sddm-pam"
}

package_qindaqt-full() {
  pkgdesc="Full QindaQt desktop suite: Desktop, KWin fork, QindaTK, QindaOffice, QindaWeb, QindaFirewall, QQ_Term, QindaMPV, QindaArchive, QindaLink, Gabbee, themes & services"
  depends=(
    qt6-wayland qindaqt-kwin qindatk qindatk-raster qindaqt-desktop
    qindaqt-system-monitor qindaqt-removable-media qindalink
    qindaoffice qindaweb qindaweb-agent qindafox-bin qindafirewall qqterm qqmpv qindaarchive
    gabbee dotool qinda-icons qinda-seven qinda-breeze-painted qinda-breeze-handdrawn
    qindaqt-lock-pam qindaqt-xdg-menu qindaqt-printing qindaqt-sddm-pam qindaqt-fonts-barlow
    sddm networkmanager pipewire pipewire-alsa pipewire-pulse pipewire-jack wireplumber power-profiles-daemon
    xdg-desktop-portal xdg-desktop-portal-kde xdg-desktop-portal-gtk
    noto-fonts noto-fonts-emoji ttf-dejavu ttf-fira-sans ttf-hack ttf-jetbrains-mono wqy-microhei
  )
}
EOF
build_pkg qindaqt-full

echo "=== [ARCH] PHASE B APPS COMPLETE ==="
ls -lh /build/out/arch-x86_64/packages/
'
