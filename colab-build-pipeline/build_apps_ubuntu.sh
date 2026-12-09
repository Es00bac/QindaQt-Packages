#!/bin/bash
set -euo pipefail
ROOT=/chroots/ubuntu-26.10

chroot "$ROOT" env DEBIAN_FRONTEND=noninteractive LC_ALL=C bash -euo pipefail -c '
mkdir -p /build/out/ubuntu-26.10-amd64/packages /build/out/ubuntu-26.10-amd64/recipes /tmp/ubuild

make_deb() {
  local pkg="$1" ver="$2" arch="$3" extra_deps="$4" desc="$5" stage="$6" postinst_body="${7:-}"
  echo ""
  echo ">>> Packaging .deb: ${pkg}_${ver}_${arch}.deb"
  mkdir -p "$stage/DEBIAN"

  local shlibs=""
  if [ "$arch" != "all" ] && [ "$pkg" != "qindafox-bin" ]; then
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

  mkdir -p "/build/out/ubuntu-26.10-amd64/recipes/$pkg"
  cp -a "$stage/DEBIAN/control" "/build/out/ubuntu-26.10-amd64/recipes/$pkg/"
  [ -f "$stage/DEBIAN/postinst" ] && cp -a "$stage/DEBIAN/postinst" "/build/out/ubuntu-26.10-amd64/recipes/$pkg/"

  local deb="/build/out/ubuntu-26.10-amd64/packages/${pkg}_${ver}_${arch}.deb"
  dpkg-deb --root-owner-group -Zxz -b "$stage" "$deb"
  dpkg -i --force-overwrite "$deb" || { apt-get -y -f install; dpkg -i --force-overwrite "$deb"; }
  ldconfig
}

QML_PATHS="/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/Tokens;/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/AppShell"

# 1. qindaqt-system-monitor
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindaqt-system-monitor_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qsm /tmp/ubuild/st-qsm && mkdir -p /tmp/ubuild/qsm /tmp/ubuild/st-qsm
tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz -C /tmp/ubuild/qsm
cmake -B /tmp/ubuild/qsm/b -S /tmp/ubuild/qsm/QindaQt-93ed2f375e30e1f6ba6df89fe90381b0f557ea1d -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_TESTING=OFF \
  -DQINDAQT_BUILD_SHELL=OFF -DQINDAQT_BUILD_PRODUCTION_SHELL=OFF -DQINDAQT_BUILD_KWIN_PLUGIN=OFF \
  -DQINDAQT_BUILD_VIEWER=OFF -DQINDAQT_BUILD_SYSTEM_MONITOR=ON \
  -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF -DKDE_INSTALL_LIBEXECDIR=lib/x86_64-linux-gnu/libexec
cmake --build /tmp/ubuild/qsm/b --target qindaqt-system-monitor -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qsm cmake --install /tmp/ubuild/qsm/b --component SystemMonitor
make_deb qindaqt-system-monitor 0.1.0+20261116-2 amd64 "qindaqt-desktop, qindatk" "QindaQt system monitor dashboard" /tmp/ubuild/st-qsm
rm -rf /tmp/ubuild/qsm /tmp/ubuild/st-qsm
fi

# 2. qindaqt-removable-media
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindaqt-removable-media_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qrm /tmp/ubuild/st-qrm && mkdir -p /tmp/ubuild/qrm /tmp/ubuild/st-qrm
tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz -C /tmp/ubuild/qrm
cmake -B /tmp/ubuild/qrm/b -S /tmp/ubuild/qrm/QindaQt-93ed2f375e30e1f6ba6df89fe90381b0f557ea1d -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_TESTING=OFF \
  -DKDE_INSTALL_LIBEXECDIR=lib/x86_64-linux-gnu/libexec \
  -DQINDAQT_BUILD_KWIN_PLUGIN=OFF -DQINDAQT_BUILD_SHELL=OFF -DQINDAQT_BUILD_PRODUCTION_SHELL=OFF \
  -DQINDAQT_BUILD_VIEWER=OFF -DQINDAQT_BUILD_SYSTEM_MONITOR=OFF \
  -DQINDAQT_BUILD_QINDALUTRIS=OFF -DQINDAQT_BUILD_OBS_BRIDGE=OFF \
  -DQINDAQT_BUILD_REMOVABLE_MEDIA=ON -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF
