#!/bin/bash
# Runs inside a Colab VM to create compressed qinda-only and full-offline archives + SHA256SUMS.
# Usage: bash make_archives.sh <distro_dir_name>   (e.g. ubuntu-26.10-amd64 | arch-x86_64 | fedora-45-x86_64)
set -euo pipefail
DISTRO="$1"
OUT="/content/out/${DISTRO}"
DELIVER="/content/deliver"
mkdir -p "$DELIVER"

echo "=== Creating compressed bundles for ${DISTRO} ==="
test -f "$OUT/verification-report.txt"
test -x "$OUT/install.sh"
test -f "$OUT/SHA256SUMS"
test -f "$OUT/README.md"

QONLY="${DELIVER}/qindaqt-${DISTRO}-qinda-only.tar.zst"
FULL="${DELIVER}/qindaqt-${DISTRO}-full-offline.tar.zst"

# 1. Qinda-only archive (packages + qindaqt-repo + recipes + install.sh + README.md + SHA256SUMS + verification-report.txt)
tar -C /content/out \
  --exclude="${DISTRO}/full-repo" \
  -I "zstd -T0 -3" \
  -cf "$QONLY" \
  "${DISTRO}"

# 2. Full self-contained offline archive (everything including full-repo)
tar -C /content/out \
  -I "zstd -T0 -3" \
  -cf "$FULL" \
  "${DISTRO}"

(cd "$DELIVER" && sha256sum "qindaqt-${DISTRO}-qinda-only.tar.zst" "qindaqt-${DISTRO}-full-offline.tar.zst" > "SHA256SUMS.${DISTRO}")
ls -lh "$QONLY" "$FULL"
cat "${DELIVER}/SHA256SUMS.${DISTRO}"
echo "=== ARCHIVES READY FOR ${DISTRO} ==="
