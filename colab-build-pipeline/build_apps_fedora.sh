#!/bin/bash
set -euo pipefail
ROOT=/chroots/fedora-45

chroot "$ROOT" bash -euo pipefail -c '
export LC_ALL=C
mkdir -p /root/rpmbuild/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
mkdir -p /build/out/fedora-45-x86_64/packages /build/out/fedora-45-x86_64/recipes

build_rpm() {
  local spec="$1"
  local name
  name=$(basename "$spec" .spec)
  if ls /build/out/fedora-45-x86_64/packages/${name}-*.rpm >/dev/null 2>&1; then
    echo ">>> [FEDORA] Skipping already built RPM: $name"
    return 0
  fi
  echo ""
  echo "============================================================"
  echo "  [FEDORA] BUILDING RPM: $name"
  echo "============================================================"
  cp -vf "$spec" /build/out/fedora-45-x86_64/recipes/
  rpmbuild -bb --define "_topdir /root/rpmbuild" --define "_smp_mflags -j$(nproc)" --define "debug_package %{nil}" --define "_binary_payload w6T8.zstdio" "$spec"
  local rpms=()
  while IFS= read -r f; do
    rpms+=("$f")
  done < <(find /root/rpmbuild/RPMS -name "*.rpm" -newer "$spec" ! -name "*-debuginfo-*" ! -name "*-debugsource-*" | sort)
  if [ "${#rpms[@]}" -eq 0 ]; then
    echo "ERROR: no RPM produced for $name" >&2
    exit 1
  fi
  for f in "${rpms[@]}"; do
    cp -vf "$f" /build/out/fedora-45-x86_64/packages/
  done
  dnf -C -y install --allowerasing --nogpgcheck "${rpms[@]}" || dnf -y install --allowerasing --nogpgcheck "${rpms[@]}"
}

# 1. qindaqt-system-monitor
cat > /root/rpmbuild/SPECS/qindaqt-system-monitor.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaqt-system-monitor
Version:        0.1.0.20261116
Release:        2%{?dist}
Summary:        QindaQt system monitor: dense QindaTK dashboard with detachable panels
License:        GPL-3.0-or-later
Requires:       qindaqt-desktop qindatk
%description
QindaQt system monitor dashboard.
%build
rm -rf /tmp/qsm-b && mkdir -p /tmp/qsm-b
tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz -C /tmp/qsm-b
cmake -B /tmp/qsm-b/b -S /tmp/qsm-b/QindaQt-93ed2f375e30e1f6ba6df89fe90381b0f557ea1d -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF \
  -DQINDAQT_BUILD_SHELL=OFF -DQINDAQT_BUILD_PRODUCTION_SHELL=OFF -DQINDAQT_BUILD_KWIN_PLUGIN=OFF \
  -DQINDAQT_BUILD_VIEWER=OFF -DQINDAQT_BUILD_SYSTEM_MONITOR=ON \
  -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF -DKDE_INSTALL_LIBEXECDIR=libexec
cmake --build /tmp/qsm-b/b --target qindaqt-system-monitor
%install
DESTDIR=%{buildroot} cmake --install /tmp/qsm-b/b --component SystemMonitor
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qsm.files
%files -f /tmp/qsm.files
EOF
build_rpm /root/rpmbuild/SPECS/qindaqt-system-monitor.spec
rm -rf /tmp/qsm-b

# 2. qindaqt-removable-media
cat > /root/rpmbuild/SPECS/qindaqt-removable-media.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaqt-removable-media
Version:        0.1.0.20261115
Release:        2%{?dist}
Summary:        QindaQt graphical removable-media prompts, mounting and safe removal
License:        GPL-3.0-or-later
Requires:       qindaqt-desktop udisks2 dosfstools exfatprogs e2fsprogs
%description
QindaQt removable media handler.
%build
rm -rf /tmp/qrm-b && mkdir -p /tmp/qrm-b
tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz -C /tmp/qrm-b
cmake -B /tmp/qrm-b/b -S /tmp/qrm-b/QindaQt-93ed2f375e30e1f6ba6df89fe90381b0f557ea1d -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF \
  -DKDE_INSTALL_LIBEXECDIR=libexec \
  -DQINDAQT_BUILD_KWIN_PLUGIN=OFF -DQINDAQT_BUILD_SHELL=OFF -DQINDAQT_BUILD_PRODUCTION_SHELL=OFF \
  -DQINDAQT_BUILD_VIEWER=OFF -DQINDAQT_BUILD_SYSTEM_MONITOR=OFF \
  -DQINDAQT_BUILD_QINDALUTRIS=OFF -DQINDAQT_BUILD_OBS_BRIDGE=OFF \
  -DQINDAQT_BUILD_REMOVABLE_MEDIA=ON -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF
