#!/bin/bash
# Run on qinda to verify transferred archive SHA-256 checksums and unpack browseable distro folders.
set -euo pipefail
DEST=/mnt/storage/qindaqt-distro-packages
cd "$DEST"

for distro in ubuntu-26.10-amd64 arch-x86_64 fedora-45-x86_64; do
  echo "=== Verifying & unpacking ${distro} ==="
  sha256sum -c "SHA256SUMS.${distro}"
  rm -rf "${DEST}/${distro}"
  tar -C "${DEST}" -I "zstd -d -T0" -xf "qindaqt-${distro}-full-offline.tar.zst"
  test -x "${DEST}/${distro}/install.sh"
  test -f "${DEST}/${distro}/verification-report.txt"
  test -f "${DEST}/${distro}/README.md"
  test -f "${DEST}/${distro}/SHA256SUMS"
  echo "--- ${distro} verified & unpacked ---"
  du -sh "${DEST}/${distro}" "${DEST}/${distro}/packages" "${DEST}/${distro}/qindaqt-repo" "${DEST}/${distro}/full-repo"
done

echo "=== ALL 3 DISTROS VERIFIED ON QINDA ==="
ls -lh "$DEST"
