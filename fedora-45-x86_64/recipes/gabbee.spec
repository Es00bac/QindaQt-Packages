Name:           gabbee
Version:        0.1.0.20261120
Release:        1%{?dist}
Summary:        Push-to-talk dictation, QindaQt Voice1, and bounded desktop recovery
License:        GPL-3.0-or-later
BuildArch:      noarch
Requires:       python3 python3-pyqt6 python3-dotenv python3-requests python3-websockets
Requires:       python3-secretstorage python3-jeepney python3-dbus python3-gobject
Requires:       at-spi2-core pipewire-utils wl-clipboard ibus dotool openssh-clients systemd libcanberra
%description
Gabbee dictation and QindaQt Voice1 provider.
%build
rm -rf /tmp/gab-b && mkdir -p /tmp/gab-b
tar -xzf /build/sources/gabbee-2701fd49.tar.gz -C /tmp/gab-b
cd /tmp/gab-b/gabbee-2701fd4997a6b29083d2fe5c46cec51eecc23965
/usr/bin/python3 -m pip wheel --no-deps --no-build-isolation -w dist .
%install
cd /tmp/gab-b/gabbee-2701fd4997a6b29083d2fe5c46cec51eecc23965
/usr/bin/python3 -m pip install --no-deps --no-index --root=%{buildroot} --prefix=/usr dist/*.whl
sed -i "1s|^#!/usr/sbin/python|#!/usr/bin/python|" %{buildroot}/usr/bin/* || true
install -Dm644 gabbee.png %{buildroot}/usr/share/icons/hicolor/256x256/apps/gabbee.png
install -Dm644 share/ibus/component/gabbee.xml %{buildroot}/usr/share/ibus/component/gabbee.xml
install -Dm644 share/applications/gabbee-bar.desktop %{buildroot}/usr/share/applications/gabbee-bar.desktop
install -Dm644 share/dbus-1/services/org.qindaqt.Voice1.service %{buildroot}/usr/share/dbus-1/services/org.qindaqt.Voice1.service
install -Dm644 /build/overlay-assets/gabbee-voice-watchdog.service %{buildroot}/usr/lib/systemd/user/gabbee-voice-watchdog.service
install -Dm644 share/systemd/user/gabbee-voice-watchdog.timer %{buildroot}/usr/lib/systemd/user/gabbee-voice-watchdog.timer
mkdir -p %{buildroot}/usr/lib/systemd/user/timers.target.wants
ln -s ../gabbee-voice-watchdog.timer %{buildroot}/usr/lib/systemd/user/timers.target.wants/gabbee-voice-watchdog.timer
install -Dm644 share/systemd/user/xdg-desktop-portal.service.d/90-gabbee-physical-session.conf \
  %{buildroot}/usr/lib/systemd/user/xdg-desktop-portal.service.d/90-gabbee-physical-session.conf
%files
/usr/bin/*
/usr/lib/python*/site-packages/gabbee
/usr/lib/python*/site-packages/gabbee-*.dist-info
/usr/lib/systemd/user/*
/usr/share/applications/gabbee-bar.desktop
/usr/share/dbus-1/services/org.qindaqt.Voice1.service
/usr/share/ibus/component/gabbee.xml
/usr/share/icons/hicolor/256x256/apps/gabbee.png
