#!/bin/bash
set -euo pipefail
OUT=/content/out/arch-x86_64
QREPO="$OUT/qindaqt-repo"
FREPO="$OUT/full-repo"

echo "=== [ARCH] Step 1: Build qindaqt-repo pacman repository ==="
# Ensure qindaqt-desktop declares provides=(org.freedesktop.secrets) so qtkeychain-qt6 does not pull conflicting gnome-keyring
chroot /chroots/arch/root.x86_64 bash -euo pipefail -c '
PKG=$(ls /build/out/arch-x86_64/packages/qindaqt-desktop-*.pkg.tar.zst | head -n1)
if ! pacman -Qip "$PKG" | grep -q "org.freedesktop.secrets"; then
  echo ">>> Repackaging qindaqt-desktop with provides=(org.freedesktop.secrets)"
  sed -i "/^license=/a provides=(org.freedesktop.secrets)" /tmp/archbuild/qindaqt-desktop/PKGBUILD
  cp -vf /tmp/archbuild/qindaqt-desktop/PKGBUILD /build/out/arch-x86_64/recipes/qindaqt-desktop/
  chown -R builder:builder /tmp/archbuild/qindaqt-desktop
  rm -f /tmp/archbuild/qindaqt-desktop/*.pkg.tar.zst
  su - builder -c "cd /tmp/archbuild/qindaqt-desktop && LC_ALL=C PKGEXT=.pkg.tar.zst makepkg -R --noconfirm --nodeps"
  cp -vf /tmp/archbuild/qindaqt-desktop/qindaqt-desktop-*.pkg.tar.zst /build/out/arch-x86_64/packages/
fi
'
rm -rf "$QREPO" "$FREPO"
mkdir -p "$QREPO" "$FREPO"
cp -a "$OUT/packages/"*.pkg.tar.zst "$QREPO/"
cp -a "$OUT/packages/"*.pkg.tar.zst "$FREPO/"

chroot /chroots/arch/root.x86_64 bash -euo pipefail -c '
export LC_ALL=C
cd /build/out/arch-x86_64/qindaqt-repo
repo-add qindaqt.db.tar.zst *.pkg.tar.zst
'

safe_unmount() {
  local d="$1"
  [ -n "$d" ] && [ -d "$d" ] || return 0
  # Unmount /build FIRST (non-lazy, then lazy fallback) and verify it is NOT mounted before touching anything
  for sub in "$d/build" "$d/dev" "$d/sys" "$d/proc" "$d"; do
    if mountpoint -q "$sub" 2>/dev/null; then
      umount "$sub" 2>/dev/null || umount -lf "$sub" 2>/dev/null || true
    fi
  done
  # Unmount any remaining submounts under $d in reverse order
  awk -v pfx="$d" '$2 == pfx || index($2, pfx "/") == 1 {print $2}' /proc/mounts | sort -r | while read -r mp; do
    umount "$mp" 2>/dev/null || umount -lf "$mp" 2>/dev/null || true
  done
  if awk -v pfx="$d" '$2 == pfx || index($2, pfx "/") == 1 {found=1} END{exit !found}' /proc/mounts; then
    echo "ERROR: mounts still active under $d — refusing rm -rf to protect /content!" >&2
    return 1
  fi
}

cleanup_all_verify() {
  safe_unmount "${VROOT:-}" || true
  safe_unmount "${VTEST:-}" || true
}
trap cleanup_all_verify EXIT

echo "=== [ARCH] Step 2: Download FULL transitive dependency closure in clean Arch bootstrap ==="
VBASE=/chroots/verify-arch-deps
VROOT="$VBASE/root.x86_64"
safe_unmount "$VROOT"
safe_unmount "$VBASE"
rm -rf "$VBASE" && mkdir -p "$VBASE"
tar --zstd -xf /content/archlinux-bootstrap-x86_64.tar.zst -C "$VBASE"
cp /etc/resolv.conf "$VROOT/etc/resolv.conf"
cat > "$VROOT/etc/pacman.d/mirrorlist" <<'EOF'
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
Server = https://mirror.rackspace.com/archlinux/$repo/os/$arch
EOF
sed -i 's/^CheckSpace/#CheckSpace/' "$VROOT/etc/pacman.conf"
grep -q '^DisableSandbox' "$VROOT/etc/pacman.conf" || sed -i '/^\[options\]/a DisableSandbox' "$VROOT/etc/pacman.conf"
# Insert [qindaqt] ABOVE [core] so our patched qt6-wayland wins!
sed -i '/^\[core\]/i [qindaqt]\nSigLevel = Optional TrustAll\nServer = file:///build/out/arch-x86_64/qindaqt-repo\n' "$VROOT/etc/pacman.conf"

mount --bind "$VROOT" "$VROOT"
for mp in proc sys dev build; do mkdir -p "$VROOT/$mp"; done
mount --rbind /proc "$VROOT/proc"
mount --rbind /sys  "$VROOT/sys"
mount --rbind /dev  "$VROOT/dev"
mount --bind /content "$VROOT/build"

# Reuse already-initialized pacman gnupg keys to save time
cp -a /chroots/arch/root.x86_64/etc/pacman.d/gnupg "$VROOT/etc/pacman.d/gnupg"

chroot "$VROOT" bash -euo pipefail -c '
export LC_ALL=C
pacman -Syuw --noconfirm --ask 4 pipewire-jack pipewire-audio noto-fonts qindaqt-full
cp -a /var/cache/pacman/pkg/*.pkg.tar.zst /build/out/arch-x86_64/full-repo/ 2>/dev/null || true
cp -a /var/cache/pacman/pkg/*.pkg.tar.xz /build/out/arch-x86_64/full-repo/ 2>/dev/null || true
'

# Ensure our custom packages overwrite any stock package of same pkgname in full-repo (e.g. qt6-wayland!) and drop jack2 (pipewire-jack provides jack)
find "$FREPO" -maxdepth 1 -type f -name "qt6-wayland-*.pkg.tar.*" ! -name "*qinda*" -delete
rm -f "$FREPO"/jack2-*.pkg.tar.*
cp -af "$OUT/packages/"*.pkg.tar.zst "$FREPO/"

safe_unmount "$VROOT" && safe_unmount "$VBASE" && rm -rf "$VBASE"

echo "=== [ARCH] Step 3: Build full-repo pacman database ==="
chroot /chroots/arch/root.x86_64 bash -euo pipefail -c '
export LC_ALL=C
cd /build/out/arch-x86_64/full-repo
shopt -s nullglob
repo-add qindaqt-full.db.tar.zst *.pkg.tar.zst *.pkg.tar.xz
'

echo "=== [ARCH] Step 4: Write install.sh and SHA256SUMS ==="
cat > "$OUT/install.sh" <<'EOF'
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
EOF
chmod +x "$OUT/install.sh"

(cd "$OUT/packages" && sha256sum *.pkg.tar.zst > "$OUT/SHA256SUMS")

echo "=== [ARCH] Step 5: CLEAN-CHROOT OFFLINE VERIFICATION ==="
VTEST_BASE=/chroots/verify-arch-clean
VTEST="$VTEST_BASE/root.x86_64"
safe_unmount "$VTEST"
safe_unmount "$VTEST_BASE"
rm -rf "$VTEST_BASE" && mkdir -p "$VTEST_BASE"
tar --zstd -xf /content/archlinux-bootstrap-x86_64.tar.zst -C "$VTEST_BASE"
# Intentionally REMOVE online mirrors to prove 100% offline install!
: > "$VTEST/etc/pacman.d/mirrorlist"
cp -a /chroots/arch/root.x86_64/etc/pacman.d/gnupg "$VTEST/etc/pacman.d/gnupg"

mount --bind "$VTEST" "$VTEST"
for mp in proc sys dev build; do mkdir -p "$VTEST/$mp"; done
mount --rbind /proc "$VTEST/proc"
mount --rbind /sys  "$VTEST/sys"
mount --rbind /dev  "$VTEST/dev"
mount --bind /content "$VTEST/build"

chroot "$VTEST" bash -euo pipefail -c '
export LC_ALL=C
/build/out/arch-x86_64/install.sh --offline

REPORT=/build/out/arch-x86_64/verification-report.txt
{
  echo "=== ARCH LINUX (x86_64) CLEAN-CHROOT OFFLINE INSTALL VERIFICATION ==="
  date -u
  echo ""
  echo "--- pacman -Dk dependency audit ---"
  pacman -Dk && echo "pacman -Dk: CLEAN"
  echo ""
  echo "--- Installed QindaQt packages ---"
  pacman -Q | grep -E "^(qinda|qq|gabbee|dotool|python-adblock|noise-suppression-for-voice|qt6-wayland)" | sort
  echo ""
  echo "--- Shared-library ldd verification ---"
  MISSING=0
  for bin in /usr/bin/qinda* /usr/bin/qq* /usr/bin/qtk-* /usr/lib/qinda* /usr/lib/xdg-desktop-portal-qindaqt /usr/libexec/qinda* /usr/libexec/qinda*/* /usr/libexec/xdg-desktop-portal-qindaqt \
             /usr/lib/security/pam_qindaqt_keyring.so \
             /usr/lib/libqindatk*.so \
             /usr/lib/qt6/qml/QindaQt/Tokens/libqindaqt_tokens_qml.so \
             /usr/lib/qt6/qml/QindaQt/AppShell/libqindaqt_app_shell.so; do
    [ -f "$bin" ] || continue
    [ "$(od -An -tx1 -N4 "$bin" | tr -d " \n")" = "7f454c46" ] || continue
    bad=$(ldd "$bin" 2>&1 | grep "not found" || true)
    if [ -n "$bad" ]; then
      echo "FAIL $bin: $bad"
      MISSING=1
    else
      echo "OK   $bin"
    fi
  done
  echo "Total missing libs flag: $MISSING"
  echo ""
  echo "--- Key runtime files ---"
  for f in \
    /usr/share/wayland-sessions/qindaqt.desktop \
    /etc/pam.d/qindaqt-lock \
    /etc/xdg/menus/applications.menu \
    /etc/ld.so.conf.d/qindaqt.conf \
    /opt/qindafox/firefox \
    /usr/share/qindaweb/bridge/Bridge.sys.mjs \
    /usr/share/dbus-1/services/org.qindaqt.Voice1.service \
    /usr/lib/systemd/system/qindaqt-printing.target
  do
    ls -ld "$f"
  done
  echo ""
  echo "--- Headless smoke checks ---"
  python3 -c "import adblock; print(\"python3 adblock OK:\", adblock.__file__)"
  python3 -c "import gabbee; print(\"python3 gabbee OK:\", gabbee.__file__)"
  QT_QPA_PLATFORM=offscreen timeout 5 /usr/bin/qindaqt-kwin --version 2>&1 || true
  QT_QPA_PLATFORM=offscreen timeout 5 /usr/bin/qindaweb --version 2>&1 || true
  QT_QPA_PLATFORM=offscreen timeout 5 /usr/bin/qqterm --version 2>&1 || true
  QT_QPA_PLATFORM=offscreen timeout 5 /usr/bin/qindaarchive --backends 2>&1 || true
  test "$MISSING" -eq 0
} | tee "$REPORT"
'

safe_unmount "$VTEST" && safe_unmount "$VTEST_BASE" && rm -rf "$VTEST_BASE"

echo "=== [ARCH] REPO & VERIFICATION COMPLETE ==="
du -sh "$OUT" "$QREPO" "$FREPO" "$OUT/packages"