cmake --build /tmp/ubuild/qrm/b --target qindaqt-removable-media -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qrm cmake --install /tmp/ubuild/qrm/b --component RemovableMedia
install -Dm644 /build/overlay-assets/qindaqt-removable-media.desktop /tmp/ubuild/st-qrm/etc/xdg/autostart/qindaqt-removable-media.desktop
make_deb qindaqt-removable-media 0.1.0+20261115-2 amd64 "qindaqt-desktop, udisks2, dosfstools, exfatprogs, e2fsprogs" "QindaQt graphical removable-media handler" /tmp/ubuild/st-qrm
rm -rf /tmp/ubuild/qrm /tmp/ubuild/st-qrm
fi

# 3. qindalink
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindalink_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qlnk /tmp/ubuild/st-qlnk && mkdir -p /tmp/ubuild/qlnk /tmp/ubuild/st-qlnk
tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz -C /tmp/ubuild/qlnk
sed -i "s|X509_NAME \*name = X509_get_subject_name(cert\.get());|X509_NAME *name = X509_NAME_new();|; s|X509_set_issuer_name(cert\.get(), name);|X509_set_subject_name(cert.get(), name); X509_set_issuer_name(cert.get(), name); X509_NAME_free(name);|" /tmp/ubuild/qlnk/QindaQt-93ed2f375e30e1f6ba6df89fe90381b0f557ea1d/src/services/link_transport/src/identity.cpp
cmake -B /tmp/ubuild/qlnk/b -S /tmp/ubuild/qlnk/QindaQt-93ed2f375e30e1f6ba6df89fe90381b0f557ea1d -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_TESTING=OFF \
  -DQINDAQT_BUILD_KWIN_PLUGIN=OFF -DQINDAQT_BUILD_SHELL=OFF -DQINDAQT_BUILD_PRODUCTION_SHELL=OFF \
  -DQINDAQT_BUILD_VIEWER=OFF -DQINDAQT_BUILD_SYSTEM_MONITOR=OFF -DQINDAQT_BUILD_REMOVABLE_MEDIA=OFF \
  -DQINDAQT_BUILD_OBS_BRIDGE=OFF -DQINDAQT_BUILD_WINDOWS_RUNNER=OFF \
  -DQINDAQT_BUILD_ANDROID_MANAGER=OFF -DQINDAQT_BUILD_ANDROID_NATIVE_COLLECTOR=OFF \
  -DQINDAQT_BUILD_LINK_SERVICE=ON -DQINDAQT_BUILD_LINK_APP=ON -DQINDAQT_BUILD_LINK_MIRROR=ON \
  -DKDE_INSTALL_LIBEXECDIR=lib/x86_64-linux-gnu/libexec -DQINDAQT_ENABLE_HOST_UINPUT_TESTS=OFF -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF
cmake --build /tmp/ubuild/qlnk/b --target qindaqt-link-service qindaqt-link qindaqt-link-mirror -j"$(nproc)"
for comp in QindaQtLink QindaLinkApp LinkMirror; do
  DESTDIR=/tmp/ubuild/st-qlnk cmake --install /tmp/ubuild/qlnk/b --component "$comp"
