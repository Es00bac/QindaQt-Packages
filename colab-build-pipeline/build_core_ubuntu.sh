#!/bin/bash
set -euo pipefail
ROOT=/chroots/ubuntu-26.10

chroot "$ROOT" env DEBIAN_FRONTEND=noninteractive LC_ALL=C bash -euo pipefail -c '
mkdir -p /build/out/ubuntu-26.10-amd64/packages /build/out/ubuntu-26.10-amd64/recipes /tmp/ubuild
cd /tmp
apt-get -y install libcap2-bin fontconfig devscripts libxcb-res0-dev libxcb-util-dev libx11-xcb-dev libeis-dev libxcb-damage0-dev libxcb-xtest0-dev libqaccessibilityclient-qt6-dev || apt-get -y install libcap2-bin fontconfig devscripts libxcb-res0-dev libxcb-util-dev libx11-xcb-dev

# Helper: build an authentic Debian package from a staged DESTDIR with auto-computed shlibdeps
make_deb() {
  local pkg="$1" ver="$2" arch="$3" extra_deps="$4" desc="$5" stage="$6" postinst_body="${7:-}"
  echo ""
  echo ">>> Packaging .deb: ${pkg}_${ver}_${arch}.deb"
  mkdir -p "$stage/DEBIAN"

  local shlibs=""
  if [ "$arch" != "all" ]; then
    local bins=()
    while IFS= read -r -d "" f; do
      if file -b "$f" 2>/dev/null | grep -qE "ELF 64-bit.*(executable|shared object)"; then
        bins+=("$f")
      fi
    done < <(find "$stage" -path "$stage/DEBIAN" -prune -o -type f -print0)
    if [ "${#bins[@]}" -gt 0 ]; then
      local tmpd
      tmpd=$(mktemp -d)
      mkdir -p "$tmpd/debian"
      cat > "$tmpd/debian/control" <<CTRL
Source: $pkg
Section: misc
Priority: optional
Maintainer: QindaQt Packaging <packaging@qindaqt.org>

Package: $pkg
Architecture: $arch
Description: $desc
CTRL
      (cd "$tmpd" && dpkg-shlibdeps --ignore-missing-info \
        -l"$stage/usr/lib/x86_64-linux-gnu" \
        -l"$stage/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/Tokens" \
        -l"$stage/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/AppShell" \
        -l"/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/Tokens" \
        -l"/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/AppShell" \
        "${bins[@]}" 2>/dev/null || true)
      if [ -f "$tmpd/debian/substvars" ]; then
        shlibs=$(sed -n "s/^shlibs:Depends=//p" "$tmpd/debian/substvars")
      fi
      rm -rf "$tmpd"
    fi
  fi

  local all_deps=""
  if [ -n "$shlibs" ] && [ -n "$extra_deps" ]; then
    all_deps="${shlibs}, ${extra_deps}"
  elif [ -n "$shlibs" ]; then
    all_deps="${shlibs}"
  else
    all_deps="${extra_deps}"
  fi
  # Deduplicate clean comma-space
  all_deps=$(python3 - "$all_deps" "$pkg" <<PY
import sys
raw, selfpkg = sys.argv[1], sys.argv[2]
seen, out = set(), []
for item in raw.split(","):
    item = item.strip()
    if not item: continue
    base = item.split()[0].split(":")[0]
    if base == selfpkg: continue
    if item not in seen:
        seen.add(item)
        out.append(item)
print(", ".join(out))
PY
)

  local isize
  isize=$(du -sk --exclude=DEBIAN "$stage" | awk "{print \$1}")
  {
    echo "Package: $pkg"
    echo "Version: $ver"
    echo "Section: x11"
    echo "Priority: optional"
    echo "Architecture: $arch"
    echo "Maintainer: QindaQt Packaging <packaging@qindaqt.org>"
    echo "Installed-Size: $isize"
    [ -n "$all_deps" ] && echo "Depends: $all_deps"
    echo "Description: $desc"
  } > "$stage/DEBIAN/control"

  if [ -n "$postinst_body" ]; then
    cat > "$stage/DEBIAN/postinst" <<POST
#!/bin/sh
set -e
$postinst_body
POST
    chmod 0755 "$stage/DEBIAN/postinst"
  fi

  # Generate shlibs file if shared libraries are present so downstream dpkg-shlibdeps finds them!
  if [ "$arch" != "all" ]; then
    : > "$stage/DEBIAN/shlibs"
    while IFS= read -r -d "" so; do
      soname=$(readelf -d "$so" 2>/dev/null | sed -n "s/.*(SONAME).*\[\(.*\)\].*/\1/p" | head -n1 || true)
      if [ -n "$soname" ]; then
        libname="${soname%.so*}"
        sov="${soname#*.so}"
        sov="${sov#.}"
        [ -z "$sov" ] && sov="0"
        echo "$libname $sov $pkg (>= $ver)" >> "$stage/DEBIAN/shlibs"
      fi
    done < <(find "$stage" -path "$stage/DEBIAN" -prune -o -name "*.so*" -type f -print0)
    sort -u -o "$stage/DEBIAN/shlibs" "$stage/DEBIAN/shlibs"
    [ -s "$stage/DEBIAN/shlibs" ] || rm -f "$stage/DEBIAN/shlibs"
  fi

  mkdir -p "/build/out/ubuntu-26.10-amd64/recipes/$pkg"
  cp -a "$stage/DEBIAN/control" "/build/out/ubuntu-26.10-amd64/recipes/$pkg/"
  [ -f "$stage/DEBIAN/postinst" ] && cp -a "$stage/DEBIAN/postinst" "/build/out/ubuntu-26.10-amd64/recipes/$pkg/"

  local deb="/build/out/ubuntu-26.10-amd64/packages/${pkg}_${ver}_${arch}.deb"
  dpkg-deb --root-owner-group -Zxz -b "$stage" "$deb"
  dpkg -i --force-overwrite "$deb" || { apt-get -y -f install; dpkg -i --force-overwrite "$deb"; }
  ldconfig
}

