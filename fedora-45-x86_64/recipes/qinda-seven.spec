Name:           qinda-seven
Version:        1.0.0.20260928
Release:        3%{?dist}
Summary:        Seven QindaQt themes with paired decorations and KDE color schemes
License:        Proprietary
BuildArch:      noarch
Requires:       qindaqt-desktop qinda-icons
%description
Seven QindaQt themes with paired decorations and KDE color schemes.
%build
rm -rf /tmp/qsev-b && mkdir -p /tmp/qsev-b
tar -xzf /build/sources/qindathemes-seven-7387de43.tar.gz -C /tmp/qsev-b
cmake -B /tmp/qsev-b/b -S /tmp/qsev-b/QindaThemes-7387de435541c29db07a455fb045ab1c8946a953 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DQINDA_THEMES_INSTALL_APPEARANCES=ON -DQINDA_THEMES_INSTALL_ICONS=OFF
cmake --build /tmp/qsev-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qsev-b/b
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qsev.files
%files -f /tmp/qsev.files