cmake --build /tmp/qrm-b/b --target qindaqt-removable-media
%install
DESTDIR=%{buildroot} cmake --install /tmp/qrm-b/b --component RemovableMedia
install -Dm644 /build/overlay-assets/qindaqt-removable-media.desktop \
  %{buildroot}/etc/xdg/autostart/qindaqt-removable-media.desktop
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qrm.files
%files -f /tmp/qrm.files
EOF
build_rpm /root/rpmbuild/SPECS/qindaqt-removable-media.spec
rm -rf /tmp/qrm-b

# 3. qindalink
cat > /root/rpmbuild/SPECS/qindalink.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindalink
Version:        0.1.0.20261116
Release:        1%{?dist}
Summary:        QindaLink: phone companion for QindaQt desktop
License:        GPL-3.0-or-later
Requires:       qindaqt-desktop qindatk android-tools dbus systemd
%description
QindaLink phone companion service, application and screen mirror.
%build
rm -rf /tmp/qlnk-b && mkdir -p /tmp/qlnk-b
tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz -C /tmp/qlnk-b
sed -i "s|X509_NAME \*name = X509_get_subject_name(cert\.get());|X509_NAME *name = X509_NAME_new();|; s|X509_set_issuer_name(cert\.get(), name);|X509_set_subject_name(cert.get(), name); X509_set_issuer_name(cert.get(), name); X509_NAME_free(name);|" /tmp/qlnk-b/QindaQt-93ed2f375e30e1f6ba6df89fe90381b0f557ea1d/src/services/link_transport/src/identity.cpp
cmake -B /tmp/qlnk-b/b -S /tmp/qlnk-b/QindaQt-93ed2f375e30e1f6ba6df89fe90381b0f557ea1d -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF \
  -DQINDAQT_BUILD_KWIN_PLUGIN=OFF -DQINDAQT_BUILD_SHELL=OFF -DQINDAQT_BUILD_PRODUCTION_SHELL=OFF \
  -DQINDAQT_BUILD_VIEWER=OFF -DQINDAQT_BUILD_SYSTEM_MONITOR=OFF -DQINDAQT_BUILD_REMOVABLE_MEDIA=OFF \
  -DQINDAQT_BUILD_OBS_BRIDGE=OFF -DQINDAQT_BUILD_WINDOWS_RUNNER=OFF \
  -DQINDAQT_BUILD_ANDROID_MANAGER=OFF -DQINDAQT_BUILD_ANDROID_NATIVE_COLLECTOR=OFF \
  -DQINDAQT_BUILD_LINK_SERVICE=ON -DQINDAQT_BUILD_LINK_APP=ON -DQINDAQT_BUILD_LINK_MIRROR=ON \
  -DKDE_INSTALL_LIBEXECDIR=libexec -DQINDAQT_ENABLE_HOST_UINPUT_TESTS=OFF -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF
cmake --build /tmp/qlnk-b/b --target qindaqt-link-service qindaqt-link qindaqt-link-mirror
%install
for comp in QindaQtLink QindaLinkApp LinkMirror; do
  DESTDIR=%{buildroot} cmake --install /tmp/qlnk-b/b --component "$comp"
done
rm -rf %{buildroot}/usr/include/qindaqt/services/link_* %{buildroot}%{_libdir}/libqindaqt_link_*.a 2>/dev/null || true
rmdir --ignore-fail-on-non-empty -p %{buildroot}/usr/include/qindaqt/services 2>/dev/null || true
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qlnk.files
%files -f /tmp/qlnk.files
EOF
build_rpm /root/rpmbuild/SPECS/qindalink.spec
rm -rf /tmp/qlnk-b

