#!/usr/bin/env bash
set -euo pipefail
MODE="offline"
ENABLE_SERVICES=0
for arg in "$@"; do
  case "$arg" in
    --offline) MODE="offline" ;;
    --online)  MODE="online" ;;
    --enable-services) ENABLE_SERVICES=1 ;;
    -h|--help)
      echo "Usage: sudo $0 [--offline|--online] [--enable-services]"
      echo "  --offline         Install QindaQt + all dependencies from ./full-repo (default, zero network required)"
      echo "  --online          Install QindaQt from ./qindaqt-repo and dependencies from Arch mirrors"
      echo "  --enable-services Enable sddm, NetworkManager, qindaqt-printing.target and configure SDDM PAM"
      exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

[ "$(id -u)" -eq 0 ] || { echo "Run as root (sudo $0)" >&2; exit 1; }
DIR="$(cd "$(dirname "$0")" && pwd)"

if [ "$MODE" = "offline" ]; then
  REPO="$DIR/full-repo"
  [ -f "$REPO/qindaqt-full.db.tar.zst" ] || { echo "full-repo missing; rerun with --online" >&2; exit 1; }
  TMP_CONF=$(mktemp)
  trap 'rm -f "$TMP_CONF"' EXIT
  cat > "$TMP_CONF" <<CONF
[options]
HoldPkg = pacman glibc
Architecture = auto
SigLevel = Optional TrustAll
LocalFileSigLevel = Optional TrustAll
DisableSandbox

[qindaqt-full]
SigLevel = Optional TrustAll
Server = file://$REPO
CONF
  pacman --config "$TMP_CONF" -Syyu --noconfirm --ask 4 --needed pipewire-jack pipewire-audio noto-fonts qindaqt-full
else
  REPO="$DIR/qindaqt-repo"
  if ! grep -q '^\[qindaqt\]' /etc/pacman.conf; then
    sed -i "/^\[core\]/i [qindaqt]\nSigLevel = Optional TrustAll\nServer = file://$REPO\n" /etc/pacman.conf
  fi
  pacman -Syu --noconfirm --ask 4 --needed pipewire-jack pipewire-audio noto-fonts qindaqt-full
fi

/usr/bin/qindaqt-configure-sddm-pam || true
ldconfig

if [ "$ENABLE_SERVICES" -eq 1 ]; then
  systemctl enable sddm.service NetworkManager.service qindaqt-printing.target || true
fi

echo "QindaQt full suite installation complete! Choose 'QindaQt (Wayland)' in SDDM."
