Name:           qindaqt-full
Version:        2026.12.08
Release:        1%{?dist}
Summary:        Full QindaQt desktop suite metapackage for Fedora 45
License:        GPL-3.0-or-later
BuildArch:      noarch
Requires:       qt6-qtwayland qindaqt-kwin qindatk qindatk-raster qindaqt-desktop
Requires:       qindaqt-system-monitor qindaqt-removable-media qindalink
Requires:       qindaoffice qindaweb qindaweb-agent qindafox-bin qindafirewall qqterm qqmpv qindaarchive
Requires:       gabbee dotool qinda-icons qinda-seven qinda-breeze-painted qinda-breeze-handdrawn
Requires:       qindaqt-lock-pam qindaqt-xdg-menu qindaqt-printing qindaqt-sddm-pam qindaqt-fonts-barlow
Requires:       sddm NetworkManager pipewire pipewire-pulseaudio pipewire-alsa wireplumber power-profiles-daemon
Requires:       xdg-desktop-portal xdg-desktop-portal-kde xdg-desktop-portal-gtk
Requires:       google-noto-sans-fonts dejavu-sans-fonts jetbrains-mono-fonts wqy-microhei-fonts
%description
Full QindaQt desktop suite: Desktop, KWin fork, QindaTK, QindaOffice, QindaWeb,
QindaFirewall, QQ_Term, QindaMPV, QindaArchive, QindaLink, Gabbee, themes and services.
%package -n qindaqt-sddm-pam
Summary:        SDDM PAM integration helper for pam_qindaqt_keyring
Requires:       sddm qindaqt-desktop
%description -n qindaqt-sddm-pam
Helper command qindaqt-configure-sddm-pam to wire pam_qindaqt_keyring.so into SDDM PAM.
%install
mkdir -p %{buildroot}/usr/bin
cat > %{buildroot}/usr/bin/qindaqt-configure-sddm-pam <<SCRIPT
#!/bin/sh
set -eu
for f in /etc/pam.d/sddm /etc/pam.d/sddm-autologin; do
  [ -f "\$f" ] || continue
  if ! grep -q "pam_qindaqt_keyring.so" "\$f"; then
    cp -n "\$f" "\${f}.qindaqt-bak"
    printf "\n# Added by qindaqt-configure-sddm-pam\n-auth       optional    pam_qindaqt_keyring.so\n-session    optional    pam_qindaqt_keyring.so\n" >> "\$f"
    echo "Updated \$f for QindaQt keyring auto-unlock."
  fi
done
SCRIPT
chmod 0755 %{buildroot}/usr/bin/qindaqt-configure-sddm-pam
%files
%files -n qindaqt-sddm-pam
/usr/bin/qindaqt-configure-sddm-pam