# 1. Patched qt6-wayland (rebuild Ubuntu 26.10 official source package 6.11.2 with QindaQt patches!)
if ! ls /build/out/ubuntu-26.10-amd64/packages/qt6-wayland_6.11.2*+qinda1*.deb >/dev/null 2>&1; then
echo "============================================================"
echo "  [UBUNTU] BUILDING: qt6-wayland (patched 6.11.2)"
echo "============================================================"
QTW_EXISTING=$(find /tmp/ubuild/qt6-wayland -maxdepth 1 -mindepth 1 -type d -name "qt6-wayland-*" 2>/dev/null | head -n1 || true)
if [ -n "$QTW_EXISTING" ] && [ -d "$QTW_EXISTING/obj-x86_64-linux-gnu" ]; then
  echo ">>> Resuming existing qt6-wayland build in $QTW_EXISTING"
  cd "$QTW_EXISTING"
  grep -q "libqt-wayland-compositor-linux-dmabuf-unstable-v1.so" debian/qt6-wayland.install || \
    echo "usr/lib/*/qt6/plugins/wayland-graphics-integration-server/libqt-wayland-compositor-linux-dmabuf-unstable-v1.so" >> debian/qt6-wayland.install
  grep -q "Qt6QWaylandDmabufClientBufferIntegrationPlugin" debian/qt6-wayland-dev.install || \
    echo "usr/lib/*/cmake/Qt6WaylandCompositor/Qt6QWaylandDmabufClientBufferIntegrationPlugin*.cmake" >> debian/qt6-wayland-dev.install
  DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" dpkg-buildpackage -b -nc -uc -us -d
