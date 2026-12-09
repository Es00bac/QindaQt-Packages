#!/bin/bash
set -euo pipefail

DEST=/mnt/storage/qindaqt-distro-packages
GHDIR="$DEST/gh-release-assets"
PKG_REPO="Es00bac/QindaQt-Packages"

# Create uniquely named copies of verification reports for clear release asset filenames
cp -f "$DEST/ubuntu-26.10-amd64/verification-report.txt" "$GHDIR/verification-report.ubuntu-26.10-amd64.txt"
cp -f "$DEST/arch-x86_64/verification-report.txt"        "$GHDIR/verification-report.arch-x86_64.txt"
cp -f "$DEST/fedora-45-x86_64/verification-report.txt"   "$GHDIR/verification-report.fedora-45-x86_64.txt"

upload_retry() {
  local repo="$1" tag="$2" asset="$3"
  local attempt=1
  while [ "$attempt" -le 5 ]; do
    echo ">>> Uploading $(basename "$asset") to ${repo}@${tag} (attempt $attempt/5)..."
    if gh release upload "$tag" "$asset" -R "$repo" --clobber; then
      return 0
    fi
    echo ">>> Upload transient failure for $(basename "$asset"), retrying in 5s..." >&2
    sleep 5
    attempt=$((attempt + 1))
  done
  return 1
}

ensure_release() {
  local repo="$1" tag="$2" title="$3" notes_file="$4" target="${5:-}" latest_flag="${6:-}"
  if gh release view "$tag" -R "$repo" >/dev/null 2>&1; then
    echo ">>> Updating existing release ${repo}@${tag}"
    gh release edit "$tag" -R "$repo" --title "$title" --notes-file "$notes_file"
  else
    echo ">>> Creating release ${repo}@${tag}"
    local args=(release create "$tag" -R "$repo" --title "$title" --notes-file "$notes_file")
    [ -n "$target" ] && args+=(--target "$target")
    [ -n "$latest_flag" ] && args+=("$latest_flag")
    gh "${args[@]}"
  fi
}

NOTES=$(mktemp -d /tmp/gh-notes-XXXXXX)
trap 'rm -rf "$NOTES"' EXIT

# 1. UBUNTU 26.10
cat > "$NOTES/ubuntu.md" <<'EOF'
Complete **QindaQt Wayland Desktop Suite** native `.deb` repository and installer for **Ubuntu 26.10 (`stonking`, `amd64`)**, built on Google Colab and verified in a pristine Ubuntu 26.10 minbase chroot with zero network repositories (`dpkg --audit: CLEAN`, 0 missing `ldd` libraries).

### Live APT Mirror
```bash
curl -fsSL https://sloom.studio/qindaqt/mirror/ubuntu/26.10/qindaqt.list | sudo tee /etc/apt/sources.list.d/qindaqt.list
curl -fsSL https://sloom.studio/qindaqt/mirror/ubuntu/26.10/99-qindaqt-priority | sudo tee /etc/apt/preferences.d/99-qindaqt-priority
sudo apt-get update
sudo apt-get -o Dpkg::Options::="--force-overwrite" --no-install-recommends install -y qindaqt-full
sudo /usr/bin/qindaqt-configure-sddm-pam
```

### Offline Install (Zero Network Required)
Download `qindaqt-ubuntu-26.10-amd64-full-offline.tar.zst` (1.91 GiB — all 42 QindaQt/patched `.deb`s + all 843 transitive Ubuntu 26.10 dependency `.deb`s = 885 packages total):
```bash
sha256sum -c SHA256SUMS.ubuntu-26.10-amd64 --ignore-missing
tar -I "zstd -d -T0" -xf qindaqt-ubuntu-26.10-amd64-full-offline.tar.zst
cd ubuntu-26.10-amd64
sudo ./install.sh --offline --enable-services
```
For a smaller download (`944.3 MiB`) that fetches standard Ubuntu 26.10 deps from Ubuntu mirrors, use `qindaqt-ubuntu-26.10-amd64-qinda-only.tar.zst` with `sudo ./install.sh --online --enable-services`.
EOF

