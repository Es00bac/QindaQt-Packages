#!/bin/bash
set -euo pipefail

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
    echo "ERROR: mounts still active under $d — refusing rm -rf!" >&2
    return 1
  fi
}

echo "=== [UBUNTU RECOVERY] Step 1: Safely clean old verify chroot ==="
safe_unmount /chroots/verify-ubuntu-clean && rm -rf /chroots/verify-ubuntu-clean
safe_unmount /chroots/verify-ubuntu-deps && rm -rf /chroots/verify-ubuntu-deps

echo "=== [UBUNTU RECOVERY] Step 2: Restore ubuntu-26.10-minbase.tar.zst ==="
OUT=/content/out/ubuntu-26.10-amd64
mkdir -p "$OUT/packages" "$OUT/recipes" /content/jobs
cp -f /content/README_ubuntu.md "$OUT/README.md"

if [ ! -s /content/ubuntu-26.10-minbase.tar.zst ]; then
  apt-get -qq update && apt-get -qq install -y zstd >/dev/null
  curl -fsSL --retry 3 https://cdimage.ubuntu.com/ubuntu-base/releases/26.10/release/ubuntu-base-26.10-base-amd64.tar.gz \
    -o /content/ubuntu-base-26.10-base-amd64.tar.gz
  TMPMIN=$(mktemp -d /tmp/minbase-XXXXXX)
  tar -xzf /content/ubuntu-base-26.10-base-amd64.tar.gz -C "$TMPMIN"
  tar --zstd -cf /content/ubuntu-26.10-minbase.tar.zst -C "$TMPMIN" .
  rm -rf "$TMPMIN"
  ls -lh /content/ubuntu-26.10-minbase.tar.zst
fi

echo "=== [UBUNTU RECOVERY] Step 3: Repack all 42 built & installed Ubuntu 26.10 .deb packages ==="
mountpoint -q /chroots/ubuntu-26.10/build || mount --bind /content /chroots/ubuntu-26.10/build
chroot /chroots/ubuntu-26.10 env DEBIAN_FRONTEND=noninteractive LC_ALL=C bash -euo pipefail <<'INNER'
apt-get -qq update
apt-get -y install dpkg-repack >/dev/null
rm -rf /tmp/repack_out /tmp/repack_work
mkdir -p /tmp/repack_out /tmp/repack_work

dpkg-query -W -f='${Status}\t${Package}\t${Version}\n' \
  | grep '^install ok installed' \
  | awk -F'\t' '$3 ~ /qinda/ || $2 ~ /^(qinda|qq|gabbee|dotool|python3-adblock|noise-suppression-for-voice)/ {print $2}' \
  | sort -u > /tmp/repack_pkgs.txt

echo "Repacking $(wc -l < /tmp/repack_pkgs.txt) installed packages..."
xargs -P 8 -I{} bash -euo pipefail -c '
  pkg="$1"
  wd="/tmp/repack_work/$pkg"
  mkdir -p "$wd"
  cd "$wd"
  echo "  -> dpkg-repack $pkg"
  dpkg-repack --tag=none "$pkg"
  mv "$wd"/*.deb /tmp/repack_out/
' _ {} < /tmp/repack_pkgs.txt

rm -f /build/out/ubuntu-26.10-amd64/packages/*.deb
mv /tmp/repack_out/*.deb /build/out/ubuntu-26.10-amd64/packages/
for deb in /build/out/ubuntu-26.10-amd64/packages/*.deb; do
  pkg=$(dpkg-deb -f "$deb" Package)
  mkdir -p "/build/out/ubuntu-26.10-amd64/recipes/$pkg"
  dpkg-deb -e "$deb" "/build/out/ubuntu-26.10-amd64/recipes/$pkg"
done
echo "Repacked $(ls /build/out/ubuntu-26.10-amd64/packages/*.deb | wc -l) .deb packages cleanly!"
ls -lh /build/out/ubuntu-26.10-amd64/packages/
INNER
echo "=== [UBUNTU RECOVERY] COMPLETE ==="
