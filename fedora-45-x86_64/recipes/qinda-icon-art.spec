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
