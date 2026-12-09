%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qqterm
Version:        0.4.0
Release:        1%{?dist}
Summary:        QQ_Term - QindaTK terminal for the QindaQt desktop
License:        GPL-3.0-or-later
Requires:       qindaqt-desktop qindatk wqy-microhei-fonts
%description
QQ_Term terminal emulator built on QindaTK for the QindaQt desktop.
%build
rm -rf /tmp/qqterm-b && mkdir -p /tmp/qqterm-b
tar -xzf /build/sources/qqterm-215554ed2.tar.gz -C /tmp/qqterm-b
cmake -B /tmp/qqterm-b/b -S /tmp/qqterm-b/QindaQt_Apps-215554ed20982ae9419884176376f693ce1d5272 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build /tmp/qqterm-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qqterm-b/b
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qqterm.files
%files -f /tmp/qqterm.files
