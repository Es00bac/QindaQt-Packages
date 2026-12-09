#!/bin/bash
set -u
ROOT=/chroots/arch/root.x86_64
chroot "$ROOT" bash -c '
export LC_ALL=C
echo "=== ARCH REPO PROBE ==="
for p in python-adblock dotool ttf-fira-sans ttf-hack ttf-jetbrains-mono otf-barlow ttf-barlow noto-fonts noto-fonts-emoji ttf-dejavu wqy-microhei swh-plugins noise-suppression-for-voice python-faster-whisper libreoffice-fresh sddm kio-fuse nftables ufw go scdoc qt6-wayland python-pyqt6 python-dotenv python-requests python-websockets python-secretstorage python-jeepney python-dbus python-gobject wl-clipboard ibus xorg-xwayland xdg-desktop-portal xdg-desktop-portal-kde xdg-desktop-portal-gtk power-profiles-daemon upower bluez cups cups-browsed cups-filters gutenprint ipp-usb splix system-config-printer udisks2 dosfstools exfatprogs e2fsprogs p7zip libarchive bubblewrap android-tools; do
  ver=$(pacman -Si "$p" 2>/dev/null | awk "/^Version/ {print \$3; exit}")
  printf "  %-34s %s\n" "$p" "${ver:-MISSING}"
done
echo "=== ARCH VERSIONS ==="
cmake --version | head -n 1
pkg-config --modversion Qt6Core poppler-qt6 vterm sqlite3 libnm libpipewire-0.3 wireplumber-0.5 sdl3 wayland-protocols plasma-wayland-protocols
pacman -Q qt6-base qt6-wayland kwayland layer-shell-qt qtermwidget
'
