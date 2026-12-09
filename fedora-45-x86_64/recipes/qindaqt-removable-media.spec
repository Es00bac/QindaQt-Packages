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