# 4. qinda-seven
cat > /root/rpmbuild/SPECS/qinda-seven.spec <<'"'"'EOF'"'"'
Name:           qinda-seven
Version:        1.0.0.20260928
Release:        3%{?dist}
Summary:        Seven QindaQt themes with paired decorations and KDE color schemes
License:        Proprietary
BuildArch:      noarch
Requires:       qindaqt-desktop qinda-icons
%description
Seven QindaQt themes with paired decorations and KDE color schemes.
%build
rm -rf /tmp/qsev-b && mkdir -p /tmp/qsev-b
tar -xzf /build/sources/qindathemes-seven-7387de43.tar.gz -C /tmp/qsev-b
cmake -B /tmp/qsev-b/b -S /tmp/qsev-b/QindaThemes-7387de435541c29db07a455fb045ab1c8946a953 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DQINDA_THEMES_INSTALL_APPEARANCES=ON -DQINDA_THEMES_INSTALL_ICONS=OFF
cmake --build /tmp/qsev-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qsev-b/b
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qsev.files
%files -f /tmp/qsev.files
EOF
build_rpm /root/rpmbuild/SPECS/qinda-seven.spec
rm -rf /tmp/qsev-b

# 5. qqterm (QQ_Term 0.4.0)
cat > /root/rpmbuild/SPECS/qqterm.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qqterm
Version:        0.4.0
Release:        1%{?dist}
Summary:        QQ_Term - QindaTK terminal for the QindaQt desktop
License:        GPL-3.0-or-later
Requires:       qindaqt-desktop qindatk wqy-microhei-fonts
%description
QQ_Term terminal emulator built on QindaTK for the QindaQt desktop.
%build
rm -rf /tmp/qqterm-b && mkdir -p /tmp/qqterm-b
tar -xzf /build/sources/qqterm-215554ed2.tar.gz -C /tmp/qqterm-b
cmake -B /tmp/qqterm-b/b -S /tmp/qqterm-b/QindaQt_Apps-215554ed20982ae9419884176376f693ce1d5272 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build /tmp/qqterm-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qqterm-b/b
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qqterm.files
%files -f /tmp/qqterm.files
EOF
build_rpm /root/rpmbuild/SPECS/qqterm.spec
rm -rf /tmp/qqterm-b

# 6. qqmpv
cat > /root/rpmbuild/SPECS/qqmpv.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qqmpv
Version:        0.1.0.20260920
Release:        1%{?dist}
Summary:        QindaMPV media player with QindaTK UI and QindaQt global menus
License:        GPL-3.0-or-later
Requires:       qindaqt-desktop qindatk
%description
QindaMPV media player.
%build
rm -rf /tmp/qqmpv-b && mkdir -p /tmp/qqmpv-b
tar -xzf /build/sources/qindampv-26552d25.tar.gz -C /tmp/qqmpv-b
cmake -B /tmp/qqmpv-b/b -S /tmp/qqmpv-b/QindaMPV-26552d25069cc88ecc604223678000076a84aa3e -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build /tmp/qqmpv-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qqmpv-b/b
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qqmpv.files
%files -f /tmp/qqmpv.files
EOF
build_rpm /root/rpmbuild/SPECS/qqmpv.spec
rm -rf /tmp/qqmpv-b

# 7. qindaarchive
cat > /root/rpmbuild/SPECS/qindaarchive.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaarchive
Version:        0.1.2
Release:        1%{?dist}
Summary:        Native QindaTK archive manager for ZIP, 7z, RAR, tar and more
License:        LGPL-3.0-or-later
Requires:       qindatk 7zip
%description
QindaArchive native archive manager.
%build
rm -rf /tmp/qarch-b && mkdir -p /tmp/qarch-b
tar -xzf /build/sources/qindaarchive-449554c4.tar.gz -C /tmp/qarch-b
cmake -B /tmp/qarch-b/b -S /tmp/qarch-b/QindaArchive-449554c49fd219e5464d75ed909edd95bfa56f14 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build /tmp/qarch-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qarch-b/b
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qarch.files
%files -f /tmp/qarch.files
EOF
build_rpm /root/rpmbuild/SPECS/qindaarchive.spec
rm -rf /tmp/qarch-b

# 8. qindafirewall
cat > /root/rpmbuild/SPECS/qindafirewall.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindafirewall
Version:        0.1.0.20261031
Release:        4%{?dist}
Summary:        QindaFirewall - firewall settings and break-in alerts in plain English
License:        GPL-3.0-or-later
Requires:       qindaqt-desktop qindatk polkit iproute hwdata systemd nftables
%description
QindaFirewall plain-English firewall settings and break-in monitor.
%build
rm -rf /tmp/qfw-b && mkdir -p /tmp/qfw-b
tar -xzf /build/sources/qindafirewall-5d871924c.tar.gz -C /tmp/qfw-b
cmake -B /tmp/qfw-b/b -S /tmp/qfw-b/QindaFirewall-5d871924c9f70ecd6c3e0b446299787581dcd9af -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build /tmp/qfw-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qfw-b/b
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qfw.files
%files -f /tmp/qfw.files
EOF
build_rpm /root/rpmbuild/SPECS/qindafirewall.spec
rm -rf /tmp/qfw-b

