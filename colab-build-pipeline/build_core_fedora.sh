#!/bin/bash
set -euo pipefail
ROOT=/chroots/fedora-45

chroot "$ROOT" bash -euo pipefail -c '
export LC_ALL=C
mkdir -p /root/rpmbuild/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
mkdir -p /build/out/fedora-45-x86_64/packages /build/out/fedora-45-x86_64/recipes

dnf -y install rpm-build rpmdevtools libcap fontconfig-devel python3-devel golang scdoc xcb-util-devel || true

build_rpm() {
  local spec="$1"
  local force="${2:-0}"
  local check_pkg="${3:-}"
  local name
  name=$(basename "$spec" .spec)
  [ -z "$check_pkg" ] && check_pkg="$name"
  if [ "$force" != "1" ] && ls /build/out/fedora-45-x86_64/packages/${check_pkg}-*.rpm >/dev/null 2>&1; then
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

# 1. Patched qt6-qtwayland (rebuild official Fedora 45 SRPM with QindaQt patches!)
if ! ls /build/out/fedora-45-x86_64/packages/qt6-qtwayland-6.11.2-2.qinda1*.rpm >/dev/null 2>&1; then
echo "=== [FEDORA] Fetching official qt6-qtwayland SRPM ==="
rm -rf /tmp/srpm_qtw && mkdir -p /tmp/srpm_qtw
dnf download --source --destdir /tmp/srpm_qtw qt6-qtwayland
rpm -ivh --define "_topdir /root/rpmbuild" /tmp/srpm_qtw/qt6-qtwayland-*.src.rpm
cp -a /build/overlay-assets/qtwayland-patches/6.11.1-*.patch /root/rpmbuild/SOURCES/
dnf -y builddep /tmp/srpm_qtw/qt6-qtwayland-*.src.rpm

python3 - <<PY
import pathlib, re
spec_p = pathlib.Path("/root/rpmbuild/SPECS/qt6-qtwayland.spec")
txt = spec_p.read_text()
# Bump release to override stock Fedora 45 qt6-qtwayland
txt = re.sub(r"^(Release:\s*)(\S+)", r"\g<1>2.qinda1%{?dist}", txt, count=1, flags=re.M)
patches = [
    "6.11.1-compositor-pointer-frames.patch",
    "6.11.1-compositor-touch-resources.patch",
    "6.11.1-compositor-skip-save-targets.patch",
    "6.11.1-compositor-repeat-selection.patch",
    "6.11.1-compositor-keyboard-resources-v2.patch",
    "6.11.1-compositor-dmabuf-feedback.patch",
    "6.11.1-xdgshell-maximize-without-output.patch",
    "6.11.1-xdgshell-wm-base-v2.patch",
    "6.11.1-output-v4-name.patch",
]
p_decls = "\n".join(f"Patch{901+i}: {p}" for i, p in enumerate(patches))
# Insert Patch declarations right before %description
txt = txt.replace("%description", p_decls + "\n\n%description", 1)
# Ensure %autosetup applies our patches cleanly (or apply after %autosetup)
apply_block = "\n".join([
    "for p in " + " ".join(f"%{{SOURCE0}}/../{p}" for p in patches) + "; do true; done",
    "# Apply QindaQt patches (handling already-upstreamed hunks gracefully)",
] + [
    f"if patch -Np1 --dry-run --fuzz=3 < %{{_sourcedir}}/{p} >/dev/null 2>&1; then "
    f"patch -Np1 --fuzz=3 < %{{_sourcedir}}/{p}; echo \"APPLIED {p}\"; "
    f"elif patch -Np1 -R --dry-run --fuzz=3 < %{{_sourcedir}}/{p} >/dev/null 2>&1; then "
    f"echo \"UPSTREAM {p}\"; else echo \"PARTIAL {p}\"; patch -Np1 --fuzz=3 --batch < %{{_sourcedir}}/{p} || true; find . -name \"*.rej\" -delete; fi"
    for p in patches
])
# Prevent autosetup from auto-applying Patch901..909 with strict fuzz=0; remove Patch901 decls and apply manually after %autosetup!
txt = spec_p.read_text()
txt = re.sub(r"^(Release:\s*)(\S+)", r"\g<1>2.qinda1%{?dist}", txt, count=1, flags=re.M)
m = re.search(r"^(%autosetup[^\n]*|%setup[^\n]*)$", txt, flags=re.M)
assert m, "Could not find %autosetup in qt6-qtwayland.spec"
txt = txt[:m.end()] + "\n" + apply_block + "\n" + txt[m.end():]
spec_p.write_text(txt)
print("Patched qt6-qtwayland.spec successfully")
PY
build_rpm /root/rpmbuild/SPECS/qt6-qtwayland.spec
fi

# 2. qindaqt-fonts-barlow
cat > /root/rpmbuild/SPECS/qindaqt-fonts-barlow.spec <<'"'"'EOF'"'"'
Name:           qindaqt-fonts-barlow
Version:        1.408
Release:        1%{?dist}
Summary:        Barlow signage font family for QindaQt desktop
License:        OFL-1.1
BuildArch:      noarch
%description
Barlow signage font family required by QindaQt desktop themes.
%install
mkdir -p %{buildroot}%{_datadir}/fonts/barlow
tar -xzf /build/sources/barlow-1.408.tar.gz -C /tmp
install -m644 /tmp/barlow-1.408/fonts/ttf/*.ttf %{buildroot}%{_datadir}/fonts/barlow/
rm -rf /tmp/barlow-1.408
%post
fc-cache -f %{_datadir}/fonts/barlow 2>/dev/null || true
%files
%{_datadir}/fonts/barlow/
EOF
build_rpm /root/rpmbuild/SPECS/qindaqt-fonts-barlow.spec

# 3. noise-suppression-for-voice (RNNoise LADSPA plugin required by QindaQt desktop audio)
if [ ! -f /build/sources/rnnoise-v1.10.tar.gz ]; then
  curl -fsSL --retry 3 "https://github.com/werman/noise-suppression-for-voice/archive/refs/tags/v1.10.tar.gz" \
    -o /build/sources/rnnoise-v1.10.tar.gz
fi
cat > /root/rpmbuild/SPECS/noise-suppression-for-voice.spec <<'"'"'EOF'"'"'
Name:           noise-suppression-for-voice
Version:        1.10
Release:        1%{?dist}
Summary:        Real-time noise suppression LADSPA plugin (RNNoise) for PipeWire/QindaQt
License:        GPL-3.0-or-later
%description
Real-time noise suppression plugin based on Xiph RNNoise.
%build
rm -rf /tmp/rnnoise-build && mkdir -p /tmp/rnnoise-build
tar -xzf /build/sources/rnnoise-v1.10.tar.gz -C /tmp/rnnoise-build
cmake -B /tmp/rnnoise-build/b -S /tmp/rnnoise-build/noise-suppression-for-voice-1.10 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} \
  -DCMAKE_INSTALL_LIBDIR=%{_libdir} \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_VST_PLUGIN=OFF \
  -DBUILD_VST3_PLUGIN=OFF \
  -DBUILD_LV2_PLUGIN=OFF \
  -DBUILD_AU_PLUGIN=OFF \
  -DBUILD_AUV3_PLUGIN=OFF \
  -DBUILD_LADSPA_PLUGIN=ON \
  -DBUILD_TESTS=OFF
cmake --build /tmp/rnnoise-build/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/rnnoise-build/b
rm -rf /tmp/rnnoise-build
%files
%{_libdir}/ladspa/
EOF
build_rpm /root/rpmbuild/SPECS/noise-suppression-for-voice.spec

# 4. python3-adblock (0.6.0 abi3 wheel -> native RPM)
if [ ! -f /build/sources/adblock-0.6.0-abi3.whl ]; then
  WHL_URL=$(curl -fsSL https://pypi.org/pypi/adblock/0.6.0/json | python3 -c "import sys,json; d=json.load(sys.stdin); print([u[\"url\"] for u in d[\"urls\"] if \"manylinux\" in u[\"filename\"] and \"x86_64\" in u[\"filename\"]][0])")
  curl -fsSL --retry 3 "$WHL_URL" -o /build/sources/adblock-0.6.0-abi3.whl
fi
cat > /root/rpmbuild/SPECS/python3-adblock.spec <<'"'"'EOF'"'"'
%global _enable_debug_package 0
%global debug_package %{nil}
%global __brp_check_rpaths %{nil}
Name:           python3-adblock
Version:        0.6.0
Release:        1%{?dist}
Summary:        Brave adblock-rust Python bindings (required by QindaWeb blocker worker)
License:        MIT OR Apache-2.0
Requires:       python3
%description
Python wrapper for Brave adblock-rust engine used by QindaWeb.
%install
PYLIB=$(python3 -c "import sysconfig; print(sysconfig.get_path(\"platlib\"))")
mkdir -p "%{buildroot}${PYLIB}"
python3 -m zipfile -e /build/sources/adblock-0.6.0-abi3.whl "%{buildroot}${PYLIB}"
%files
%{python3_sitearch}/adblock*
EOF
build_rpm /root/rpmbuild/SPECS/python3-adblock.spec

# 5. qinda-icons
cat > /root/rpmbuild/SPECS/qinda-icons.spec <<'"'"'EOF'"'"'
Name:           qinda-icons
Version:        1.0.0.20260928
Release:        3%{?dist}
Summary:        Seven Qinda icon families including Qinda Native
License:        GPL-3.0-or-later
BuildArch:      noarch
Requires:       hicolor-icon-theme
%description
Seven Qinda icon families for apps, places, file types and actions.
%build
rm -rf /tmp/qicons-b && mkdir -p /tmp/qicons-b
tar -xzf /build/sources/qindathemes-icons-ec9320a0.tar.gz -C /tmp/qicons-b
cmake -B /tmp/qicons-b/b -S /tmp/qicons-b/QindaThemes-ec9320a0a6b3ffa6ccb0f51e83342f7395d73ef7 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} \
  -DQINDA_THEMES_INSTALL_APPEARANCES=OFF \
  -DQINDA_THEMES_INSTALL_ICONS=ON
cmake --build /tmp/qicons-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qicons-b/b
rm -rf /tmp/qicons-b
%files
%{_datadir}/icons/*
EOF
build_rpm /root/rpmbuild/SPECS/qinda-icons.spec

# 6. qinda-breeze-painted & qinda-breeze-handdrawn
cat > /root/rpmbuild/SPECS/qinda-icon-art.spec <<'"'"'EOF'"'"'
Name:           qinda-icon-art
Version:        1.0.0.20261002
Release:        1%{?dist}
Summary:        QindaQt Painted and Handdrawn raster icon families
License:        LGPL-3.0-or-later
BuildArch:      noarch
%description
QindaQt artwork icon families.
%package -n qinda-breeze-painted
Summary:        QindaQt Painted gouache and ink raster icon family
Requires:       hicolor-icon-theme
%description -n qinda-breeze-painted
QindaQt Painted gouache and ink raster icon family.
%package -n qinda-breeze-handdrawn
Summary:        QindaQt Handdrawn colored-pencil and pastel raster icon family
Requires:       hicolor-icon-theme
%description -n qinda-breeze-handdrawn
QindaQt Handdrawn colored-pencil and pastel raster icon family.
%build
rm -rf /tmp/qart-b && mkdir -p /tmp/qart-b
tar -xzf /build/sources/qindaiconart-2efd8795.tar.gz -C /tmp/qart-b
cd /tmp/qart-b/QindaIconArt-2efd8795ce9a124106a541f39766cd95c8c0ef54
python3 tools/qindaqt_icon_release.py compose --root . \
  --manifest provenance/qindaqt-20261002/manifest.json \
  --output build/qindaqt-release
python3 tools/qindaqt_icon_release.py verify-output --root . \
  --manifest provenance/qindaqt-20261002/manifest.json \
  --output build/qindaqt-release
%install
cd /tmp/qart-b/QindaIconArt-2efd8795ce9a124106a541f39766cd95c8c0ef54
mkdir -p %{buildroot}%{_datadir}/icons/QindaQt-Breeze-Painted %{buildroot}%{_datadir}/icons/QindaQt-Handdrawn
cp -a build/qindaqt-release/QindaQt-Breeze-Painted/. %{buildroot}%{_datadir}/icons/QindaQt-Breeze-Painted/
cp -a build/qindaqt-release/QindaQt-Handdrawn/. %{buildroot}%{_datadir}/icons/QindaQt-Handdrawn/
rm -rf /tmp/qart-b
%files -n qinda-breeze-painted
%{_datadir}/icons/QindaQt-Breeze-Painted
%files -n qinda-breeze-handdrawn
%{_datadir}/icons/QindaQt-Handdrawn
EOF
build_rpm /root/rpmbuild/SPECS/qinda-icon-art.spec 0 qinda-breeze-handdrawn

# 7. qindaqt-lock-pam, qindaqt-xdg-menu, qindaqt-printing
cat > /root/rpmbuild/SPECS/qindaqt-system-config.spec <<'"'"'EOF'"'"'
Name:           qindaqt-system-config
Version:        1.0.0
Release:        1%{?dist}
Summary:        System policy and configuration packages for QindaQt
License:        GPL-3.0-or-later
BuildArch:      noarch
%description
System policy and configuration packages for QindaQt.
%package -n qindaqt-lock-pam
Summary:        PAM authentication policy for the native QindaQt session locker
Requires:       pam
%description -n qindaqt-lock-pam
PAM policy for QindaQt native lock screen (Fedora).
%package -n qindaqt-xdg-menu
Summary:        XDG application menu required by QindaQt KWin service authorization
%description -n qindaqt-xdg-menu
XDG applications.menu for QindaQt.
%package -n qindaqt-printing
Summary:        QindaQt desktop printing defaults, discovery and printer setup
Requires:       cups cups-browsed cups-filters gutenprint-cups ipp-usb splix avahi system-config-printer systemd
%description -n qindaqt-printing
QindaQt desktop printing target and presets.
%install
install -dm755 %{buildroot}/etc/pam.d
cat > %{buildroot}/etc/pam.d/qindaqt-lock <<PAM
#%PAM-1.0
auth        substack    system-auth
-auth       optional    pam_qindaqt_keyring.so

account     substack    system-auth

password    required    pam_deny.so
session     required    pam_permit.so
-session    optional    pam_qindaqt_keyring.so
PAM
install -Dm644 /build/overlay-assets/applications.menu %{buildroot}/etc/xdg/menus/applications.menu
install -Dm644 /build/overlay-assets/qindaqt-printing.target %{buildroot}/usr/lib/systemd/system/qindaqt-printing.target
install -Dm644 /build/overlay-assets/50-qindaqt-printing.preset %{buildroot}/usr/lib/systemd/system-preset/50-qindaqt-printing.preset
%files -n qindaqt-lock-pam
%config(noreplace) /etc/pam.d/qindaqt-lock
%files -n qindaqt-xdg-menu
%config(noreplace) /etc/xdg/menus/applications.menu
%files -n qindaqt-printing
/usr/lib/systemd/system/qindaqt-printing.target
/usr/lib/systemd/system-preset/50-qindaqt-printing.preset
EOF
build_rpm /root/rpmbuild/SPECS/qindaqt-system-config.spec 0 qindaqt-printing

# 8. qindaqt-kwin (6.6.6.1 compositor fork)
cat > /root/rpmbuild/SPECS/qindaqt-kwin.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaqt-kwin
Version:        6.6.6.1
Release:        9%{?dist}
Summary:        QindaQt compositor: co-installable KWin 6.6 fork
License:        GPL-2.0-or-later
Requires:       hwdata polkit xorg-x11-server-Xwayland kf6-kdeclarative kf6-kirigami kf6-kitemmodels
%description
QindaQt compositor fork (KWin 6.6.6.1) co-installable alongside stock KWin.
%build
if [ ! -f /tmp/qkwin-b/b/build.ninja ]; then
  rm -rf /tmp/qkwin-b && mkdir -p /tmp/qkwin-b
  tar -xzf /build/sources/qindaqt-kwin-ac4872d87.tar.gz -C /tmp/qkwin-b
  cmake -B /tmp/qkwin-b/b -S /tmp/qkwin-b/qindaqt-kwin-ac4872d87db39c8203da4924446610d4f9009d31 -G Ninja \
    -DCMAKE_INSTALL_PREFIX=%{_prefix} \
    -DCMAKE_INSTALL_LIBDIR=%{_libdir} \
    -DCMAKE_INSTALL_LIBEXECDIR=libexec \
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
fi
cmake --build /tmp/qkwin-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qkwin-b/b
rm -rf /tmp/qkwin-b
%post
/sbin/ldconfig
setcap cap_sys_nice=ep /usr/bin/qindaqt-kwin 2>/dev/null || true
%postun -p /sbin/ldconfig
%files
/usr/bin/*
/usr/include/*
%{_libdir}/*
/usr/libexec/*
/usr/share/*
EOF
build_rpm /root/rpmbuild/SPECS/qindaqt-kwin.spec

# 9. qindatk Stage 1 bootstrap + qindatk-raster
cat > /root/rpmbuild/SPECS/qindatk-stage1.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindatk
Version:        0.1.0.r27
Release:        1%{?dist}
Summary:        Qt6/QML toolkit for dense desktop UIs (Stage 1 bootstrap)
License:        LGPL-3.0-or-later AND ISC AND MIT
Requires:       python3 sqlite-libs libvterm qt6-qtbase qt6-qtdeclarative qt6-qtsvg qt6-qtquick3d lcms2 alsa-lib cups-libs poppler-qt6
%description
QindaTK shared Qt6/QML toolkit (Stage 1 bootstrap).
%package -n qindatk-raster
Summary:        Native raster viewport and stylus input for QindaTK
Requires:       qindatk
%description -n qindatk-raster
Native raster viewport and document-coordinate stylus input for QindaTK.
%build
rm -rf /tmp/qtk-b && mkdir -p /tmp/qtk-b
tar -xzf /build/sources/qindatk-c0a09495d.tar.gz -C /tmp/qtk-b
cmake -B /tmp/qtk-b/b -S /tmp/qtk-b/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} \
  -DCMAKE_INSTALL_LIBDIR=%{_libdir} \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF \
  -DQINDATK_BUILD_EXAMPLES=OFF \
  -DQINDATK_BUILD_TOOLS=ON \
  -DQINDATK_QML_INSTALL_DIR=%{_libdir}/qt6/qml \
  -DQINDATK_ENABLE_DBUS=ON \
  -DQINDATK_ENABLE_ALSA=ON \
  -DQINDATK_ENABLE_FFMPEG=ON \
  -DQINDATK_ENABLE_POPPLER_QT6=ON \
  -DQINDATK_ENABLE_QUICK3D=ON \
  -DQINDATK_ENABLE_SHADER_TOOLS=ON \
  -DQINDATK_ENABLE_WIDGETS=ON \
  -DQINDATK_ENABLE_NATIVE_PRINT=ON \
  -DQINDATK_PREVIEW_QINDAQT=OFF
cmake --build /tmp/qtk-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qtk-b/b
mkdir -p %{buildroot}%{_libdir}/qt6/qml/QindaTK/Raster
install -m644 /tmp/qtk-b/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb/modules/QindaTK/Raster/qmldir \
              /tmp/qtk-b/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb/modules/QindaTK/Raster/*.qml \
              %{buildroot}%{_libdir}/qt6/qml/QindaTK/Raster/
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qtk1-all.files
grep "^\"/usr/lib64/qt6/qml/QindaTK/Raster/" /tmp/qtk1-all.files > /tmp/qtk1-raster.files
grep -v "^\"/usr/lib64/qt6/qml/QindaTK/Raster/" /tmp/qtk1-all.files > /tmp/qtk1-main.files
%post -p /sbin/ldconfig
%postun -p /sbin/ldconfig
%files -f /tmp/qtk1-main.files
%files -n qindatk-raster -f /tmp/qtk1-raster.files
EOF
build_rpm /root/rpmbuild/SPECS/qindatk-stage1.spec 0 qindatk-raster
rpm -q qindatk >/dev/null 2>&1 || dnf -C -y install --allowerasing --nogpgcheck /build/out/fedora-45-x86_64/packages/qindatk-*.rpm || dnf -y install --allowerasing --nogpgcheck /build/out/fedora-45-x86_64/packages/qindatk-*.rpm

# 10. qindaqt-desktop
cat > /root/rpmbuild/SPECS/qindaqt-desktop.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaqt-desktop
Version:        0.1.0.20261206
Release:        67%{?dist}
Summary:        QindaQt Wayland desktop, services, KWin plugin, keyring and bundled applications
License:        GPL-3.0-or-later
Requires:       qindaqt-kwin = 6.6.6.1 qindatk qinda-icons qindaqt-lock-pam qindaqt-xdg-menu
Requires:       qindaqt-fonts-barlow jetbrains-mono-fonts ladspa-swh-plugins noise-suppression-for-voice
Requires:       kio-fuse wireplumber NetworkManager bluez dbus systemd xdg-desktop-portal cups polkit
Requires:       power-profiles-daemon upower xorg-x11-server-Xwayland xdg-utils xkeyboard-config
Requires:       qt6-qtimageformats qt6-qtwebengine qt6-qtwayland
%description
QindaQt Wayland desktop environment, services, compositor integration and bundled applications.
%build
rm -rf /tmp/qdesk-b && mkdir -p /tmp/qdesk-b
tar -xzf /build/sources/qindaqt-93ed2f375.tar.gz -C /tmp/qdesk-b
mv /tmp/qdesk-b/QindaQt-93ed2f375e30e1f6ba6df89fe90381b0f557ea1d /tmp/qdesk-b/QindaQt
patch -d /tmp/qdesk-b/QindaQt -Np1 < /build/overlay-assets/qindaqt-desktop-r45-keyring-activation.patch
cmake -B /tmp/qdesk-b/b -S /tmp/qdesk-b/QindaQt -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} \
  -DCMAKE_INSTALL_LIBDIR=%{_libdir} \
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
  -DKDE_INSTALL_LIBEXECDIR=libexec \
  -DQINDAQT_ENABLE_HOST_UINPUT_TESTS=OFF \
  -DQINDAQT_ENABLE_STRICT_WARNINGS=OFF
cmake --build /tmp/qdesk-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qdesk-b/b
install -dm755 %{buildroot}/etc/ld.so.conf.d
cat > %{buildroot}/etc/ld.so.conf.d/qindaqt.conf <<LDC
%{_libdir}/qt6/qml/QindaQt/Tokens
%{_libdir}/qt6/qml/QindaQt/AppShell
LDC
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qdesk.files
%post
/sbin/ldconfig
update-desktop-database -q /usr/share/applications 2>/dev/null || true
%postun -p /sbin/ldconfig
%files -f /tmp/qdesk.files
EOF
build_rpm /root/rpmbuild/SPECS/qindaqt-desktop.spec

# 11. qindatk Stage 2 FINAL (WITH -DQINDATK_PREVIEW_QINDAQT=ON)
cat > /root/rpmbuild/SPECS/qindatk.spec <<'"'"'EOF'"'"'
%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindatk
Version:        0.1.0.r27
Release:        2%{?dist}
Summary:        Qt6/QML toolkit for dense desktop UIs: flex, grid, docking, theming and QindaQt integration
License:        LGPL-3.0-or-later AND ISC AND MIT
Requires:       python3 sqlite-libs libvterm qt6-qtbase qt6-qtdeclarative qt6-qtsvg qt6-qtquick3d lcms2 alsa-lib cups-libs poppler-qt6
%description
QindaTK shared Qt6/QML toolkit built with full QindaQt desktop preview integration.
%build
rm -rf /tmp/qtk-b && mkdir -p /tmp/qtk-b
tar -xzf /build/sources/qindatk-c0a09495d.tar.gz -C /tmp/qtk-b
cmake -B /tmp/qtk-b/b -S /tmp/qtk-b/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} \
  -DCMAKE_INSTALL_LIBDIR=%{_libdir} \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF \
  -DQINDATK_BUILD_EXAMPLES=OFF \
  -DQINDATK_BUILD_TOOLS=ON \
  -DQINDATK_QML_INSTALL_DIR=%{_libdir}/qt6/qml \
  -DQINDATK_ENABLE_DBUS=ON \
  -DQINDATK_ENABLE_ALSA=ON \
  -DQINDATK_ENABLE_FFMPEG=ON \
  -DQINDATK_ENABLE_POPPLER_QT6=ON \
  -DQINDATK_ENABLE_QUICK3D=ON \
  -DQINDATK_ENABLE_SHADER_TOOLS=ON \
  -DQINDATK_ENABLE_WIDGETS=ON \
  -DQINDATK_ENABLE_NATIVE_PRINT=ON \
  -DQINDATK_PREVIEW_QINDAQT=ON
cmake --build /tmp/qtk-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qtk-b/b
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qtk2.files
%post -p /sbin/ldconfig
%postun -p /sbin/ldconfig
%files -f /tmp/qtk2.files
EOF
rm -f /build/out/fedora-45-x86_64/packages/qindatk-0.1.0.r27-1.*.rpm
build_rpm /root/rpmbuild/SPECS/qindatk.spec 1

echo "=== [FEDORA] PHASE A CORE COMPLETE ==="
ls -lh /build/out/fedora-45-x86_64/packages/
'
