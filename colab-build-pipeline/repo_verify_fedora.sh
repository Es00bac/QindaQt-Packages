#!/bin/bash
set -euo pipefail
OUT=/content/out/fedora-45-x86_64
QREPO="$OUT/qindaqt-repo"
FREPO="$OUT/full-repo"

echo "=== [FEDORA] Step 1: Build qindaqt-repo DNF repository ==="
rm -rf "$QREPO" "$FREPO"
mkdir -p "$QREPO/packages" "$FREPO/packages/qindaqt" "$FREPO/packages/deps"
cp -a "$OUT/packages/"*.rpm "$QREPO/packages/"
cp -a "$OUT/packages/"*.rpm "$FREPO/packages/qindaqt/"

chroot /chroots/fedora-45 bash -euo pipefail -c '
createrepo_c /build/out/fedora-45-x86_64/qindaqt-repo
'

safe_unmount() {
  local d="$1"
  [ -n "$d" ] && [ -d "$d" ] || return 0
  for sub in "$d/build" "$d/dev" "$d/sys" "$d/proc" "$d"; do
    if mountpoint -q "$sub" 2>/dev/null; then
      umount "$sub" 2>/dev/null || umount -lf "$sub" 2>/dev/null || true
    fi
  done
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

echo "=== [FEDORA] Step 2: Download FULL transitive dependency closure in clean Fedora 45 minbase ==="
VROOT=/chroots/verify-fedora-deps
safe_unmount "$VROOT"
rm -rf "$VROOT" && mkdir -p "$VROOT"
tar --zstd -xf /content/fedora-45-minbase.tar.zst -C "$VROOT"
cp /etc/resolv.conf "$VROOT/etc/resolv.conf"
for mp in proc sys dev build; do mkdir -p "$VROOT/$mp"; done
mount --rbind /proc "$VROOT/proc"
mount --rbind /sys  "$VROOT/sys"
mount --rbind /dev  "$VROOT/dev"
mount --bind /content "$VROOT/build"

cat > "$VROOT/etc/yum.repos.d/qindaqt-local.repo" <<'EOF'
[qindaqt-local]
name=QindaQt Local Repository
baseurl=file:///build/out/fedora-45-x86_64/qindaqt-repo
enabled=1
gpgcheck=0
priority=1
EOF

chroot "$VROOT" bash -euo pipefail -c '
export LC_ALL=C
# Enable RPM Fusion Free so mpv-libs / ffmpeg runtime deps resolve
dnf -y --no-gpgchecks install "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-45.noarch.rpm" || true
mkdir -p /tmp/fed-cache
dnf -y --no-gpgchecks --setopt=cachedir=/tmp/fed-cache --setopt=system_cachedir=/tmp/fed-cache --setopt=keepcache=True --setopt=install_weak_deps=False install --downloadonly --allowerasing qindaqt-full
find /tmp/fed-cache /var/cache/libdnf5 -name "*.rpm" 2>/dev/null -exec cp -a {} /build/out/fedora-45-x86_64/full-repo/packages/deps/ \;
'

# Remove duplicates in deps/ already in qindaqt/
for f in "$FREPO/packages/qindaqt/"*.rpm; do
  bn=$(basename "$f")
  rm -f "$FREPO/packages/deps/$bn"
done
# Also remove any unpatched stock qt6-qtwayland from deps/
find "$FREPO/packages/deps" -type f -name "qt6-qtwayland*.rpm" ! -name "*qinda*" -delete

safe_unmount "$VROOT" && rm -rf "$VROOT"

echo "=== [FEDORA] Step 3: Index full-repo DNF repository ==="
chroot /chroots/fedora-45 bash -euo pipefail -c '
createrepo_c /build/out/fedora-45-x86_64/full-repo
'

echo "=== [FEDORA] Step 4: Write install.sh and SHA256SUMS ==="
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
EOF
chmod +x "$OUT/install.sh"

(cd "$OUT/packages" && sha256sum *.rpm > "$OUT/SHA256SUMS")

echo "=== [FEDORA] Step 5: CLEAN-CHROOT OFFLINE VERIFICATION ==="
VTEST=/chroots/verify-fedora-clean
safe_unmount "$VTEST"
rm -rf "$VTEST" && mkdir -p "$VTEST"
tar --zstd -xf /content/fedora-45-minbase.tar.zst -C "$VTEST"
# Intentionally REMOVE all online repos to prove 100% offline install!
rm -f "$VTEST/etc/yum.repos.d/"* "$VTEST/etc/dnf/repos.d/"* "$VTEST/usr/share/dnf5/repos.d/"* 2>/dev/null || true
for mp in proc sys dev build; do mkdir -p "$VTEST/$mp"; done
mount --rbind /proc "$VTEST/proc"
mount --rbind /sys  "$VTEST/sys"
mount --rbind /dev  "$VTEST/dev"
mount --bind /content "$VTEST/build"

chroot "$VTEST" bash -euo pipefail -c '
export LC_ALL=C
/build/out/fedora-45-x86_64/install.sh --offline

REPORT=/build/out/fedora-45-x86_64/verification-report.txt
{
  echo "=== FEDORA 45 (x86_64) CLEAN-CHROOT OFFLINE INSTALL VERIFICATION ==="
  date -u
  echo ""
  echo "--- Installed QindaQt packages ---"
  rpm -qa | grep -E "^(qinda|qq|gabbee|dotool|python3-adblock|noise-suppression-for-voice|qt6-qtwayland)" | sort
  echo ""
  echo "--- Shared-library ldd verification ---"
  MISSING=0
  for bin in /usr/bin/qinda* /usr/bin/qq* /usr/bin/qtk-* /usr/libexec/qinda* /usr/libexec/qinda*/* /usr/libexec/xdg-desktop-portal-qindaqt \
             /usr/lib64/security/pam_qindaqt_keyring.so \
             /usr/lib64/libqindatk*.so \
             /usr/lib64/qt6/qml/QindaQt/Tokens/libqindaqt_tokens_qml.so \
             /usr/lib64/qt6/qml/QindaQt/AppShell/libqindaqt_app_shell.so; do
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

safe_unmount "$VTEST" && rm -rf "$VTEST"

echo "=== [FEDORA] REPO & VERIFICATION COMPLETE ==="
du -sh "$OUT" "$QREPO" "$FREPO" "$OUT/packages"
