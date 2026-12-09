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
