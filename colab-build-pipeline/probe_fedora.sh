#!/bin/bash
set -u
ROOT=/chroots/fedora-45
chroot "$ROOT" bash -c '
export LC_ALL=C
echo "=== FEDORA 45 REPO PROBE ==="
for p in python3-adblock dotool mozilla-fira-sans-fonts google-barlow-fonts jetbrains-mono-fonts hack-fonts google-exo-2-fonts google-noto-sans-fonts google-noto-emoji-color-fonts dejavu-sans-fonts wqy-microhei-fonts ladspa-swh-plugins noise-suppression-for-voice python3-faster-whisper libreoffice sddm kio-fuse nftables ufw golang scdoc qt6-qtwayland-private-devel python3-pyqt6 python3-dotenv python3-requests python3-websockets python3-secretstorage python3-jeepney python3-dbus python3-gobject wl-clipboard ibus xorg-x11-server-Xwayland xdg-desktop-portal xdg-desktop-portal-kde xdg-desktop-portal-gtk power-profiles-daemon upower bluez cups cups-browsed cups-filters gutenprint-cups ipp-usb splix system-config-printer udisks2 dosfstools exfatprogs e2fsprogs 7zip bubblewrap android-tools mpv-devel ffmpeg-free-devel ffmpeg-devel; do
  ver=$(dnf -q info "$p" 2>/dev/null | awk "/^Version/ {print \$3; exit}")
  printf "  %-34s %s\n" "$p" "${ver:-MISSING}"
done
echo "=== FEDORA VERSIONS ==="
cmake --version | head -n 1
pkg-config --modversion Qt6Core poppler-qt6 vterm sqlite3 libnm libpipewire-0.3 wireplumber-0.5 sdl3 wayland-protocols plasma-wayland-protocols
rpm -q qt6-qtbase-devel qt6-qtwayland-devel kwayland-devel layer-shell-qt-devel qtermwidget-devel
'
