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
