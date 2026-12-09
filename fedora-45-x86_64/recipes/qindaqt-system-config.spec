Name:           qindaqt-system-config
Version:        1.0.0
Release:        1%{?dist}
Summary:        System policy and configuration packages for QindaQt
License:        GPL-3.0-or-later
BuildArch:      noarch
%description
System policy and configuration packages for QindaQt.
%package -n qindaqt-lock-pam
Summary:        PAM authentication policy for the native QindaQt session locker
Requires:       pam
%description -n qindaqt-lock-pam
PAM policy for QindaQt native lock screen (Fedora).
%package -n qindaqt-xdg-menu
Summary:        XDG application menu required by QindaQt KWin service authorization
%description -n qindaqt-xdg-menu
XDG applications.menu for QindaQt.
%package -n qindaqt-printing
Summary:        QindaQt desktop printing defaults, discovery and printer setup
Requires:       cups cups-browsed cups-filters gutenprint-cups ipp-usb splix avahi system-config-printer systemd
%description -n qindaqt-printing
QindaQt desktop printing target and presets.
%install
install -dm755 %{buildroot}/etc/pam.d
cat > %{buildroot}/etc/pam.d/qindaqt-lock <<PAM
#%PAM-1.0
auth        substack    system-auth
-auth       optional    pam_qindaqt_keyring.so

account     substack    system-auth

password    required    pam_deny.so
session     required    pam_permit.so
-session    optional    pam_qindaqt_keyring.so
PAM
install -Dm644 /build/overlay-assets/applications.menu %{buildroot}/etc/xdg/menus/applications.menu
install -Dm644 /build/overlay-assets/qindaqt-printing.target %{buildroot}/usr/lib/systemd/system/qindaqt-printing.target
install -Dm644 /build/overlay-assets/50-qindaqt-printing.preset %{buildroot}/usr/lib/systemd/system-preset/50-qindaqt-printing.preset
%files -n qindaqt-lock-pam
%config(noreplace) /etc/pam.d/qindaqt-lock
%files -n qindaqt-xdg-menu
%config(noreplace) /etc/xdg/menus/applications.menu
%files -n qindaqt-printing
/usr/lib/systemd/system/qindaqt-printing.target
/usr/lib/systemd/system-preset/50-qindaqt-printing.preset
