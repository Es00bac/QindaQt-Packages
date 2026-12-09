%global __brp_check_rpaths %{nil}
%global __brp_strip %{nil}
%global __brp_strip_comment_note %{nil}
%global __brp_strip_static_archive %{nil}
%global __requires_exclude ^lib(moz|xul|gkcodecs|lgpllibs|nspr|plc4|plds4|nss|smime|ssl3|softokn|freebl).*$
%global __provides_exclude_from ^/opt/qindafox/.*$
Name:           qindafox-bin
Version:        155.0.1
Release:        2%{?dist}
Summary:        Firefox 155.0.1 adapted for QindaQt / QindaWeb with native launcher
License:        MPL-2.0 AND GPL-2.0-only AND LGPL-2.1-only AND GPL-3.0-or-later
Requires:       qt6-qtbase-gui gtk3 cairo gdk-pixbuf2 pango glib2 alsa-lib fontconfig freetype dbus psmisc at-spi2-core
%description
QindaFox 155.0.1 prebuilt browser engine required by QindaWeb.
%build
rm -rf /tmp/qfox-b && mkdir -p /tmp/qfox-b
cp -a /build/overlay-assets/qindafox-src /tmp/qfox-b/src
cmake -B /tmp/qfox-b/b -S /tmp/qfox-b/src -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF \
  -DQINDAFOX_FIREFOX_DIR=/opt/qindafox
cmake --build /tmp/qfox-b/b --target qindafox
%install
mkdir -p %{buildroot}/opt
tar --zstd -xf /build/qindafox-runtime-155.0.1.tar.zst -C %{buildroot}/opt
echo "This installation is managed by RPM/DNF." > %{buildroot}/opt/qindafox/is-packaged-app
install -Dm755 /tmp/qfox-b/b/qindafox %{buildroot}/usr/libexec/qindafox/qindafox-launcher
install -Dm755 /build/overlay-assets/qindafox-profile-launcher %{buildroot}/usr/libexec/qindafox/qindafox-profile-launcher
mkdir -p %{buildroot}/usr/bin
ln -s ../libexec/qindafox/qindafox-profile-launcher %{buildroot}/usr/bin/qindafox
install -Dm644 /tmp/qfox-b/src/data/org.qindaqt.QindaFox.desktop %{buildroot}/usr/share/applications/org.qindaqt.QindaFox.desktop
for sz in 16 32 48 64 128 256 512; do
  install -Dm644 "/tmp/qfox-b/src/data/icons/hicolor/${sz}x${sz}/apps/qindafox.png" \
    "%{buildroot}/usr/share/icons/hicolor/${sz}x${sz}/apps/qindafox.png"
done
rm -rf /tmp/qfox-b
%files
/opt/qindafox
/usr/bin/qindafox
/usr/libexec/qindafox/*
/usr/share/applications/org.qindaqt.QindaFox.desktop
/usr/share/icons/hicolor/*/apps/qindafox.png
