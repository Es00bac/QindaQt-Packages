#!/bin/bash
set -euo pipefail
OUT=/content/out/ubuntu-26.10-amd64
QREPO="$OUT/qindaqt-repo"
FREPO="$OUT/full-repo"

echo "=== [UBUNTU] Step 1: Build qindaqt-repo APT repository ==="
rm -rf "$QREPO" "$FREPO"
mkdir -p "$QREPO/pool" "$FREPO/pool/qindaqt" "$FREPO/pool/deps"
cp -a "$OUT/packages/"*.deb "$QREPO/pool/"
cp -a "$OUT/packages/"*.deb "$FREPO/pool/qindaqt/"

chroot /chroots/ubuntu-26.10 bash -euo pipefail -c '
cd /build/out/ubuntu-26.10-amd64/qindaqt-repo
dpkg-scanpackages --multiversion pool /dev/null > Packages
gzip -9c Packages > Packages.gz
apt-ftparchive -o APT::FTPArchive::Release::Origin="QindaQt" \
  -o APT::FTPArchive::Release::Label="QindaQt Ubuntu 26.10" \
  -o APT::FTPArchive::Release::Suite="stonking" \
  -o APT::FTPArchive::Release::Codename="stonking" \
  -o APT::FTPArchive::Release::Architectures="amd64" \
  release . > Release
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

echo "=== [UBUNTU] Step 2: Download FULL transitive dependency closure in clean Ubuntu 26.10 minbase ==="
VROOT=/chroots/verify-ubuntu-deps
safe_unmount "$VROOT"
rm -rf "$VROOT" && mkdir -p "$VROOT"
tar --zstd -xf /content/ubuntu-26.10-minbase.tar.zst -C "$VROOT"
cp /etc/resolv.conf "$VROOT/etc/resolv.conf"
sed -i 's/^Components:.*/Components: main restricted universe multiverse/' "$VROOT/etc/apt/sources.list.d/ubuntu.sources" || true
for mp in proc sys dev build; do mkdir -p "$VROOT/$mp"; done
mount --rbind /proc "$VROOT/proc"
mount --rbind /sys  "$VROOT/sys"
mount --rbind /dev  "$VROOT/dev"
mount --bind /content "$VROOT/build"

cat > "$VROOT/usr/sbin/policy-rc.d" <<'EOF'
#!/bin/sh
exit 101
EOF
chmod +x "$VROOT/usr/sbin/policy-rc.d"

cat > "$VROOT/etc/apt/sources.list.d/qindaqt-local.list" <<'EOF'
deb [trusted=yes] file:/build/out/ubuntu-26.10-amd64/qindaqt-repo ./
EOF
cat > "$VROOT/etc/apt/preferences.d/99-qindaqt-priority" <<'EOF'
Package: *
Pin: origin ""
Pin-Priority: 1001
EOF

