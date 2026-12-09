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
      echo "  --online          Install QindaQt from ./qindaqt-repo and dependencies from Ubuntu 26.10 mirrors"
      echo "  --enable-services Enable sddm, NetworkManager, qindaqt-printing.target and configure SDDM PAM"
      exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

[ "$(id -u)" -eq 0 ] || { echo "Run as root (sudo $0)" >&2; exit 1; }
DIR="$(cd "$(dirname "$0")" && pwd)"

if [ "$MODE" = "offline" ]; then
  REPO="$DIR/full-repo"
  [ -f "$REPO/Packages.gz" ] || { echo "full-repo missing; rerun with --online" >&2; exit 1; }
  TMP_LIST=$(mktemp)
  TMP_PREF=$(mktemp)
  trap 'rm -f "$TMP_LIST" "$TMP_PREF"' EXIT
  echo "deb [trusted=yes] file:$REPO ./" > "$TMP_LIST"
  cat > "$TMP_PREF" <<PREF
Package: *
Pin: origin ""
Pin-Priority: 1001
PREF
  DEBIAN_FRONTEND=noninteractive apt-get \
    -o Dir::Etc::sourcelist="$TMP_LIST" \
    -o Dir::Etc::sourceparts="-" \
    -o Dir::Etc::preferences="$TMP_PREF" \
    -o APT::Sandbox::User=root \
    -o Acquire::Languages=none \
    update
  DEBIAN_FRONTEND=noninteractive apt-get \
    -o Dir::Etc::sourcelist="$TMP_LIST" \
    -o Dir::Etc::sourceparts="-" \
    -o Dir::Etc::preferences="$TMP_PREF" \
    -o APT::Sandbox::User=root \
    -o APT::Get::AllowUnauthenticated=true \
    -o Dpkg::Options::="--force-overwrite" \
    --no-install-recommends -y install qindaqt-full
else
  REPO="$DIR/qindaqt-repo"
  cat > /etc/apt/sources.list.d/qindaqt-local.list <<LIST
deb [trusted=yes] file:$REPO ./
LIST
  cat > /etc/apt/preferences.d/99-qindaqt-priority <<PREF
Package: *
Pin: origin ""
Pin-Priority: 1001
PREF
  DEBIAN_FRONTEND=noninteractive apt-get update
  DEBIAN_FRONTEND=noninteractive apt-get -o Dpkg::Options::="--force-overwrite" --no-install-recommends -y install qindaqt-full
fi

/usr/bin/qindaqt-configure-sddm-pam || true
ldconfig

if [ "$ENABLE_SERVICES" -eq 1 ]; then
  systemctl enable sddm.service NetworkManager.service qindaqt-printing.target || true
fi

echo "QindaQt full suite installation complete! Choose 'QindaQt (Wayland)' in SDDM."