ensure_release "$PKG_REPO" "ubuntu-26.10-v2026.12.08" "QindaQt Full Desktop Suite — Ubuntu 26.10 (amd64)" "$NOTES/ubuntu.md" "main"
for f in \
  "$GHDIR/SHA256SUMS.ubuntu-26.10-amd64" \
  "$GHDIR/verification-report.ubuntu-26.10-amd64.txt" \
  "$DEST/qindaqt-ubuntu-26.10-amd64-qinda-only.tar.zst" \
  "$DEST/qindaqt-ubuntu-26.10-amd64-full-offline.tar.zst"
do
  upload_retry "$PKG_REPO" "ubuntu-26.10-v2026.12.08" "$f"
done

# 2. ARCH LINUX
cat > "$NOTES/arch.md" <<'EOF'
Complete **QindaQt Wayland Desktop Suite** native `.pkg.tar.zst` Pacman repository, PKGBUILDs, and installer for **Arch Linux (`x86_64`)**, built on Google Colab and verified in a pristine Arch bootstrap chroot with zero network mirrors (`pacman -Dk: CLEAN`, 0 missing `ldd` libraries).

### Live Pacman Mirror
Add `[qindaqt]` **above** `[core]` in `/etc/pacman.conf`:
```ini
[qindaqt]
SigLevel = Optional TrustAll
Server = https://sloom.studio/qindaqt/mirror/arch/$arch
```
Then install:
```bash
sudo pacman -Syu --needed pipewire-jack pipewire-audio noto-fonts qindaqt-full
sudo /usr/bin/qindaqt-configure-sddm-pam
```

### Offline Install (Zero Network Required)
Because `qindaqt-arch-x86_64-full-offline.tar.zst` (2.42 GiB — 28 QindaQt/patched packages + 584 transitive Arch packages = 612 packages total) exceeds GitHub's 2 GiB per-file asset limit, it is split into two parts (`partaa` + `partab`):
```bash
cat qindaqt-arch-x86_64-full-offline.tar.zst.part* > qindaqt-arch-x86_64-full-offline.tar.zst
sha256sum -c SHA256SUMS.arch-x86_64 --ignore-missing
tar -I "zstd -d -T0" -xf qindaqt-arch-x86_64-full-offline.tar.zst
cd arch-x86_64
sudo ./install.sh --offline --enable-services
```
For a single-file online-deps download (`1.04 GiB`), use `qindaqt-arch-x86_64-qinda-only.tar.zst` with `sudo ./install.sh --online --enable-services`.
EOF

ensure_release "$PKG_REPO" "arch-x86_64-v2026.12.08" "QindaQt Full Desktop Suite — Arch Linux (x86_64)" "$NOTES/arch.md" "main"
for f in \
  "$GHDIR/SHA256SUMS.arch-x86_64" \
  "$GHDIR/verification-report.arch-x86_64.txt" \
  "$DEST/qindaqt-arch-x86_64-qinda-only.tar.zst" \
  "$GHDIR/qindaqt-arch-x86_64-full-offline.tar.zst.partaa" \
  "$GHDIR/qindaqt-arch-x86_64-full-offline.tar.zst.partab"
do
  upload_retry "$PKG_REPO" "arch-x86_64-v2026.12.08" "$f"
done

# 3. FEDORA 45
cat > "$NOTES/fedora.md" <<'EOF'
Complete **QindaQt Wayland Desktop Suite** native `.rpm` DNF5 repository, `.spec` files, and installer for **Fedora 45 (`x86_64`)**, built on Google Colab and verified in a pristine Fedora 45 minimal chroot with all online repos removed (0 missing `ldd` libraries across all 84 installed ELF binaries and shared libraries).

### Live DNF5 Mirror
```bash
sudo dnf -y install https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-45.noarch.rpm
curl -fsSL https://sloom.studio/qindaqt/mirror/fedora/45/qindaqt.repo | sudo tee /etc/yum.repos.d/qindaqt.repo
sudo dnf -y --no-gpgchecks install --allowerasing systemd-udev
sudo dnf -y --no-gpgchecks install --allowerasing qindaqt-full
sudo /usr/bin/qindaqt-configure-sddm-pam
```

