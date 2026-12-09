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
