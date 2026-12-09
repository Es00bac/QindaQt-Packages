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
