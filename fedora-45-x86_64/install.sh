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
      echo "  --online          Install QindaQt from ./qindaqt-repo and dependencies from Fedora 45 + RPM Fusion mirrors"
      echo "  --enable-services Enable sddm, NetworkManager, qindaqt-printing.target and configure SDDM PAM"
      exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

[ "$(id -u)" -eq 0 ] || { echo "Run as root (sudo $0)" >&2; exit 1; }
DIR="$(cd "$(dirname "$0")" && pwd)"

if [ "$MODE" = "offline" ]; then
  REPO="$DIR/full-repo"
  [ -d "$REPO/repodata" ] || { echo "full-repo missing; rerun with --online" >&2; exit 1; }
  # Pre-install systemd-udev so dotool's %post udevadm call succeeds even on minimal/container roots
  dnf -y --disablerepo='*' \
    --repofrompath="qindaqt-full,file://$REPO" \
    --enablerepo=qindaqt-full \
    --no-gpgchecks --setopt=install_weak_deps=False \
    install --allowerasing systemd-udev || true
  dnf -y --disablerepo='*' \
    --repofrompath="qindaqt-full,file://$REPO" \
    --enablerepo=qindaqt-full \
    --no-gpgchecks --setopt=install_weak_deps=False \
    install --allowerasing qindaqt-full
else
  REPO="$DIR/qindaqt-repo"
  cat > /etc/yum.repos.d/qindaqt-local.repo <<REPOF
[qindaqt-local]
name=QindaQt Local Repository
baseurl=file://$REPO
enabled=1
gpgcheck=0
priority=1
REPOF
  dnf -y --no-gpgchecks install --allowerasing systemd-udev || true
  dnf -y --no-gpgchecks install --allowerasing qindaqt-full
fi

/usr/bin/qindaqt-configure-sddm-pam || true
ldconfig

if [ "$ENABLE_SERVICES" -eq 1 ]; then
  systemctl enable sddm.service NetworkManager.service qindaqt-printing.target || true
fi

echo "QindaQt full suite installation complete! Choose 'QindaQt (Wayland)' in SDDM."
