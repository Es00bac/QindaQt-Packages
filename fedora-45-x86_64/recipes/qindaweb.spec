%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaweb
Version:        0.4.0.alpha1
Release:        8%{?dist}
Summary:        Native QindaTK Gecko browser with tablet controls and QindaQt integration
License:        GPL-3.0-or-later AND LGPL-2.0-or-later AND MIT
Requires:       python3 python3-adblock qindatk qindaqt-desktop qindafox-bin = 155.0.1 qt6-qtwayland bubblewrap dbus polkit
%description
QindaWeb native browser powered by QindaTK and QindaFox 155.0.1.
%package -n qindaweb-agent
Summary:        Native QindaWeb browser controls for agent clients
BuildArch:      noarch
Requires:       qindatk qindaweb
%description -n qindaweb-agent
QindaWeb native agent plugins and client examples.
%build
rm -rf /tmp/qweb-b && mkdir -p /tmp/qweb-b
tar -xzf /build/sources/qindaweb-4019c50b5.tar.gz -C /tmp/qweb-b
cmake -B /tmp/qweb-b/b -S /tmp/qweb-b/QindaWeb-4019c50b5abd984785a693a3132c1e7e47087203 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF -DQINDAWEB_PYTHON=/usr/bin/python3 -DPython3_EXECUTABLE=/usr/bin/python3 \
  -DQINDAWEB_REQUIRE_DESKTOP_SDK=ON
cmake --build /tmp/qweb-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qweb-b/b
test -f %{buildroot}/usr/share/qindaweb/bridge/Bridge.sys.mjs
chmod -R go-w %{buildroot}/usr/share/qindaweb/bridge
mkdir -p %{buildroot}/usr/share/qindaweb-agent
cp -a /build/overlay-assets/qindaweb-agent/data/agent/. %{buildroot}/usr/share/qindaweb-agent/
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qweb-all.files
grep "^\"/usr/share/qindaweb-agent/" /tmp/qweb-all.files > /tmp/qweb-agent.files
grep -v "^\"/usr/share/qindaweb-agent/" /tmp/qweb-all.files > /tmp/qweb-main.files
%files -f /tmp/qweb-main.files
%files -n qindaweb-agent -f /tmp/qweb-agent.files
