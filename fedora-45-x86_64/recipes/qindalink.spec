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
