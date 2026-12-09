#!/bin/bash
set -euo pipefail

DEST=/mnt/storage/qindaqt-distro-packages
GHDIR="$DEST/gh-release-assets"
PKG_REPO="Es00bac/QindaQt-Packages"

# Create uniquely named copies of verification reports for clear release asset filenames
cp -f "$DEST/ubuntu-26.10-amd64/verification-report.txt" "$GHDIR/verification-report.ubuntu-26.10-amd64.txt"
cp -f "$DEST/arch-x86_64/verification-report.txt"        "$GHDIR/verification-report.arch-x86_64.txt"
cp -f "$DEST/fedora-45-x86_64/verification-report.txt"   "$GHDIR/verification-report.fedora-45-x86_64.txt"

GH_TOKEN="$(gh auth token)"
export GH_TOKEN
UPLOAD_RELAY_HOST="${UPLOAD_RELAY_HOST:-}"

stage_to_relay() {
  local asset="$1" name="$2" local_sha="$3"
  ssh -n "$UPLOAD_RELAY_HOST" 'mkdir -p /tmp/qinda-gh-relay'
  local remote_sha
  remote_sha="$(ssh -n "$UPLOAD_RELAY_HOST" "test -f '/tmp/qinda-gh-relay/${name}' && sha256sum '/tmp/qinda-gh-relay/${name}' | awk '{print \$1}'" 2>/dev/null || true)"
  if [ "$remote_sha" = "$local_sha" ]; then
    echo ">>> Relay already has verified ${name} (${local_sha:0:12}...), reusing."
    return 0
  fi
  local r_attempt=1
  while [ "$r_attempt" -le 15 ]; do
    echo ">>> Staging ${name} to ${UPLOAD_RELAY_HOST} via resumable rsync (attempt ${r_attempt}/15)..."
    if rsync -a --partial --append-verify --timeout=60 \
        -e "ssh -o ServerAliveInterval=15 -o ServerAliveCountMax=6 -o Compression=no" \
        "$asset" "${UPLOAD_RELAY_HOST}:/tmp/qinda-gh-relay/${name}"; then
      remote_sha="$(ssh -n "$UPLOAD_RELAY_HOST" "sha256sum '/tmp/qinda-gh-relay/${name}' | awk '{print \$1}'")"
      if [ "$remote_sha" = "$local_sha" ]; then
        echo ">>> Verified staged ${name} SHA-256 on ${UPLOAD_RELAY_HOST} (${remote_sha:0:12}...)."
        return 0
      fi
      echo ">>> Checksum mismatch after append-verify on relay, delta-repairing..." >&2
      rsync -ac --inplace --timeout=60 \
        -e "ssh -o ServerAliveInterval=15 -o ServerAliveCountMax=6 -o Compression=no" \
        "$asset" "${UPLOAD_RELAY_HOST}:/tmp/qinda-gh-relay/${name}" || true
      remote_sha="$(ssh -n "$UPLOAD_RELAY_HOST" "sha256sum '/tmp/qinda-gh-relay/${name}' | awk '{print \$1}'")"
      if [ "$remote_sha" = "$local_sha" ]; then
        echo ">>> Delta-repaired and verified ${name} SHA-256 on ${UPLOAD_RELAY_HOST}."
        return 0
      fi
    fi
    echo ">>> Rsync interrupted for ${name}, resuming in 3s..." >&2
    sleep 3
    r_attempt=$((r_attempt + 1))
  done
  return 1
}

