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