# 9. qindaoffice
cat > /root/rpmbuild/SPECS/qindaoffice.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaoffice
Version:        0.1.0.20261121
Release:        1%{?dist}
Summary:        QindaQt Office: Write, Calc, Show, Note, Mail, Books, Base, Diagram, Plan
License:        GPL-3.0-or-later AND Apache-2.0 AND MIT
Requires:       qindaqt-desktop qindatk qindaqt-printing pipewire libreoffice qt6-qtmultimedia
%description
QindaQt Office complete productivity suite.
%build
rm -rf /tmp/qoff-b && mkdir -p /tmp/qoff-b
tar -xzf /build/sources/qindaoffice-e9508ac30.tar.gz -C /tmp/qoff-b
tar -xzf /build/sources/qxlsx-4e82d6c07.tar.gz -C /tmp/qoff-b
rm -rf /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319/third_party/QXlsx
mv /tmp/qoff-b/QXlsx-4e82d6c0726dcc39020cc5491d0de77f787c18ef \
   /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319/third_party/QXlsx
sed -i "s|changes\.append({cache, {}, {}})|changes.append(SelectorChange{cache, {}, {}})|g" /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319/libs/calc_engine/src/selector_author.cpp
sed -i "s|changes\.append({changed, {}, {}})|changes.append(SelectorChange{changed, {}, {}})|g; s|out->append({changed, {}, {}})|out->append(SelectorChange{changed, {}, {}})|g" /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319/libs/calc_engine/src/selector_sync.cpp
cmake -B /tmp/qoff-b/b -S /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF -DQQO_WITH_CHARTS=ON
cmake --build /tmp/qoff-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qoff-b/b
install -Dm644 /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319/third_party/QXlsx/LICENSE \
  %{buildroot}%{_datadir}/licenses/QindaOffice/QXlsx/LICENSE
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qoff.files
%files -f /tmp/qoff.files
EOF
build_rpm /root/rpmbuild/SPECS/qindaoffice.spec
rm -rf /tmp/qoff-b

# 10. qindafox-bin (155.0.1 runtime + natively compiled launcher)
cat > /root/rpmbuild/SPECS/qindafox-bin.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global __brp_strip %{nil}
%global __brp_strip_comment_note %{nil}
%global __brp_strip_static_archive %{nil}
%global __requires_exclude ^lib(moz|xul|gkcodecs|lgpllibs|nspr|plc4|plds4|nss|smime|ssl3|softokn|freebl).*$
%global __provides_exclude_from ^/opt/qindafox/.*$
Name:           qindafox-bin
Version:        155.0.1
Release:        2%{?dist}
Summary:        Firefox 155.0.1 adapted for QindaQt / QindaWeb with native launcher
License:        MPL-2.0 AND GPL-2.0-only AND LGPL-2.1-only AND GPL-3.0-or-later
Requires:       qt6-qtbase-gui gtk3 cairo gdk-pixbuf2 pango glib2 alsa-lib fontconfig freetype dbus psmisc at-spi2-core
%description
QindaFox 155.0.1 prebuilt browser engine required by QindaWeb.
%build
rm -rf /tmp/qfox-b && mkdir -p /tmp/qfox-b
cp -a /build/overlay-assets/qindafox-src /tmp/qfox-b/src
cmake -B /tmp/qfox-b/b -S /tmp/qfox-b/src -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF \
  -DQINDAFOX_FIREFOX_DIR=/opt/qindafox
cmake --build /tmp/qfox-b/b --target qindafox
%install
mkdir -p %{buildroot}/opt
tar --zstd -xf /build/qindafox-runtime-155.0.1.tar.zst -C %{buildroot}/opt
echo "This installation is managed by RPM/DNF." > %{buildroot}/opt/qindafox/is-packaged-app
install -Dm755 /tmp/qfox-b/b/qindafox %{buildroot}/usr/libexec/qindafox/qindafox-launcher
install -Dm755 /build/overlay-assets/qindafox-profile-launcher %{buildroot}/usr/libexec/qindafox/qindafox-profile-launcher
mkdir -p %{buildroot}/usr/bin
ln -s ../libexec/qindafox/qindafox-profile-launcher %{buildroot}/usr/bin/qindafox
install -Dm644 /tmp/qfox-b/src/data/org.qindaqt.QindaFox.desktop %{buildroot}/usr/share/applications/org.qindaqt.QindaFox.desktop
for sz in 16 32 48 64 128 256 512; do
  install -Dm644 "/tmp/qfox-b/src/data/icons/hicolor/${sz}x${sz}/apps/qindafox.png" \
    "%{buildroot}/usr/share/icons/hicolor/${sz}x${sz}/apps/qindafox.png"