### Offline Install (Zero Network Required)
Because `qindaqt-fedora-45-x86_64-full-offline.tar.zst` (3.16 GiB — 32 QindaQt/patched RPMs + 703 transitive Fedora 45 / RPM Fusion RPMs = 735 packages total) exceeds GitHub's 2 GiB per-file asset limit, it is split into two parts (`partaa` + `partab`):
```bash
cat qindaqt-fedora-45-x86_64-full-offline.tar.zst.part* > qindaqt-fedora-45-x86_64-full-offline.tar.zst
sha256sum -c SHA256SUMS.fedora-45-x86_64 --ignore-missing
tar -I "zstd -d -T0" -xf qindaqt-fedora-45-x86_64-full-offline.tar.zst
cd fedora-45-x86_64
sudo ./install.sh --offline --enable-services
```
For a single-file online-deps download (`1.63 GiB`), use `qindaqt-fedora-45-x86_64-qinda-only.tar.zst` with `sudo ./install.sh --online --enable-services`.
EOF

ensure_release "$PKG_REPO" "fedora-45-x86_64-v2026.12.08" "QindaQt Full Desktop Suite — Fedora 45 (x86_64)" "$NOTES/fedora.md" "main"
for f in \
  "$GHDIR/SHA256SUMS.fedora-45-x86_64" \
  "$GHDIR/verification-report.fedora-45-x86_64.txt" \
  "$DEST/qindaqt-fedora-45-x86_64-qinda-only.tar.zst" \
  "$GHDIR/qindaqt-fedora-45-x86_64-full-offline.tar.zst.partaa" \
  "$GHDIR/qindaqt-fedora-45-x86_64-full-offline.tar.zst.partab"
do
  upload_retry "$PKG_REPO" "fedora-45-x86_64-v2026.12.08" "$f"
done

# 4. GENTOO (on BOTH Es00bac/QindaQt-Packages AND Es00bac/QindaGentoo!)
cat > "$NOTES/gentoo.md" <<'EOF'
Complete **QindaQt Wayland Desktop Suite** Portage overlay snapshot (`932311b`), prebuilt `amd64` binary package host (41 latest QindaQt/overlay `.gpkg.tar` packages + `Packages`/`Packages.gz`), binhost GPG public key (`qindaqt-binhost.asc`), and Manifest-verified `qindafox-bin-155.0.1-amd64.tar.xz` distfile for **Gentoo Linux (`amd64`, systemd)**.

### Live Portage Overlay & Binhost Mirror (`sloom.studio`)
```bash
sudo emerge --ask app-eselect/eselect-repository dev-vcs/git
sudo eselect repository add qindaqt git https://sloom.studio/qindaqt/mirror/gentoo/qindaqt.git
sudo emaint sync -r qindaqt
curl -fsSL https://sloom.studio/qindaqt/mirror/gentoo/qindaqt-binhost.conf | sudo tee /etc/portage/binrepos.conf/qindaqt.conf
sudo curl -fSL https://sloom.studio/qindaqt/mirror/gentoo/distfiles/qindafox-bin-155.0.1-amd64.tar.xz \
  -o /var/cache/distfiles/qindafox-bin-155.0.1-amd64.tar.xz
```

### Local Bundle Install
```bash
sha256sum -c SHA256SUMS.gentoo-amd64 --ignore-missing
tar -I "zstd -d -T0" -xf qindaqt-gentoo-amd64-bundle.tar.zst
cd gentoo-amd64
sudo ./install.sh --local    # configures local overlay, binpkgs/, and qindafox-bin distfile
# Review INSTALL.md, or add --emerge to run the QindaTK bootstrap + emerge @profile automatically.
```
EOF

ensure_release "$PKG_REPO" "gentoo-amd64-v2026.12.08" "QindaQt Full Desktop Suite — Gentoo Linux (amd64, systemd)" "$NOTES/gentoo.md" "main"
for f in \
  "$GHDIR/SHA256SUMS.gentoo-amd64" \
  "$DEST/qindaqt-gentoo-amd64-bundle.tar.zst" \
  "$DEST/gentoo-amd64/qindaqt-overlay-2026.12.08.tar.zst" \
  "$DEST/gentoo-amd64/distfiles/qindafox-bin-155.0.1-amd64.tar.xz" \
  "$DEST/gentoo-amd64/qindaqt-binhost.asc"
do
  upload_retry "$PKG_REPO" "gentoo-amd64-v2026.12.08" "$f"
done

