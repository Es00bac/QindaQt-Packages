#!/usr/bin/env bash
# Configure Gentoo Portage for the QindaQt overlay, binary host, and qindafox-bin distfile.
set -euo pipefail
MODE="mirror"
RUN_EMERGE=0
for arg in "$@"; do
  case "$arg" in
    --mirror) MODE="mirror" ;;
    --offline|--local) MODE="local" ;;
    --emerge) RUN_EMERGE=1 ;;
    -h|--help)
      echo "Usage: sudo $0 [--mirror|--local] [--emerge]"
      echo "  --mirror  Configure Portage to use https://sloom.studio/qindaqt/mirror/gentoo/ (default)"
      echo "  --local   Use local unpacked overlay, binpkgs/, and distfiles/ from this directory"
      echo "  --emerge  Also run the QindaTK bootstrap + emerge @profile (requires Gentoo systemd amd64)"
      exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

[ "$(id -u)" -eq 0 ] || { echo "Run as root (sudo $0)" >&2; exit 1; }
DIR="$(cd "$(dirname "$0")" && pwd)"

mkdir -p /etc/portage/repos.conf /etc/portage/binrepos.conf /etc/portage/package.license /var/cache/distfiles

if [ "$MODE" = "local" ]; then
  if [ -f "$DIR/qindaqt-overlay-2026.12.08.tar.zst" ]; then
    mkdir -p /var/db/repos
    rm -rf /var/db/repos/qindaqt
    tar -C /var/db/repos -I "zstd -d" -xf "$DIR/qindaqt-overlay-2026.12.08.tar.zst"
  fi
  cat > /etc/portage/repos.conf/qindaqt.conf <<REPO
[qindaqt]
location = /var/db/repos/qindaqt
priority = 100
auto-sync = no
REPO
  cat > /etc/portage/binrepos.conf/qindaqt.conf <<BIN
[qindaqt]
priority = 50
sync-uri = file://$DIR/binpkgs
verify-signature = false
BIN
  if [ -f "$DIR/distfiles/qindafox-bin-155.0.1-amd64.tar.xz" ]; then
    cp -n "$DIR/distfiles/qindafox-bin-155.0.1-amd64.tar.xz" /var/cache/distfiles/
  fi
else
  cat > /etc/portage/repos.conf/qindaqt.conf <<'REPO'
[qindaqt]
location = /var/db/repos/qindaqt
sync-type = git
sync-uri = https://sloom.studio/qindaqt/mirror/gentoo/qindaqt.git
auto-sync = yes
priority = 100
REPO
  cp -f "$DIR/qindaqt-binhost.conf" /etc/portage/binrepos.conf/qindaqt.conf
  emaint sync -r qindaqt
  if [ ! -f /var/cache/distfiles/qindafox-bin-155.0.1-amd64.tar.xz ]; then
    curl -fSL https://sloom.studio/qindaqt/mirror/gentoo/distfiles/qindafox-bin-155.0.1-amd64.tar.xz \
      -o /var/cache/distfiles/qindafox-bin-155.0.1-amd64.tar.xz
  fi
fi

if [ -d /etc/portage/gnupg ] && [ -f "$DIR/qindaqt-binhost.asc" ]; then
  gpg --homedir /etc/portage/gnupg --import "$DIR/qindaqt-binhost.asc" || true
fi

if [ "$RUN_EMERGE" -eq 1 ]; then
  eselect profile set qindaqt:qindaqt/systemd
  cat > /etc/portage/package.license/qindaqt <<'LIC'
x11-themes/qinda-seven all-rights-reserved
app-office/obsidian Obsidian-EULA
LIC
  mkdir -p /etc/portage/package.use
  echo 'dev-libs/qindatk -qindaqt' > /etc/portage/package.use/qindaqt-bootstrap
  emerge --verbose --getbinpkg @profile www-client/qindafox-bin www-client/qindaweb
  rm -f /etc/portage/package.use/qindaqt-bootstrap
  emerge --oneshot --verbose dev-libs/qindatk
  echo "QindaQt Gentoo install complete! Enable sddm.service and NetworkManager.service."
else
  echo "QindaQt Gentoo overlay, binhost, and qindafox-bin distfile configured."
  echo "Next: review INSTALL.md and run 'eselect profile set qindaqt:qindaqt/systemd' + emerge (or rerun with --emerge)."
fi