done
rm -rf /tmp/qfox-b
%files
/opt/qindafox
/usr/bin/qindafox
/usr/libexec/qindafox/*
/usr/share/applications/org.qindaqt.QindaFox.desktop
/usr/share/icons/hicolor/*/apps/qindafox.png
EOF
build_rpm /root/rpmbuild/SPECS/qindafox-bin.spec

# 11. qindaweb + qindaweb-agent
cat > /root/rpmbuild/SPECS/qindaweb.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaweb
Version:        0.4.0.alpha1
Release:        8%{?dist}
Summary:        Native QindaTK Gecko browser with tablet controls and QindaQt integration
License:        GPL-3.0-or-later AND LGPL-2.0-or-later AND MIT
Requires:       python3 python3-adblock qindatk qindaqt-desktop qindafox-bin = 155.0.1 qt6-qtwayland bubblewrap dbus polkit
%description
QindaWeb native browser powered by QindaTK and QindaFox 155.0.1.
%package -n qindaweb-agent
Summary:        Native QindaWeb browser controls for agent clients
BuildArch:      noarch
Requires:       qindatk qindaweb
%description -n qindaweb-agent
QindaWeb native agent plugins and client examples.
%build
rm -rf /tmp/qweb-b && mkdir -p /tmp/qweb-b
tar -xzf /build/sources/qindaweb-4019c50b5.tar.gz -C /tmp/qweb-b
cmake -B /tmp/qweb-b/b -S /tmp/qweb-b/QindaWeb-4019c50b5abd984785a693a3132c1e7e47087203 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF -DQINDAWEB_PYTHON=/usr/bin/python3 -DPython3_EXECUTABLE=/usr/bin/python3 \
  -DQINDAWEB_REQUIRE_DESKTOP_SDK=ON
cmake --build /tmp/qweb-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qweb-b/b
test -f %{buildroot}/usr/share/qindaweb/bridge/Bridge.sys.mjs
chmod -R go-w %{buildroot}/usr/share/qindaweb/bridge
mkdir -p %{buildroot}/usr/share/qindaweb-agent
cp -a /build/overlay-assets/qindaweb-agent/data/agent/. %{buildroot}/usr/share/qindaweb-agent/
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qweb-all.files
grep "^\"/usr/share/qindaweb-agent/" /tmp/qweb-all.files > /tmp/qweb-agent.files
grep -v "^\"/usr/share/qindaweb-agent/" /tmp/qweb-all.files > /tmp/qweb-main.files
%files -f /tmp/qweb-main.files
%files -n qindaweb-agent -f /tmp/qweb-agent.files
EOF
build_rpm /root/rpmbuild/SPECS/qindaweb.spec
rm -rf /tmp/qweb-b