ensure_release "Es00bac/QindaGentoo" "v2026.12.08" "QindaQt Gentoo Overlay & amd64 Binhost (v2026.12.08)" "$NOTES/gentoo.md" "master"
for f in \
  "$GHDIR/SHA256SUMS.gentoo-amd64" \
  "$DEST/qindaqt-gentoo-amd64-bundle.tar.zst" \
  "$DEST/gentoo-amd64/qindaqt-overlay-2026.12.08.tar.zst" \
  "$DEST/gentoo-amd64/distfiles/qindafox-bin-155.0.1-amd64.tar.xz" \
  "$DEST/gentoo-amd64/qindaqt-binhost.asc"
do
  upload_retry "Es00bac/QindaGentoo" "v2026.12.08" "$f"
done

# 5. Umbrella multi-distro release on Es00bac/QindaQt (main commit 93ed2f375)
cat > "$NOTES/umbrella.md" <<'EOF'
Multi-distribution native packages, live repository mirrors, and clean-chroot verified offline bundles for the full **QindaQt Wayland Desktop Suite** (including QindaQt Desktop, `qindaqt-kwin`, patched Qt6 Wayland, QindaTK, QindaOffice, QindaWeb + QindaFox 155.0.1, QindaFirewall, QQ_Term, QindaMPV, QindaArchive, QindaLink, Gabbee, themes, and system policy).

### Live Package Mirrors (`sloom.studio`)
- **All-in-one mirror portal**: https://sloom.studio/qindaqt/mirror/
- **Ubuntu 26.10 (`amd64`, APT)**: https://sloom.studio/qindaqt/mirror/ubuntu/26.10/
- **Arch Linux (`x86_64`, Pacman)**: https://sloom.studio/qindaqt/mirror/arch/x86_64/
- **Fedora 45 (`x86_64`, DNF5)**: https://sloom.studio/qindaqt/mirror/fedora/45/x86_64/
- **Gentoo (`amd64`, Portage Overlay + Binhost + QindaFox distfile)**: https://sloom.studio/qindaqt/mirror/gentoo/

### Per-Distro GitHub Releases (Offline & Online Bundles)
- **Ubuntu 26.10 (`amd64`)**: https://github.com/Es00bac/QindaQt-Packages/releases/tag/ubuntu-26.10-v2026.12.08 (42 native `.deb`s / 885 offline closure)
- **Arch Linux (`x86_64`)**: https://github.com/Es00bac/QindaQt-Packages/releases/tag/arch-x86_64-v2026.12.08 (28 native `.pkg.tar.zst` / 612 offline closure)
- **Fedora 45 (`x86_64`)**: https://github.com/Es00bac/QindaQt-Packages/releases/tag/fedora-45-x86_64-v2026.12.08 (32 native `.rpm`s / 735 offline closure)
- **Gentoo (`amd64`, systemd)**: https://github.com/Es00bac/QindaGentoo/releases/tag/v2026.12.08 (also mirrored at https://github.com/Es00bac/QindaQt-Packages/releases/tag/gentoo-amd64-v2026.12.08)

All packaging recipes (Debian controls, Arch PKGBUILDs, Fedora `.spec`s), verification reports, and the Google Colab build pipeline are in [Es00bac/QindaQt-Packages](https://github.com/Es00bac/QindaQt-Packages).
EOF

ensure_release "Es00bac/QindaQt" "v2026.12.08" "QindaQt Full Desktop Suite — Ubuntu, Arch, Fedora & Gentoo (v2026.12.08)" "$NOTES/umbrella.md" "main" "--latest"
for f in \
  "$GHDIR/SHA256SUMS.ubuntu-26.10-amd64" \
  "$GHDIR/SHA256SUMS.arch-x86_64" \
  "$GHDIR/SHA256SUMS.fedora-45-x86_64" \
  "$GHDIR/SHA256SUMS.gentoo-amd64" \
  "$GHDIR/verification-report.ubuntu-26.10-amd64.txt" \
  "$GHDIR/verification-report.arch-x86_64.txt" \
  "$GHDIR/verification-report.fedora-45-x86_64.txt"
do
  upload_retry "Es00bac/QindaQt" "v2026.12.08" "$f"
done

echo "=== ALL GITHUB RELEASES PUBLISHED SUCCESSFULLY ==="
