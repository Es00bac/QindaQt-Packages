%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaarchive
Version:        0.1.2
Release:        1%{?dist}
Summary:        Native QindaTK archive manager for ZIP, 7z, RAR, tar and more
License:        LGPL-3.0-or-later
Requires:       qindatk 7zip
%description
QindaArchive native archive manager.
%build
rm -rf /tmp/qarch-b && mkdir -p /tmp/qarch-b
tar -xzf /build/sources/qindaarchive-449554c4.tar.gz -C /tmp/qarch-b
cmake -B /tmp/qarch-b/b -S /tmp/qarch-b/QindaArchive-449554c49fd219e5464d75ed909edd95bfa56f14 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build /tmp/qarch-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qarch-b/b
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qarch.files
%files -f /tmp/qarch.files