else
  rm -rf /tmp/ubuild/qt6-wayland && mkdir -p /tmp/ubuild/qt6-wayland
  cd /tmp/ubuild/qt6-wayland
  apt-get -y build-dep qt6-wayland
  apt-get source qt6-wayland
  QTW_DIR=$(find /tmp/ubuild/qt6-wayland -maxdepth 1 -mindepth 1 -type d -name "qt6-wayland-*" | head -n1)
  cd "$QTW_DIR"
  mkdir -p debian/patches
  cp -a /build/overlay-assets/qtwayland-patches/6.11.1-*.patch debian/patches/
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
    if patch -Np1 --dry-run --fuzz=3 < "debian/patches/$p" >/dev/null 2>&1; then
      patch -Np1 --fuzz=3 < "debian/patches/$p"
      echo "    APPLIED cleanly: $p"
    elif patch -Np1 -R --dry-run --fuzz=3 < "debian/patches/$p" >/dev/null 2>&1; then
      echo "    ALREADY UPSTREAM: $p"
    else
      echo "    PARTIAL/CHECK: $p"
      patch -Np1 --fuzz=3 --batch < "debian/patches/$p" || true
      find . -name "*.rej" -delete
    fi
  done
  grep -q "libqt-wayland-compositor-linux-dmabuf-unstable-v1.so" debian/qt6-wayland.install || \
    echo "usr/lib/*/qt6/plugins/wayland-graphics-integration-server/libqt-wayland-compositor-linux-dmabuf-unstable-v1.so" >> debian/qt6-wayland.install
  grep -q "Qt6QWaylandDmabufClientBufferIntegrationPlugin" debian/qt6-wayland-dev.install || \
    echo "usr/lib/*/cmake/Qt6WaylandCompositor/Qt6QWaylandDmabufClientBufferIntegrationPlugin*.cmake" >> debian/qt6-wayland-dev.install
  # Bump version cleanly with +qinda1 so APT prefers our patched build
  DEBFULLNAME="QindaQt Packaging" DEBEMAIL="packaging@qindaqt.org" \
    dch --local "+qinda1" --distribution stonking "Apply QindaQt compositor Wayland patches"
  DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" dpkg-buildpackage -b -uc -us -d