done
rm -rf /tmp/ubuild/st-qlnk/usr/include/qindaqt/services/link_* /tmp/ubuild/st-qlnk/usr/lib/*/libqindaqt_link_*.a 2>/dev/null || true
rmdir --ignore-fail-on-non-empty -p /tmp/ubuild/st-qlnk/usr/include/qindaqt/services 2>/dev/null || true
make_deb qindalink 0.1.0+20261116-1 amd64 "qindaqt-desktop, qindatk, adb, dbus, systemd" "QindaLink phone companion for QindaQt desktop" /tmp/ubuild/st-qlnk
rm -rf /tmp/ubuild/qlnk /tmp/ubuild/st-qlnk
fi

# 4. qinda-seven
if ! ls /build/out/ubuntu-26.10-amd64/packages/qinda-seven_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qsev /tmp/ubuild/st-qsev && mkdir -p /tmp/ubuild/qsev /tmp/ubuild/st-qsev
tar -xzf /build/sources/qindathemes-seven-7387de43.tar.gz -C /tmp/ubuild/qsev
cmake -B /tmp/ubuild/qsev/b -S /tmp/ubuild/qsev/QindaThemes-7387de435541c29db07a455fb045ab1c8946a953 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DQINDA_THEMES_INSTALL_APPEARANCES=ON -DQINDA_THEMES_INSTALL_ICONS=OFF
cmake --build /tmp/ubuild/qsev/b
DESTDIR=/tmp/ubuild/st-qsev cmake --install /tmp/ubuild/qsev/b
make_deb qinda-seven 1.0.0+20260928-3 all "qindaqt-desktop, qinda-icons" "Seven QindaQt themes with paired decorations and KDE color schemes" /tmp/ubuild/st-qsev
rm -rf /tmp/ubuild/qsev /tmp/ubuild/st-qsev
fi

# 5. qqterm (QQ_Term 0.4.0)
if ! ls /build/out/ubuntu-26.10-amd64/packages/qqterm_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qqterm /tmp/ubuild/st-qqterm && mkdir -p /tmp/ubuild/qqterm /tmp/ubuild/st-qqterm
tar -xzf /build/sources/qqterm-215554ed2.tar.gz -C /tmp/ubuild/qqterm
cmake -B /tmp/ubuild/qqterm/b -S /tmp/ubuild/qqterm/QindaQt_Apps-215554ed20982ae9419884176376f693ce1d5272 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_LIBRARY_PATH="$QML_PATHS" -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_TESTING=OFF
cmake --build /tmp/ubuild/qqterm/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qqterm cmake --install /tmp/ubuild/qqterm/b
make_deb qqterm 0.4.0-1 amd64 "qindaqt-desktop, qindatk, fonts-wqy-microhei" "QQ_Term - QindaTK terminal for the QindaQt desktop" /tmp/ubuild/st-qqterm
rm -rf /tmp/ubuild/qqterm /tmp/ubuild/st-qqterm
fi

# 6. qqmpv
if ! ls /build/out/ubuntu-26.10-amd64/packages/qqmpv_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qqmpv /tmp/ubuild/st-qqmpv && mkdir -p /tmp/ubuild/qqmpv /tmp/ubuild/st-qqmpv
tar -xzf /build/sources/qindampv-26552d25.tar.gz -C /tmp/ubuild/qqmpv
cmake -B /tmp/ubuild/qqmpv/b -S /tmp/ubuild/qqmpv/QindaMPV-26552d25069cc88ecc604223678000076a84aa3e -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_LIBRARY_PATH="$QML_PATHS" -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_TESTING=OFF
cmake --build /tmp/ubuild/qqmpv/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qqmpv cmake --install /tmp/ubuild/qqmpv/b
make_deb qqmpv 0.1.0+20260920-1 amd64 "qindaqt-desktop, qindatk" "QindaMPV media player with QindaTK UI and QindaQt global menus" /tmp/ubuild/st-qqmpv
rm -rf /tmp/ubuild/qqmpv /tmp/ubuild/st-qqmpv
fi

# 7. qindaarchive
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindaarchive_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qarch /tmp/ubuild/st-qarch && mkdir -p /tmp/ubuild/qarch /tmp/ubuild/st-qarch
tar -xzf /build/sources/qindaarchive-449554c4.tar.gz -C /tmp/ubuild/qarch
cmake -B /tmp/ubuild/qarch/b -S /tmp/ubuild/qarch/QindaArchive-449554c49fd219e5464d75ed909edd95bfa56f14 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build /tmp/ubuild/qarch/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qarch cmake --install /tmp/ubuild/qarch/b
make_deb qindaarchive 0.1.2-1 amd64 "qindatk, 7zip" "Native QindaTK archive manager for ZIP, 7z, RAR, tar and more" /tmp/ubuild/st-qarch
rm -rf /tmp/ubuild/qarch /tmp/ubuild/st-qarch
fi

# 8. qindafirewall
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindafirewall_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qfw /tmp/ubuild/st-qfw && mkdir -p /tmp/ubuild/qfw /tmp/ubuild/st-qfw
tar -xzf /build/sources/qindafirewall-5d871924c.tar.gz -C /tmp/ubuild/qfw
cmake -B /tmp/ubuild/qfw/b -S /tmp/ubuild/qfw/QindaFirewall-5d871924c9f70ecd6c3e0b446299787581dcd9af -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_LIBRARY_PATH="$QML_PATHS" -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_TESTING=OFF
cmake --build /tmp/ubuild/qfw/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qfw cmake --install /tmp/ubuild/qfw/b
make_deb qindafirewall 0.1.0+20261031-4 amd64 "qindaqt-desktop, qindatk, polkitd, iproute2, hwdata, systemd, nftables | ufw" "QindaFirewall - firewall settings and break-in alerts in plain English" /tmp/ubuild/st-qfw
rm -rf /tmp/ubuild/qfw /tmp/ubuild/st-qfw
fi

# 9. qindaoffice (patch multiarch Tokens path so find_library finds Ubuntu QML path!)
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindaoffice_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qoff /tmp/ubuild/st-qoff && mkdir -p /tmp/ubuild/qoff /tmp/ubuild/st-qoff
tar -xzf /build/sources/qindaoffice-e9508ac30.tar.gz -C /tmp/ubuild/qoff
tar -xzf /build/sources/qxlsx-4e82d6c07.tar.gz -C /tmp/ubuild/qoff
QOFF_SRC=/tmp/ubuild/qoff/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319
rm -rf "$QOFF_SRC/third_party/QXlsx"
mv /tmp/ubuild/qoff/QXlsx-4e82d6c0726dcc39020cc5491d0de77f787c18ef "$QOFF_SRC/third_party/QXlsx"
sed -i "s|/usr/lib64/qt6/qml/QindaQt/Tokens|/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/Tokens /usr/lib64/qt6/qml/QindaQt/Tokens|g" \
  "$QOFF_SRC/libs/office_quick/CMakeLists.txt"
cmake -B /tmp/ubuild/qoff/b -S "$QOFF_SRC" -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_LIBRARY_PATH="$QML_PATHS" -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
  -DBUILD_TESTING=OFF -DQQO_WITH_CHARTS=ON
cmake --build /tmp/ubuild/qoff/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qoff cmake --install /tmp/ubuild/qoff/b
install -Dm644 "$QOFF_SRC/third_party/QXlsx/LICENSE" /tmp/ubuild/st-qoff/usr/share/licenses/QindaOffice/QXlsx/LICENSE
make_deb qindaoffice 0.1.0+20261121-1 amd64 \
  "qindaqt-desktop, qindatk, qindaqt-printing, pipewire, libqt6sql6-sqlite, qml6-module-qtmultimedia, libreoffice" \
  "QindaQt Office: Write, Calc, Show, Note, Mail, Books, Base, Diagram, Plan" \
  /tmp/ubuild/st-qoff
rm -rf /tmp/ubuild/qoff /tmp/ubuild/st-qoff
fi

# 10. qindafox-bin (155.0.1 runtime + natively compiled launcher)
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindafox-bin_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qfox /tmp/ubuild/st-qfox && mkdir -p /tmp/ubuild/qfox /tmp/ubuild/st-qfox/opt
cp -a /build/overlay-assets/qindafox-src /tmp/ubuild/qfox/src
cmake -B /tmp/ubuild/qfox/b -S /tmp/ubuild/qfox/src -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_TESTING=OFF \
  -DQINDAFOX_FIREFOX_DIR=/opt/qindafox
cmake --build /tmp/ubuild/qfox/b --target qindafox -j"$(nproc)"
tar --zstd -xf /build/qindafox-runtime-155.0.1.tar.zst -C /tmp/ubuild/st-qfox/opt
echo "This installation is managed by APT/dpkg." > /tmp/ubuild/st-qfox/opt/qindafox/is-packaged-app
install -Dm755 /tmp/ubuild/qfox/b/qindafox /tmp/ubuild/st-qfox/usr/libexec/qindafox/qindafox-launcher
install -Dm755 /build/overlay-assets/qindafox-profile-launcher /tmp/ubuild/st-qfox/usr/libexec/qindafox/qindafox-profile-launcher
mkdir -p /tmp/ubuild/st-qfox/usr/bin
ln -s ../libexec/qindafox/qindafox-profile-launcher /tmp/ubuild/st-qfox/usr/bin/qindafox
install -Dm644 /tmp/ubuild/qfox/src/data/org.qindaqt.QindaFox.desktop /tmp/ubuild/st-qfox/usr/share/applications/org.qindaqt.QindaFox.desktop
for sz in 16 32 48 64 128 256 512; do
  install -Dm644 "/tmp/ubuild/qfox/src/data/icons/hicolor/${sz}x${sz}/apps/qindafox.png" \
    "/tmp/ubuild/st-qfox/usr/share/icons/hicolor/${sz}x${sz}/apps/qindafox.png"
done
make_deb qindafox-bin 155.0.1-2 amd64 \
  "libqt6core6t64, libqt6gui6, libqt6widgets6, libgtk-3-0t64, libcairo2, libgdk-pixbuf-2.0-0, libpango-1.0-0, libglib2.0-0t64, libasound2t64, libfontconfig1, libfreetype6, ffmpeg, dbus, psmisc, libx11-6, libxcomposite1, libxcursor1, libxdamage1, libxext6, libxfixes3, libxi6, libxrandr2, libxrender1, libxcb1, at-spi2-core" \
  "Firefox 155.0.1 adapted for QindaQt / QindaWeb with native launcher" \
  /tmp/ubuild/st-qfox
rm -rf /tmp/ubuild/qfox /tmp/ubuild/st-qfox
fi

# 11. qindaweb + qindaweb-agent
if ! ls /build/out/ubuntu-26.10-amd64/packages/qindaweb-agent_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/qweb /tmp/ubuild/st-qweb /tmp/ubuild/st-qweb-agent && mkdir -p /tmp/ubuild/qweb /tmp/ubuild/st-qweb /tmp/ubuild/st-qweb-agent/usr/share/qindaweb-agent
tar -xzf /build/sources/qindaweb-4019c50b5.tar.gz -C /tmp/ubuild/qweb
QWEB_SRC=/tmp/ubuild/qweb/QindaWeb-4019c50b5abd984785a693a3132c1e7e47087203
sed -i "s|/usr/lib64/qt6/qml/QindaQt/Tokens|/usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/Tokens /usr/lib64/qt6/qml/QindaQt/Tokens|g" \
  "$QWEB_SRC/CMakeLists.txt"
cmake -B /tmp/ubuild/qweb/b -S "$QWEB_SRC" -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_LIBRARY_PATH="$QML_PATHS" -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
  -DBUILD_TESTING=OFF -DQINDAWEB_PYTHON=/usr/bin/python3 -DPython3_EXECUTABLE=/usr/bin/python3 \
  -DQINDAWEB_REQUIRE_DESKTOP_SDK=ON
cmake --build /tmp/ubuild/qweb/b -j"$(nproc)"
DESTDIR=/tmp/ubuild/st-qweb cmake --install /tmp/ubuild/qweb/b
test -f /tmp/ubuild/st-qweb/usr/share/qindaweb/bridge/Bridge.sys.mjs
chmod -R go-w /tmp/ubuild/st-qweb/usr/share/qindaweb/bridge
make_deb qindaweb 0.4.0~alpha1-8 amd64 \
  "python3, python3-adblock, qindatk, qindaqt-desktop, qindafox-bin (= 155.0.1-2), qt6-wayland, qml6-module-qtwayland-compositor, bubblewrap, dbus, polkitd" \
  "Native QindaTK Gecko browser with tablet controls and QindaQt integration" \
  /tmp/ubuild/st-qweb

cp -a /build/overlay-assets/qindaweb-agent/data/agent/. /tmp/ubuild/st-qweb-agent/usr/share/qindaweb-agent/
make_deb qindaweb-agent 0.1.1-1 all "qindatk, qindaweb" "Native QindaWeb browser controls for agent clients" /tmp/ubuild/st-qweb-agent
rm -rf /tmp/ubuild/qweb /tmp/ubuild/st-qweb /tmp/ubuild/st-qweb-agent
fi

# 12. gabbee
if ! ls /build/out/ubuntu-26.10-amd64/packages/gabbee_*.deb >/dev/null 2>&1; then
rm -rf /tmp/ubuild/gab /tmp/ubuild/st-gab && mkdir -p /tmp/ubuild/gab /tmp/ubuild/st-gab
tar -xzf /build/sources/gabbee-2701fd49.tar.gz -C /tmp/ubuild/gab
GAB_SRC=/tmp/ubuild/gab/gabbee-2701fd4997a6b29083d2fe5c46cec51eecc23965
(cd "$GAB_SRC" && python3 -m pip wheel --no-deps --no-build-isolation -w dist . && \
  python3 -m pip install --no-deps --no-index --root=/tmp/ubuild/st-gab --prefix=/usr --install-layout=deb dist/*.whl 2>/dev/null || \
  python3 -m pip install --no-deps --no-index --root=/tmp/ubuild/st-gab --prefix=/usr dist/*.whl)
# Ensure Debian dist-packages location if pip installed into site-packages
if [ -d /tmp/ubuild/st-gab/usr/local/lib ]; then
  mkdir -p /tmp/ubuild/st-gab/usr/lib/python3/dist-packages /tmp/ubuild/st-gab/usr/bin
  cp -a /tmp/ubuild/st-gab/usr/local/lib/python*/dist-packages/* /tmp/ubuild/st-gab/usr/lib/python3/dist-packages/ 2>/dev/null || true
  cp -a /tmp/ubuild/st-gab/usr/local/bin/* /tmp/ubuild/st-gab/usr/bin/ 2>/dev/null || true
  rm -rf /tmp/ubuild/st-gab/usr/local
elif ls -d /tmp/ubuild/st-gab/usr/lib/python*/site-packages >/dev/null 2>&1; then
  mkdir -p /tmp/ubuild/st-gab/usr/lib/python3/dist-packages
  cp -a /tmp/ubuild/st-gab/usr/lib/python*/site-packages/* /tmp/ubuild/st-gab/usr/lib/python3/dist-packages/
  rm -rf /tmp/ubuild/st-gab/usr/lib/python3.*
fi
install -Dm644 "$GAB_SRC/gabbee.png" /tmp/ubuild/st-gab/usr/share/icons/hicolor/256x256/apps/gabbee.png
install -Dm644 "$GAB_SRC/share/ibus/component/gabbee.xml" /tmp/ubuild/st-gab/usr/share/ibus/component/gabbee.xml
install -Dm644 "$GAB_SRC/share/applications/gabbee-bar.desktop" /tmp/ubuild/st-gab/usr/share/applications/gabbee-bar.desktop
install -Dm644 "$GAB_SRC/share/dbus-1/services/org.qindaqt.Voice1.service" /tmp/ubuild/st-gab/usr/share/dbus-1/services/org.qindaqt.Voice1.service
install -Dm644 /build/overlay-assets/gabbee-voice-watchdog.service /tmp/ubuild/st-gab/usr/lib/systemd/user/gabbee-voice-watchdog.service
install -Dm644 "$GAB_SRC/share/systemd/user/gabbee-voice-watchdog.timer" /tmp/ubuild/st-gab/usr/lib/systemd/user/gabbee-voice-watchdog.timer
mkdir -p /tmp/ubuild/st-gab/usr/lib/systemd/user/timers.target.wants
ln -s ../gabbee-voice-watchdog.timer /tmp/ubuild/st-gab/usr/lib/systemd/user/timers.target.wants/gabbee-voice-watchdog.timer
install -Dm644 "$GAB_SRC/share/systemd/user/xdg-desktop-portal.service.d/90-gabbee-physical-session.conf" \
  /tmp/ubuild/st-gab/usr/lib/systemd/user/xdg-desktop-portal.service.d/90-gabbee-physical-session.conf
make_deb gabbee 0.1.0+20261120-1 all \
  "python3, python3-pyqt6, python3-dotenv, python3-requests, python3-websockets, python3-secretstorage, python3-jeepney, python3-dbus, python3-gi, gir1.2-atspi-2.0, gir1.2-ibus-1.0, pipewire-bin, wl-clipboard, ibus, dotool, openssh-client, systemd, libcanberra0" \
  "Push-to-talk dictation, QindaQt Voice1, and bounded desktop recovery" \
  /tmp/ubuild/st-gab
rm -rf /tmp/ubuild/gab /tmp/ubuild/st-gab
fi

# 13. qindaqt-sddm-pam & qindaqt-full
ST=/tmp/ubuild/st-sddmpam; rm -rf "$ST" && mkdir -p "$ST/usr/bin"
cat > "$ST/usr/bin/qindaqt-configure-sddm-pam" <<SCRIPT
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
chmod 0755 "$ST/usr/bin/qindaqt-configure-sddm-pam"
make_deb qindaqt-sddm-pam 1.0.0-1 all "sddm, qindaqt-desktop" "SDDM PAM integration helper for pam_qindaqt_keyring" "$ST"
rm -rf "$ST"

ST=/tmp/ubuild/st-full; rm -rf "$ST" && mkdir -p "$ST"
make_deb qindaqt-full 2026.12.08-1 all \
  "qt6-wayland, qindaqt-kwin, qindatk, qindatk-raster, qindaqt-desktop, qindaqt-system-monitor, qindaqt-removable-media, qindalink, qindaoffice, qindaweb, qindaweb-agent, qindafox-bin, qindafirewall, qqterm, qqmpv, qindaarchive, gabbee, dotool, qinda-icons, qinda-seven, qinda-breeze-painted, qinda-breeze-handdrawn, qindaqt-lock-pam, qindaqt-xdg-menu, qindaqt-printing, qindaqt-sddm-pam, qindaqt-fonts-barlow, sddm, network-manager, pipewire, pipewire-pulse, pipewire-alsa, wireplumber, power-profiles-daemon, xdg-desktop-portal, xdg-desktop-portal-kde, xdg-desktop-portal-gtk, fonts-noto-core, fonts-noto-color-emoji, fonts-dejavu-core, fonts-hack, fonts-jetbrains-mono, fonts-wqy-microhei" \
  "Full QindaQt desktop suite metapackage for Ubuntu 26.10" \
  "$ST"
rm -rf "$ST"

echo "=== [UBUNTU] PHASE B APPS COMPLETE ==="
ls -lh /build/out/ubuntu-26.10-amd64/packages/
'
