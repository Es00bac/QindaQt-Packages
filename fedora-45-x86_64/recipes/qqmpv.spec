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