chroot "$VROOT" env DEBIAN_FRONTEND=noninteractive LC_ALL=C bash -euo pipefail -c '
apt-get update
apt-get -y --download-only --no-install-recommends install qindaqt-full
cp -a /var/cache/apt/archives/*.deb /build/out/ubuntu-26.10-amd64/full-repo/pool/deps/
'

# Remove any stock package in pool/deps whose exact package name is provided by pool/qindaqt (preserves qt6-base's libqt6waylandclient6!)
for f in "$FREPO/pool/qindaqt/"*.deb; do
  pkg=$(basename "$f" | cut -d_ -f1)
  rm -f "$FREPO/pool/deps/${pkg}_"*.deb
done

# Unmount temp deps chroot cleanly
safe_unmount "$VROOT" && rm -rf "$VROOT"

echo "=== [UBUNTU] Step 3: Index full-repo APT repository (QindaQt + all dependencies) ==="
chroot /chroots/ubuntu-26.10 bash -euo pipefail -c '
cd /build/out/ubuntu-26.10-amd64/full-repo
dpkg-scanpackages --multiversion pool /dev/null > Packages
gzip -9c Packages > Packages.gz
apt-ftparchive -o APT::FTPArchive::Release::Origin="QindaQt-Full" \
  -o APT::FTPArchive::Release::Label="QindaQt Full Offline Ubuntu 26.10" \
  -o APT::FTPArchive::Release::Suite="stonking" \
  -o APT::FTPArchive::Release::Codename="stonking" \
  -o APT::FTPArchive::Release::Architectures="amd64" \
  release . > Release
'

echo "=== [UBUNTU] Step 4: Write install.sh, README.md, and SHA256SUMS ==="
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
EOF
chmod +x "$OUT/install.sh"

(cd "$OUT/packages" && sha256sum *.deb > "$OUT/SHA256SUMS")

echo "=== [UBUNTU] Step 5: CLEAN-CHROOT OFFLINE VERIFICATION ==="
VTEST=/chroots/verify-ubuntu-clean
safe_unmount "$VTEST"
rm -rf "$VTEST" && mkdir -p "$VTEST"
tar --zstd -xf /content/ubuntu-26.10-minbase.tar.zst -C "$VTEST"
# Intentionally REMOVE Ubuntu network sources to prove 100% offline install!
rm -f "$VTEST/etc/apt/sources.list" "$VTEST/etc/apt/sources.list.d/"*
for mp in proc sys dev build; do mkdir -p "$VTEST/$mp"; done
mount --rbind /proc "$VTEST/proc"
mount --rbind /sys  "$VTEST/sys"
mount --rbind /dev  "$VTEST/dev"
mount --bind /content "$VTEST/build"
cat > "$VTEST/usr/sbin/policy-rc.d" <<'EOF'
#!/bin/sh
exit 101
EOF
chmod +x "$VTEST/usr/sbin/policy-rc.d"

chroot "$VTEST" env DEBIAN_FRONTEND=noninteractive LC_ALL=C bash -euo pipefail -c '
/build/out/ubuntu-26.10-amd64/install.sh --offline

REPORT=/build/out/ubuntu-26.10-amd64/verification-report.txt
{
  echo "=== UBUNTU 26.10 (stonking) CLEAN-CHROOT OFFLINE INSTALL VERIFICATION ==="
  date -u
  echo ""
  echo "--- dpkg audit ---"
  dpkg --audit && echo "dpkg --audit: CLEAN"
  echo ""
  echo "--- Installed QindaQt packages ---"
  dpkg-query -W -f="\${Package}\t\${Version}\t\${Status}\n" "qinda*" "qq*" "gabbee" "dotool" "python3-adblock" "noise-suppression-for-voice" "qt6-wayland*" 2>/dev/null | sort
  echo ""
  echo "--- Shared-library ldd verification (0 missing required) ---"
  MISSING=0
  for bin in \
    /usr/bin/qindaqt-kwin \
    /usr/bin/qindaqt-shell \
    /usr/bin/qindaqt-settings \
    /usr/bin/qindaqt-file-manager \
    /usr/bin/qindaqt-editor \
    /usr/bin/qindaqt-viewer \
    /usr/bin/qindaqt-system-monitor \
    /usr/bin/qindaqt-removable-media \
    /usr/bin/qindaqt-link \
    /usr/bin/qindaqt-link-service \
    /usr/bin/qindaoffice \
    /usr/bin/qindawrite \
    /usr/bin/qindacalc \
    /usr/bin/qindashow \
    /usr/bin/qindanote \
    /usr/bin/qindamail \
    /usr/bin/qindabooks \
    /usr/bin/qindabase \
    /usr/bin/qindadiagram \
    /usr/bin/qindaplan \
    /usr/bin/qindaweb \
    /usr/bin/qindafirewall \
    /usr/bin/qindafirewall-monitor \
    /usr/bin/qqterm \
    /usr/bin/qqmpv \
    /usr/bin/qindaarchive \
    /usr/libexec/qindafox/qindafox-launcher \
    /usr/bin/qtk-preview
  do
    if [ -x "$bin" ]; then
      bad=$(ldd "$bin" 2>&1 | grep "not found" || true)
      if [ -n "$bad" ]; then
        echo "FAIL $bin: $bad"
        MISSING=1
      else
        echo "OK   $bin"
      fi
    else
      echo "WARN missing expected binary: $bin"
    fi
  done
  # Also check any other qinda*/qq* binaries in /usr/bin, /usr/libexec, PAM module and core shared libs
  for bin in /usr/bin/qinda* /usr/bin/qq* /usr/bin/qtk-* /usr/lib/x86_64-linux-gnu/libexec/qinda* /usr/lib/x86_64-linux-gnu/libexec/xdg-desktop-portal-qindaqt /usr/libexec/qinda* /usr/libexec/qinda*/* /usr/libexec/xdg-desktop-portal-qindaqt \
             /usr/lib/x86_64-linux-gnu/security/pam_qindaqt_keyring.so \
             /usr/lib/x86_64-linux-gnu/libqindatk*.so \
             /usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/Tokens/libqindaqt_tokens_qml.so \
             /usr/lib/x86_64-linux-gnu/qt6/qml/QindaQt/AppShell/libqindaqt_app_shell.so; do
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

echo "=== [UBUNTU] REPO & VERIFICATION COMPLETE ==="
du -sh "$OUT" "$QREPO" "$FREPO" "$OUT/packages"