upload_retry() {
  local repo="$1" tag="$2" asset="$3"
  local name local_size rel_json rel_id existing_line existing_id existing_state existing_size
  name="$(basename "$asset")"
  local_size="$(stat -c %s "$asset")"

  rel_json="$(gh api "repos/${repo}/releases/tags/${tag}")"
  rel_id="$(printf "%s" "$rel_json" | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')"
  existing_line="$(printf "%s" "$rel_json" | python3 -c '
import json, sys
name = sys.argv[1]
for a in json.load(sys.stdin).get("assets", []):
    if a.get("name") == name:
        print(a["id"], a.get("state", ""), a.get("size", 0))
        break
' "$name")"

  if [ -n "$existing_line" ]; then
    read -r existing_id existing_state existing_size <<< "$existing_line"
    if [ "$existing_state" = "uploaded" ] && [ "$existing_size" = "$local_size" ]; then
      echo ">>> Already uploaded ${name} (${local_size} bytes) on ${repo}@${tag}, skipping."
      return 0
    fi
    echo ">>> Removing incomplete/mismatched asset ${name} (id=${existing_id}, state=${existing_state}, size=${existing_size})..."
    gh api -X DELETE "repos/${repo}/releases/assets/${existing_id}" >/dev/null || true
  fi

  local use_relay=0
  if [ -n "$UPLOAD_RELAY_HOST" ] && [ "$local_size" -gt 52428800 ]; then
    local local_sha
    local_sha="$(sha256sum "$asset" | awk '{print $1}')"
    stage_to_relay "$asset" "$name" "$local_sha"
    use_relay=1
  fi

  local attempt=1
  local enc_name
  enc_name="$(python3 -c 'import urllib.parse,sys; print(urllib.parse.quote(sys.argv[1]))' "$name")"
  local url="https://uploads.github.com/repos/${repo}/releases/${rel_id}/assets?name=${enc_name}"
  local resp_file
  resp_file="$(mktemp /tmp/gh-upload-resp-XXXXXX.json)"

  while [ "$attempt" -le 8 ]; do
    local ok=0
    if [ "$use_relay" -eq 1 ]; then
      echo ">>> Uploading ${name} (${local_size} bytes) to ${repo}@${tag} from ${UPLOAD_RELAY_HOST} (attempt ${attempt}/8)..."
      if printf 'header = "Authorization: Bearer %s"\n' "$GH_TOKEN" | \
          ssh "$UPLOAD_RELAY_HOST" \
            "curl --fail-with-body --show-error --silent --http1.1 -K - -X POST \
              -H 'Accept: application/vnd.github+json' \
              -H 'X-GitHub-Api-Version: 2022-11-28' \
              -H 'Content-Type: application/octet-stream' \
              -H 'Content-Length: ${local_size}' \
              -H 'Expect:' \
              -T '/tmp/qinda-gh-relay/${name}' \
              '${url}'" > "$resp_file"; then
        ok=1
      fi
    else
      local extra_opts=(--http1.1)
      if [ "$attempt" -ge 3 ] && [ "$attempt" -le 4 ]; then
        extra_opts=(--http1.1 --tlsv1.2 --limit-rate 8M)
      elif [ "$attempt" -ge 5 ]; then
        extra_opts=(--http1.1 --tlsv1.2 --limit-rate 5M)
      fi
      echo ">>> Uploading ${name} (${local_size} bytes) to ${repo}@${tag} via curl ${extra_opts[*]} (attempt ${attempt}/8)..."
      if curl --fail-with-body --show-error --silent "${extra_opts[@]}" \
          -X POST \
          -H "Authorization: Bearer ${GH_TOKEN}" \
          -H "Accept: application/vnd.github+json" \
          -H "X-GitHub-Api-Version: 2022-11-28" \
          -H "Content-Type: application/octet-stream" \
          -H "Content-Length: ${local_size}" \
          -H "Expect:" \
          -T "$asset" \
          "$url" -o "$resp_file"; then
        ok=1
      fi
    fi

    if [ "$ok" -eq 1 ]; then
      local up_state up_size
      read -r up_state up_size <<< "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("state",""), d.get("size",0))' "$resp_file")"
      if [ "$up_state" = "uploaded" ] && [ "$up_size" = "$local_size" ]; then
        echo ">>> Verified uploaded ${name} (${up_size} bytes)."
        rm -f "$resp_file"
        if [ "$use_relay" -eq 1 ] && [ "$local_size" -gt 600000000 ]; then
          ssh -n "$UPLOAD_RELAY_HOST" "rm -f '/tmp/qinda-gh-relay/${name}'" >/dev/null 2>&1 || true
        fi
        return 0
      fi
      echo ">>> Unexpected upload response state=${up_state} size=${up_size}" >&2
    fi

    local stale_id
    stale_id="$(gh api "repos/${repo}/releases/tags/${tag}" | python3 -c '
import json, sys
name = sys.argv[1]
for a in json.load(sys.stdin).get("assets", []):
    if a.get("name") == name and a.get("state") != "uploaded":
        print(a["id"])
        break
' "$name" || true)"
    if [ -n "$stale_id" ]; then
      gh api -X DELETE "repos/${repo}/releases/assets/${stale_id}" >/dev/null 2>&1 || true
    fi
    echo ">>> Upload transient failure for ${name}, retrying in 5s..." >&2
    sleep 5
    attempt=$((attempt + 1))
  done
  rm -f "$resp_file"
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
cleanup_all() {
  rm -rf "$NOTES"
  if [ -n "${UPLOAD_RELAY_HOST:-}" ]; then
    ssh -n "$UPLOAD_RELAY_HOST" 'rm -rf /tmp/qinda-gh-relay' >/dev/null 2>&1 || true
  fi
}
trap cleanup_all EXIT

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