# 12. gabbee
cat > /root/rpmbuild/SPECS/gabbee.spec <<'"'"'EOF'"'"'
Name:           gabbee
Version:        0.1.0.20261120
Release:        1%{?dist}
Summary:        Push-to-talk dictation, QindaQt Voice1, and bounded desktop recovery
License:        GPL-3.0-or-later
BuildArch:      noarch
Requires:       python3 python3-pyqt6 python3-dotenv python3-requests python3-websockets
Requires:       python3-secretstorage python3-jeepney python3-dbus python3-gobject
Requires:       at-spi2-core pipewire-utils wl-clipboard ibus dotool openssh-clients systemd libcanberra
%description
Gabbee dictation and QindaQt Voice1 provider.
%build
rm -rf /tmp/gab-b && mkdir -p /tmp/gab-b
tar -xzf /build/sources/gabbee-2701fd49.tar.gz -C /tmp/gab-b
cd /tmp/gab-b/gabbee-2701fd4997a6b29083d2fe5c46cec51eecc23965
/usr/bin/python3 -m pip wheel --no-deps --no-build-isolation -w dist .
%install
cd /tmp/gab-b/gabbee-2701fd4997a6b29083d2fe5c46cec51eecc23965
/usr/bin/python3 -m pip install --no-deps --no-index --root=%{buildroot} --prefix=/usr dist/*.whl
sed -i "1s|^#!/usr/sbin/python|#!/usr/bin/python|" %{buildroot}/usr/bin/* || true
install -Dm644 gabbee.png %{buildroot}/usr/share/icons/hicolor/256x256/apps/gabbee.png
install -Dm644 share/ibus/component/gabbee.xml %{buildroot}/usr/share/ibus/component/gabbee.xml
install -Dm644 share/applications/gabbee-bar.desktop %{buildroot}/usr/share/applications/gabbee-bar.desktop
install -Dm644 share/dbus-1/services/org.qindaqt.Voice1.service %{buildroot}/usr/share/dbus-1/services/org.qindaqt.Voice1.service
install -Dm644 /build/overlay-assets/gabbee-voice-watchdog.service %{buildroot}/usr/lib/systemd/user/gabbee-voice-watchdog.service
install -Dm644 share/systemd/user/gabbee-voice-watchdog.timer %{buildroot}/usr/lib/systemd/user/gabbee-voice-watchdog.timer
mkdir -p %{buildroot}/usr/lib/systemd/user/timers.target.wants
ln -s ../gabbee-voice-watchdog.timer %{buildroot}/usr/lib/systemd/user/timers.target.wants/gabbee-voice-watchdog.timer
install -Dm644 share/systemd/user/xdg-desktop-portal.service.d/90-gabbee-physical-session.conf \
  %{buildroot}/usr/lib/systemd/user/xdg-desktop-portal.service.d/90-gabbee-physical-session.conf
%files
/usr/bin/*
/usr/lib/python*/site-packages/gabbee
/usr/lib/python*/site-packages/gabbee-*.dist-info
/usr/lib/systemd/user/*
/usr/share/applications/gabbee-bar.desktop
/usr/share/dbus-1/services/org.qindaqt.Voice1.service
/usr/share/ibus/component/gabbee.xml
/usr/share/icons/hicolor/256x256/apps/gabbee.png
EOF
build_rpm /root/rpmbuild/SPECS/gabbee.spec
rm -rf /tmp/gab-b

# 13. qindaqt-sddm-pam & qindaqt-full
cat > /root/rpmbuild/SPECS/qindaqt-full.spec <<'"'"'EOF'"'"'
Name:           qindaqt-full
Version:        2026.12.08
Release:        1%{?dist}
Summary:        Full QindaQt desktop suite metapackage for Fedora 45
License:        GPL-3.0-or-later
BuildArch:      noarch
Requires:       qt6-qtwayland qindaqt-kwin qindatk qindatk-raster qindaqt-desktop
Requires:       qindaqt-system-monitor qindaqt-removable-media qindalink
Requires:       qindaoffice qindaweb qindaweb-agent qindafox-bin qindafirewall qqterm qqmpv qindaarchive
Requires:       gabbee dotool qinda-icons qinda-seven qinda-breeze-painted qinda-breeze-handdrawn
Requires:       qindaqt-lock-pam qindaqt-xdg-menu qindaqt-printing qindaqt-sddm-pam qindaqt-fonts-barlow
Requires:       sddm NetworkManager pipewire pipewire-pulseaudio pipewire-alsa wireplumber power-profiles-daemon
Requires:       xdg-desktop-portal xdg-desktop-portal-kde xdg-desktop-portal-gtk
Requires:       google-noto-sans-fonts dejavu-sans-fonts jetbrains-mono-fonts wqy-microhei-fonts
%description
Full QindaQt desktop suite: Desktop, KWin fork, QindaTK, QindaOffice, QindaWeb,
QindaFirewall, QQ_Term, QindaMPV, QindaArchive, QindaLink, Gabbee, themes and services.
%package -n qindaqt-sddm-pam
Summary:        SDDM PAM integration helper for pam_qindaqt_keyring
Requires:       sddm qindaqt-desktop
%description -n qindaqt-sddm-pam
Helper command qindaqt-configure-sddm-pam to wire pam_qindaqt_keyring.so into SDDM PAM.
%install
mkdir -p %{buildroot}/usr/bin
cat > %{buildroot}/usr/bin/qindaqt-configure-sddm-pam <<SCRIPT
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
chmod 0755 %{buildroot}/usr/bin/qindaqt-configure-sddm-pam
%files
%files -n qindaqt-sddm-pam
/usr/bin/qindaqt-configure-sddm-pam
EOF
build_rpm /root/rpmbuild/SPECS/qindaqt-full.spec

echo "=== [FEDORA] PHASE B APPS COMPLETE ==="
ls -lh /build/out/fedora-45-x86_64/packages/
'