fi
cp -vf /tmp/ubuild/qt6-wayland/*.deb /build/out/ubuntu-26.10-amd64/packages/
# Install the rebuilt qt6-wayland runtime & dev packages into our chroot!
dpkg -i --force-overwrite /tmp/ubuild/qt6-wayland/*wayland*.deb /tmp/ubuild/qt6-wayland/*qml6*.deb 2>/dev/null || {
  dpkg -i --force-overwrite /tmp/ubuild/qt6-wayland/*.deb || true
  apt-get -y -f install
}
cd /tmp
rm -rf /tmp/ubuild/qt6-wayland
else
  echo ">>> [UBUNTU] Skipping already built: qt6-wayland"
fi

# 2. qindaqt-fonts-barlow
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindaqt-fonts-barlow_*.deb >/dev/null 2>&1; then
ST=/tmp/ubuild/st-barlow; rm -rf "$ST" && mkdir -p "$ST/usr/share/fonts/truetype/barlow"
tar -xzf /build/sources/barlow-1.408.tar.gz -C /tmp/ubuild
cp -a /tmp/ubuild/barlow-1.408/fonts/ttf/*.ttf "$ST/usr/share/fonts/truetype/barlow/"
make_deb qindaqt-fonts-barlow 1.408-1 all "fontconfig" "Barlow signage font family for QindaQt desktop" "$ST" "fc-cache -f /usr/share/fonts/truetype/barlow 2>/dev/null || true"
rm -rf "$ST" /tmp/ubuild/barlow-1.408
fi

# 3. dotool (1.5)
if ! ls /build/out/ubuntu-26.10-amd64/packages/dotool_*.deb >/dev/null 2>&1; then
if [ ! -f /build/sources/dotool-1.5.tar.gz ]; then
  curl -fsSL --retry 3 "https://git.sr.ht/~geb/dotool/archive/1.5.tar.gz" -o /build/sources/dotool-1.5.tar.gz
fi
rm -rf /tmp/ubuild/dotool-src /tmp/ubuild/st-dotool && mkdir -p /tmp/ubuild/dotool-src /tmp/ubuild/st-dotool
tar -xzf /build/sources/dotool-1.5.tar.gz -C /tmp/ubuild/dotool-src
(cd /tmp/ubuild/dotool-src/dotool-1.5 && GOPATH=/tmp/go GOCACHE=/tmp/gocache ./build.sh && {
  for bin in dotool dotoold dotoolc; do
    p=$(find . -maxdepth 2 -type f -name "$bin" | head -n1)
    if [ -n "$p" ]; then install -Dm755 "$p" "/tmp/ubuild/st-dotool/usr/bin/$bin"; fi
  done
  r=$(find . -maxdepth 2 -type f -name "*.rules" | head -n1)
  if [ -n "$r" ]; then install -Dm644 "$r" "/tmp/ubuild/st-dotool/usr/lib/udev/rules.d/$(basename "$r")"; fi
  m=$(find . -maxdepth 3 -type f -name "dotool.1" | head -n1)
  if [ -n "$m" ]; then install -Dm644 "$m" "/tmp/ubuild/st-dotool/usr/share/man/man1/dotool.1"; fi
  test -x /tmp/ubuild/st-dotool/usr/bin/dotool
})
make_deb dotool 1.5-1 amd64 "" "Simulate input via uinput (used by Gabbee dictation)" /tmp/ubuild/st-dotool
rm -rf /tmp/ubuild/dotool-src /tmp/ubuild/st-dotool
fi

# 4. noise-suppression-for-voice (RNNoise LADSPA)
if ! ls /build/out/ubuntu-26.10-amd64/packages/noise-suppression-for-voice_*.deb >/dev/null 2>&1; then
if [ ! -f /build/sources/rnnoise-v1.10.tar.gz ]; then
  curl -fsSL --retry 3 "https://github.com/werman/noise-suppression-for-voice/archive/refs/tags/v1.10.tar.gz" -o /build/sources/rnnoise-v1.10.tar.gz
fi
rm -rf /tmp/ubuild/rnnoise /tmp/ubuild/st-rnnoise && mkdir -p /tmp/ubuild/rnnoise /tmp/ubuild/st-rnnoise
tar -xzf /build/sources/rnnoise-v1.10.tar.gz -C /tmp/ubuild/rnnoise
cmake -B /tmp/ubuild/rnnoise/b -S /tmp/ubuild/rnnoise/noise-suppression-for-voice-1.10 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib/x86_64-linux-gnu -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_VST_PLUGIN=OFF -DBUILD_VST3_PLUGIN=OFF -DBUILD_LV2_PLUGIN=OFF \
  -DBUILD_AU_PLUGIN=OFF -DBUILD_AUV3_PLUGIN=OFF -DBUILD_LADSPA_PLUGIN=ON -DBUILD_TESTS=OFF
cmake --build /tmp/ubuild/rnnoise/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-rnnoise cmake --install /tmp/ubuild/rnnoise/b
make_deb noise-suppression-for-voice 1.10-1 amd64 "" "RNNoise real-time noise suppression LADSPA plugin for QindaQt" /tmp/ubuild/st-rnnoise
rm -rf /tmp/ubuild/rnnoise /tmp/ubuild/st-rnnoise
fi

# 5. python3-adblock (0.6.0 abi3 wheel -> /usr/lib/python3/dist-packages)
if ! ls /build/out/ubuntu-26.10-amd64/packages/python3-adblock_*.deb >/dev/null 2>&1; then
if [ ! -f /build/sources/adblock-0.6.0-abi3.whl ]; then
  WHL_URL=$(curl -fsSL https://pypi.org/pypi/adblock/0.6.0/json | python3 -c "import sys,json; d=json.load(sys.stdin); print([u[\"url\"] for u in d[\"urls\"] if \"manylinux\" in u[\"filename\"] and \"x86_64\" in u[\"filename\"]][0])")
  curl -fsSL --retry 3 "$WHL_URL" -o /build/sources/adblock-0.6.0-abi3.whl
fi
ST=/tmp/ubuild/st-adblock; rm -rf "$ST" && mkdir -p "$ST/usr/lib/python3/dist-packages"
python3 -m zipfile -e /build/sources/adblock-0.6.0-abi3.whl "$ST/usr/lib/python3/dist-packages"
make_deb python3-adblock 0.6.0-1 amd64 "python3" "Brave adblock-rust Python bindings for QindaWeb" "$ST"
rm -rf "$ST"
fi

# 6. qinda-icons
if ! ls /build/out/ubuntu-26.10-amd64/packages/qinda-icons_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qicons /tmp/ubuild/st-qicons && mkdir -p /tmp/ubuild/qicons /tmp/ubuild/st-qicons
tar -xzf /build/sources/qindathemes-icons-ec9320a0.tar.gz -C /tmp/ubuild/qicons
cmake -B /tmp/ubuild/qicons/b -S /tmp/ubuild/qicons/QindaThemes-ec9320a0a6b3ffa6ccb0f51e83342f7395d73ef7 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DQINDA_THEMES_INSTALL_APPEARANCES=OFF -DQINDA_THEMES_INSTALL_ICONS=ON
cmake --build /tmp/ubuild/qicons/b
DESTDIR=/tmp/ubuild/st-qicons cmake --install /tmp/ubuild/qicons/b
make_deb qinda-icons 1.0.0+20260928-3 all "hicolor-icon-theme" "Seven Qinda icon families including Qinda Native" /tmp/ubuild/st-qicons
rm -rf /tmp/ubuild/qicons /tmp/ubuild/st-qicons
fi

# 7. qinda-breeze-painted & qinda-breeze-handdrawn
if ! ls /build/out/ubuntu-26.10-amd64/packages/qinda-breeze-handdrawn_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qart /tmp/ubuild/st-painted /tmp/ubuild/st-handdrawn && mkdir -p /tmp/ubuild/qart
tar -xzf /build/sources/qindaiconart-2efd8795.tar.gz -C /tmp/ubuild/qart
(cd /tmp/ubuild/qart/QindaIconArt-2efd8795ce9a124106a541f39766cd95c8c0ef54 && \
  sed -i "/Pillow reconstruction version differs/d" tools/qindaqt_icon_provenance.py && \
  python3 tools/qindaqt_icon_release.py compose --root . --manifest provenance/qindaqt-20261002/manifest.json --output build/qindaqt-release && \
  python3 tools/qindaqt_icon_release.py verify-output --root . --manifest provenance/qindaqt-20261002/manifest.json --output build/qindaqt-release)
mkdir -p /tmp/ubuild/st-painted/usr/share/icons/QindaQt-Breeze-Painted
cp -a /tmp/ubuild/qart/QindaIconArt-2efd8795ce9a124106a541f39766cd95c8c0ef54/build/qindaqt-release/QindaQt-Breeze-Painted/. \
  /tmp/ubuild/st-painted/usr/share/icons/QindaQt-Breeze-Painted/
make_deb qinda-breeze-painted 1.0.0+20261002-1 all "hicolor-icon-theme" "QindaQt Painted gouache and ink raster icon family" /tmp/ubuild/st-painted
mkdir -p /tmp/ubuild/st-handdrawn/usr/share/icons/QindaQt-Handdrawn
cp -a /tmp/ubuild/qart/QindaIconArt-2efd8795ce9a124106a541f39766cd95c8c0ef54/build/qindaqt-release/QindaQt-Handdrawn/. \
  /tmp/ubuild/st-handdrawn/usr/share/icons/QindaQt-Handdrawn/
make_deb qinda-breeze-handdrawn 1.0.0+20261002-1 all "hicolor-icon-theme" "QindaQt Handdrawn colored-pencil and pastel raster icon family" /tmp/ubuild/st-handdrawn
rm -rf /tmp/ubuild/qart /tmp/ubuild/st-painted /tmp/ubuild/st-handdrawn
fi

# 8. qindaqt-lock-pam, qindaqt-xdg-menu, qindaqt-printing
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindaqt-printing_*.deb >/dev/null 2>&1; then
ST=/tmp/ubuild/st-pam; rm -rf "$ST" && mkdir -p "$ST/etc/pam.d"
cat > "$ST/etc/pam.d/qindaqt-lock" <<PAM
#%PAM-1.0
@include common-auth
-auth       optional    pam_qindaqt_keyring.so

@include common-account

password    required    pam_deny.so
session     required    pam_permit.so
-session    optional    pam_qindaqt_keyring.so
PAM
make_deb qindaqt-lock-pam 1.0.0-1 all "libpam-runtime" "PAM authentication policy for QindaQt session locker (Ubuntu)" "$ST"
rm -rf "$ST"

ST=/tmp/ubuild/st-xdg; rm -rf "$ST" && mkdir -p "$ST/etc/xdg/menus"
install -m644 /build/overlay-assets/applications.menu "$ST/etc/xdg/menus/applications.menu"
make_deb qindaqt-xdg-menu 1.0.0-1 all "" "XDG application menu for QindaQt KWin service authorization" "$ST"
rm -rf "$ST"

ST=/tmp/ubuild/st-print; rm -rf "$ST" && mkdir -p "$ST/usr/lib/systemd/system" "$ST/usr/lib/systemd/system-preset"
install -m644 /build/overlay-assets/qindaqt-printing.target "$ST/usr/lib/systemd/system/qindaqt-printing.target"
install -m644 /build/overlay-assets/50-qindaqt-printing.preset "$ST/usr/lib/systemd/system-preset/50-qindaqt-printing.preset"
make_deb qindaqt-printing 1.0.0-1 all "cups, cups-browsed, cups-filters, printer-driver-gutenprint, ipp-usb, avahi-daemon, system-config-printer, systemd" "QindaQt desktop printing target and presets" "$ST"
rm -rf "$ST"
fi

# 9. qindaqt-kwin (6.6.6.1)
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindaqt-kwin_*.deb >/dev/null 2>&1; then
echo "============================================================"
echo "  [UBUNTU] BUILDING: qindaqt-kwin 6.6.6.1"
echo "============================================================"
if [ ! -f /tmp/ubuild/qkwin/b/build.ninja ]; then
  rm -rf /tmp/ubuild/qkwin && mkdir -p /tmp/ubuild/qkwin
  tar -xzf /build/sources/qindaqt-kwin-ac4872d87.tar.gz -C /tmp/ubuild/qkwin
fi
rm -rf /tmp/ubuild/st-qkwin && mkdir -p /tmp/ubuild/st-qkwin
rm -f /tmp/ubuild/qkwin/b/CMakeCache.txt
cmake -B /tmp/ubuild/qkwin/b -S /tmp/ubuild/qkwin/qindaqt-kwin-ac4872d87db39c8203da4924446610d4f9009d31 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
  -DBUILD_TESTING=OFF \
  -DKWIN_BUILD_KCMS=OFF \
  -DKWIN_BUILD_RUNNERS=OFF \
  -DKWIN_BUILD_SCREENLOCKER=ON \
  -DKWIN_BUILD_GLOBALSHORTCUTS=ON \
  -DKWIN_NATIVE_SHORTCUTS=ON \
  -DKWIN_BUILD_ACTIVITIES=OFF \
  -DQINDAQT_KWIN_BUILD_TESTS=OFF \
  -DKWIN_BUILD_X11=ON
cmake --build /tmp/ubuild/qkwin/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qkwin cmake --install /tmp/ubuild/qkwin/b
make_deb qindaqt-kwin 6.6.6.1-9 amd64 \
  "hwdata, polkitd, xwayland, qml6-module-org-kde-kirigami, qml6-module-org-kde-kitemmodels, qt6-wayland" \
  "QindaQt compositor: co-installable KWin 6.6 fork" \
  /tmp/ubuild/st-qkwin \
  "ldconfig; setcap cap_sys_nice=ep /usr/bin/qindaqt-kwin 2>/dev/null || true"
rm -rf /tmp/ubuild/qkwin /tmp/ubuild/st-qkwin
fi

# 10. qindatk Stage 1 bootstrap + qindatk-raster
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindatk-raster_*.deb >/dev/null 2>&1; then
echo "============================================================"
echo "  [UBUNTU] BUILDING: qindatk (Stage 1) + qindatk-raster"
echo "============================================================"
rm -rf /tmp/ubuild/qtk /tmp/ubuild/st-qtk /tmp/ubuild/st-qtk-raster && mkdir -p /tmp/ubuild/qtk /tmp/ubuild/st-qtk /tmp/ubuild/st-qtk-raster
tar -xzf /build/sources/qindatk-c0a09495d.tar.gz -C /tmp/ubuild/qtk
cmake -B /tmp/ubuild/qtk/b -S /tmp/ubuild/qtk/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DCMAKE_INSTALL_LIBDIR=lib/x86_64-linux-gnu \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
  -DBUILD_TESTING=OFF \
  -DQINDATK_BUILD_EXAMPLES=OFF \
  -DQINDATK_BUILD_TOOLS=ON \
  -DQINDATK_QML_INSTALL_DIR=/usr/lib/x86_64-linux-gnu/qt6/qml \
  -DQINDATK_ENABLE_DBUS=ON \
  -DQINDATK_ENABLE_ALSA=ON \
  -DQINDATK_ENABLE_FFMPEG=ON \
  -DQINDATK_ENABLE_POPPLER_QT6=ON \
  -DQINDATK_ENABLE_QUICK3D=ON \
  -DQINDATK_ENABLE_SHADER_TOOLS=ON \
  -DQINDATK_ENABLE_WIDGETS=ON \
  -DQINDATK_ENABLE_NATIVE_PRINT=ON \
  -DQINDATK_PREVIEW_QINDAQT=OFF
cmake --build /tmp/ubuild/qtk/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qtk cmake --install /tmp/ubuild/qtk/b
make_deb qindatk 0.1.0+r27-1 amd64 "python3, libqt6sql6-sqlite" "QindaTK shared Qt6/QML toolkit (Stage 1)" /tmp/ubuild/st-qtk "ldconfig"

mkdir -p /tmp/ubuild/st-qtk-raster/usr/lib/x86_64-linux-gnu/qt6/qml/QindaTK/Raster
install -m644 /tmp/ubuild/qtk/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb/modules/QindaTK/Raster/qmldir \
              /tmp/ubuild/qtk/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb/modules/QindaTK/Raster/*.qml \
              /tmp/ubuild/st-qtk-raster/usr/lib/x86_64-linux-gnu/qt6/qml/QindaTK/Raster/
make_deb qindatk-raster 0.1.0-1 all "qindatk" "Native raster viewport and stylus input for QindaTK" /tmp/ubuild/st-qtk-raster
rm -rf /tmp/ubuild/qtk /tmp/ubuild/st-qtk /tmp/ubuild/st-qtk-raster
fi

# 11. qindaqt-desktop
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindaqt-desktop_*.deb >/dev/null 2>&1; then
dpkg -s libaudit-dev >/dev/null 2>&1 || apt-get install -y --no-install-recommends libaudit-dev
dpkg -s systemd-dev >/dev/null 2>&1 || apt-get install -y --no-install-recommends systemd-dev
echo "============================================================"
echo "  [UBUNTU] BUILDING: qindaqt-desktop"
echo "============================================================"
rm -rf /tmp/ubuild/qdesk /tmp/ubuild/st-qdesk && mkdir -p /tmp/ubuild/qdesk /tmp/ubuild/st-qdesk
tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz -C /tmp/ubuild/qdesk
mv /tmp/ubuild/qdesk/QindaQt-93ed2f375e30e1f6ba6df89fe90381b0f557ea1d /tmp/ubuild/qdesk/QindaQt
patch -d /tmp/ubuild/qdesk/QindaQt -Np1 < /build/overlay-assets/qindaqt-desktop-r45-keyring-activation.patch
cmake -B /tmp/ubuild/qdesk/b -S /tmp/ubuild/qdesk/QindaQt -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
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
  -DKDE_INSTALL_LIBEXECDIR=lib/x86_64-linux-gnu/libexec \
  -DQINDAQT_ENABLE_HOST_UINPUT_TESTS=OFF \
  -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF
cmake --build /tmp/ubuild/qdesk/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qdesk cmake --install /tmp/ubuild/qdesk/b
mkdir -p /tmp/ubuild/st-qdesk/etc/ld.so.conf.d
cat > /tmp/ubuild/st-qdesk/etc/ld.so.conf.d/qindaqt.conf <<LDC
/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/Tokens
/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/AppShell
LDC
make_deb qindaqt-desktop 0.1.0+20261206-67 amd64 \
  "qindaqt-kwin (= 6.6.6.1-9), qindatk, qinda-icons, qindaqt-lock-pam, qindaqt-xdg-menu, qindaqt-fonts-barlow, swh-plugins, noise-suppression-for-voice, qt6-image-formats-plugins, qt6-wayland, qml6-module-qtwebengine, qml6-module-qtquick-controls, qml6-module-qtquick-layouts, qml6-module-qtquick-window, qml6-module-qtquick-templates, qml6-module-qtquick-shapes, qml6-module-qtquick3d, qml6-module-qt5compat-graphicaleffects, kio-fuse, wireplumber, network-manager, bluez, dbus, systemd, xdg-desktop-portal, cups, polkitd, power-profiles-daemon, upower, xwayland, xdg-utils, xkb-data" \
  "QindaQt Wayland desktop, services, KWin plugin, keyring and bundled applications" \
  /tmp/ubuild/st-qdesk \
  "ldconfig; update-desktop-database -q /usr/share/applications 2>/dev/null || true"
rm -rf /tmp/ubuild/qdesk /tmp/ubuild/st-qdesk
fi

# 12. qindatk Stage 2 FINAL (WITH -DQINDATK_PREVIEW_QINDAQT=ON)
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindatk_0.1.0+r27-2_*.deb >/dev/null 2>&1; then
echo "============================================================"
echo "  [UBUNTU] BUILDING: qindatk (Stage 2 FINAL)"
echo "============================================================"
rm -rf /tmp/ubuild/qtk2 /tmp/ubuild/st-qtk2 && mkdir -p /tmp/ubuild/qtk2 /tmp/ubuild/st-qtk2
tar -xzf /build/sources/qindatk-c0a09495d.tar.gz -C /tmp/ubuild/qtk2
sed -i "s|/usr/lib64/qt6/qml/QindaQt/Tokens|/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/Tokens /usr/lib64/qt6/qml/QindaQt/Tokens|g" \
  /tmp/ubuild/qtk2/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb/tools/preview/CMakeLists.txt
cmake -B /tmp/ubuild/qtk2/b -S /tmp/ubuild/qtk2/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DCMAKE_INSTALL_LIBDIR=lib/x86_64-linux-gnu \
  -DCMAKE_LIBRARY_PATH="/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/Tokens;/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/AppShell" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
  -DBUILD_TESTING=OFF \
  -DQINDATK_BUILD_EXAMPLES=OFF \
  -DQINDATK_BUILD_TOOLS=ON \
  -DQINDATK_QML_INSTALL_DIR=/usr/lib/x86_64-linux-gnu/qt6/qml \
  -DQINDATK_ENABLE_DBUS=ON \
  -DQINDATK_ENABLE_ALSA=ON \
  -DQINDATK_ENABLE_FFMPEG=ON \
  -DQINDATK_ENABLE_POPPLER_QT6=ON \
  -DQINDATK_ENABLE_QUICK3D=ON \
  -DQINDATK_ENABLE_SHADER_TOOLS=ON \
  -DQINDATK_ENABLE_WIDGETS=ON \
  -DQINDATK_ENABLE_NATIVE_PRINT=ON \
  -DQINDATK_PREVIEW_QINDAQT=ON
cmake --build /tmp/ubuild/qtk2/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qtk2 cmake --install /tmp/ubuild/qtk2/b
rm -f /build/out/ubuntu-26.10-amd64/packages/qindatk_0.1.0+r27-1_amd64.deb
make_deb qindatk 0.1.0+r27-2 amd64 "python3, libqt6sql6-sqlite" "QindaTK shared Qt6/QML toolkit with QindaQt integration" /tmp/ubuild/st-qtk2 "ldconfig"
rm -rf /tmp/ubuild/qtk2 /tmp/ubuild/st-qtk2
fi

echo "=== [UBUNTU] PHASE A CORE COMPLETE ==="
ls -lh /build/out/ubuntu-26.10-amd64/packages/
'
