#!/bin/bash
set -euo pipefail
DEST=/mnt/storage/qindaqt-distro-packages
STAGE=/tmp/qindaqt-mirror-meta

rsync_retry() {
  local attempt=1
  while [ "$attempt" -le 6 ]; do
    if rsync --partial -e "ssh -o ServerAliveInterval=15 -o ServerAliveCountMax=6" "$@"; then
      return 0
    fi
    echo ">>> rsync transient failure (attempt $attempt/6), retrying in 5s..." >&2
    sleep 5
    attempt=$((attempt + 1))
  done
  return 1
}
rm -rf "$STAGE"
mkdir -p "$STAGE/ubuntu/26.10" "$STAGE/arch" "$STAGE/fedora/45" "$STAGE/gentoo"

# Ubuntu APT helper files
cat > "$STAGE/ubuntu/26.10/qindaqt.list" <<'EOF'
deb [trusted=yes] https://sloom.studio/qindaqt/mirror/ubuntu/26.10/ ./
EOF
cat > "$STAGE/ubuntu/26.10/99-qindaqt-priority" <<'EOF'
Package: *
Pin: origin "sloom.studio"
Pin-Priority: 1001
EOF

# Arch Pacman helper snippet
cat > "$STAGE/arch/qindaqt-pacman.conf" <<'EOF'
# Add this block ABOVE [core] in /etc/pacman.conf so patched qt6-wayland takes precedence:
[qindaqt]
SigLevel = Optional TrustAll
Server = https://sloom.studio/qindaqt/mirror/arch/$arch
EOF

# Fedora DNF5 repo file
cat > "$STAGE/fedora/45/qindaqt.repo" <<'EOF'
[qindaqt]
name=QindaQt Desktop Suite — Fedora $releasever ($basearch)
baseurl=https://sloom.studio/qindaqt/mirror/fedora/$releasever/$basearch/
enabled=1
gpgcheck=0
priority=1
EOF

# Gentoo overlay repos.conf snippet
cat > "$STAGE/gentoo/qindaqt-overlay.conf" <<'EOF'
# Place in /etc/portage/repos.conf/qindaqt.conf
[qindaqt]
location = /var/db/repos/qindaqt
sync-type = git
sync-uri = https://sloom.studio/qindaqt/mirror/gentoo/qindaqt.git
auto-sync = yes
priority = 100
EOF

# Clean HTML landing page for https://sloom.studio/qindaqt/mirror/
cat > "$STAGE/index.html" <<'EOF'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>QindaQt Package Mirrors — Ubuntu, Arch, Fedora, Gentoo</title>
  <style>
    :root { --bg:#0d1320; --card:#141d30; --fg:#e8eef8; --muted:#9bb0cf; --accent:#f59e0b; --border:#24324d; }
    * { box-sizing:border-box; }
    body { margin:0; font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif; background:var(--bg); color:var(--fg); line-height:1.55; }
    main { max-width:980px; margin:0 auto; padding:2.5rem 1.25rem 4rem; }
    h1 { font-size:2rem; margin:0 0 .4rem; }
    .sub { color:var(--muted); margin:0 0 2rem; }
    .grid { display:grid; gap:1.25rem; }
    .card { background:var(--card); border:1px solid var(--border); border-radius:12px; padding:1.25rem 1.4rem; }
    .card h2 { margin:0 0 .35rem; font-size:1.25rem; display:flex; align-items:center; justify-content:space-between; flex-wrap:wrap; gap:.5rem; }
    .badge { font-size:.78rem; font-weight:600; color:#111; background:var(--accent); padding:.15rem .55rem; border-radius:999px; }
    p.meta { color:var(--muted); font-size:.92rem; margin:.2rem 0 .8rem; }
    pre { background:#080d17; border:1px solid var(--border); border-radius:8px; padding:.85rem 1rem; overflow-x:auto; font-size:.86rem; margin:.5rem 0 .9rem; }
    a { color:#60a5fa; text-decoration:none; }
    a:hover { text-decoration:underline; }
    .links { display:flex; flex-wrap:wrap; gap:1rem; font-size:.9rem; }
    footer { margin-top:2.5rem; color:var(--muted); font-size:.88rem; border-top:1px solid var(--border); padding-top:1rem; }
  </style>
</head>
<body>
<main>
  <p style="margin:0 0 .75rem;font-size:.92rem"><a href="https://sloom.studio/qindaqt/">&larr; QindaQt Website</a> &middot; <a href="https://sloom.studio/qindaqt/docs/install/">Full Install Docs (Ubuntu, Arch, Fedora, Gentoo)</a></p>
  <h1>QindaQt Package Repository Mirrors</h1>
  <p class="sub">
    Native repositories for the full <strong>QindaQt Wayland Desktop Suite</strong>
    (QindaQt Desktop, <code>qindaqt-kwin</code>, patched Qt6 Wayland, QindaTK, QindaOffice, QindaWeb + QindaFox, QindaFirewall, QQ_Term, QindaMPV, QindaArchive, QindaLink, Gabbee, themes &amp; system policy).
    Need 100% air-gapped offline bundles with all upstream dependencies? Download them from
    <a href="https://github.com/Es00bac/QindaQt-Packages/releases">GitHub Releases (Es00bac/QindaQt-Packages)</a>.
  </p>

  <div class="grid">
    <section class="card">
      <h2>Ubuntu 26.10 (stonking, amd64) <span class="badge">APT / .deb</span></h2>
      <p class="meta">42 native packages &middot; Qt 6.11.2 (patched <code>qt6-wayland</code>) &middot; KF6 6.29.0 &middot; Plasma 6.7.5</p>
<pre>curl -fsSL https://sloom.studio/qindaqt/mirror/ubuntu/26.10/qindaqt.list | sudo tee /etc/apt/sources.list.d/qindaqt.list
curl -fsSL https://sloom.studio/qindaqt/mirror/ubuntu/26.10/99-qindaqt-priority | sudo tee /etc/apt/preferences.d/99-qindaqt-priority
sudo apt-get update
sudo apt-get -o Dpkg::Options::="--force-overwrite" --no-install-recommends install -y qindaqt-full
sudo /usr/bin/qindaqt-configure-sddm-pam</pre>
      <div class="links">
        <a href="./ubuntu/26.10/">Browse APT repo</a>
        <a href="./ubuntu/26.10/verification-report.txt">Verification report</a>
        <a href="./ubuntu/26.10/SHA256SUMS">SHA256SUMS</a>
        <a href="https://github.com/Es00bac/QindaQt-Packages/releases/tag/ubuntu-26.10-v2026.12.08">Offline GitHub Release</a>
      </div>
    </section>

    <section class="card">
      <h2>Arch Linux (x86_64) <span class="badge">Pacman / .pkg.tar.zst</span></h2>
      <p class="meta">28 native packages &middot; Qt 6.12.1 (patched <code>qt6-wayland</code>) &middot; KF6 6.32.0 &middot; Plasma 6.8.4</p>
<pre># Add [qindaqt] ABOVE [core] in /etc/pacman.conf:
[qindaqt]
SigLevel = Optional TrustAll
Server = https://sloom.studio/qindaqt/mirror/arch/$arch

# Then install the full desktop suite:
sudo pacman -Syu --needed pipewire-jack pipewire-audio noto-fonts qindaqt-full
sudo /usr/bin/qindaqt-configure-sddm-pam</pre>
      <div class="links">
        <a href="./arch/x86_64/">Browse Pacman repo</a>
        <a href="./arch/x86_64/recipes/">PKGBUILDs</a>
        <a href="./arch/x86_64/verification-report.txt">Verification report</a>
        <a href="./arch/x86_64/SHA256SUMS">SHA256SUMS</a>
        <a href="https://github.com/Es00bac/QindaQt-Packages/releases/tag/arch-x86_64-v2026.12.08">Offline GitHub Release</a>
      </div>
    </section>

    <section class="card">
      <h2>Fedora 45 (x86_64) <span class="badge">DNF5 / .rpm</span></h2>
      <p class="meta">32 native packages &middot; Qt 6.11.2 (patched <code>qt6-qtwayland</code>) &middot; KF6 6.32.0 &middot; Plasma 6.8.4</p>
<pre>sudo dnf -y install https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-45.noarch.rpm
curl -fsSL https://sloom.studio/qindaqt/mirror/fedora/45/qindaqt.repo | sudo tee /etc/yum.repos.d/qindaqt.repo
sudo dnf -y --no-gpgchecks install --allowerasing systemd-udev
sudo dnf -y --no-gpgchecks install --allowerasing qindaqt-full
sudo /usr/bin/qindaqt-configure-sddm-pam</pre>
      <div class="links">
        <a href="./fedora/45/x86_64/">Browse DNF repo</a>
        <a href="./fedora/45/qindaqt.repo">qindaqt.repo</a>
        <a href="./fedora/45/x86_64/recipes/">RPM specs</a>
        <a href="./fedora/45/x86_64/verification-report.txt">Verification report</a>
        <a href="https://github.com/Es00bac/QindaQt-Packages/releases/tag/fedora-45-x86_64-v2026.12.08">Offline GitHub Release</a>
      </div>
    </section>

    <section class="card">
      <h2>Gentoo Linux (amd64, systemd) <span class="badge">Portage Overlay + Binhost</span></h2>
      <p class="meta">Git Portage overlay mirror (<code>qindaqt</code>) &middot; 41 prebuilt <code>amd64</code> binary packages &middot; <code>qindafox-bin</code> 155.0.1 distfile</p>
<pre>sudo emerge --ask app-eselect/eselect-repository dev-vcs/git
sudo eselect repository add qindaqt git https://sloom.studio/qindaqt/mirror/gentoo/qindaqt.git
sudo emaint sync -r qindaqt
curl -fsSL https://sloom.studio/qindaqt/mirror/gentoo/qindaqt-binhost.conf | sudo tee /etc/portage/binrepos.conf/qindaqt.conf
sudo curl -fSL https://sloom.studio/qindaqt/mirror/gentoo/distfiles/qindafox-bin-155.0.1-amd64.tar.xz \
  -o /var/cache/distfiles/qindafox-bin-155.0.1-amd64.tar.xz</pre>
      <div class="links">
        <a href="./gentoo/">Browse Gentoo mirror</a>
        <a href="./gentoo/binpkgs/">Binary host (binpkgs/)</a>
        <a href="./gentoo/qindaqt-binhost.asc">Binhost GPG key</a>
        <a href="./gentoo/INSTALL.md">INSTALL.md</a>
        <a href="https://github.com/Es00bac/QindaQt-Packages/releases/tag/gentoo-amd64-v2026.12.08">Gentoo GitHub Release</a>
      </div>
    </section>
  </div>

  <footer>
    Source &amp; packaging recipes:
    <a href="https://github.com/Es00bac/QindaQt">Es00bac/QindaQt</a> &middot;
    <a href="https://github.com/Es00bac/QindaGentoo">Es00bac/QindaGentoo</a> &middot;
    <a href="https://github.com/Es00bac/QindaQt-Packages">Es00bac/QindaQt-Packages</a>
  </footer>
</main>
</body>
</html>
EOF

echo "=== Preparing target directories on hostinger-vps ==="
ssh -n hostinger-vps 'mkdir -p /var/www/sloom.studio/html/qindaqt/mirror/{ubuntu/26.10,arch/x86_64,fedora/45/x86_64,gentoo}'

echo "=== Rsyncing Ubuntu 26.10 APT repo ==="
rsync_retry -ah --info=progress2 --delete "$DEST/ubuntu-26.10-amd64/qindaqt-repo/" hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/ubuntu/26.10/
rsync_retry -ah "$DEST/ubuntu-26.10-amd64/"{install.sh,README.md,SHA256SUMS,verification-report.txt,recipes} "$STAGE/ubuntu/26.10/"* \
  hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/ubuntu/26.10/

echo "=== Rsyncing Arch Linux Pacman repo ==="
rsync_retry -ah --info=progress2 --delete "$DEST/arch-x86_64/qindaqt-repo/" hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/arch/x86_64/
rsync_retry -ah "$DEST/arch-x86_64/"{install.sh,README.md,SHA256SUMS,verification-report.txt,recipes} \
  hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/arch/x86_64/
rsync_retry -ah "$STAGE/arch/qindaqt-pacman.conf" hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/arch/

echo "=== Rsyncing Fedora 45 DNF5 repo ==="
rsync_retry -ah --info=progress2 --delete "$DEST/fedora-45-x86_64/qindaqt-repo/" hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/fedora/45/x86_64/
rsync_retry -ah "$DEST/fedora-45-x86_64/"{install.sh,README.md,SHA256SUMS,verification-report.txt,recipes} \
  hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/fedora/45/x86_64/
rsync_retry -ah "$STAGE/fedora/45/qindaqt.repo" hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/fedora/45/

echo "=== Rsyncing Gentoo overlay, binhost, pubkey, and distfiles ==="
rsync_retry -ah --info=progress2 --delete "$DEST/gentoo-amd64/" hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/gentoo/
rsync_retry -ah "$STAGE/gentoo/qindaqt-overlay.conf" hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/gentoo/

echo "=== Rsyncing mirror landing page & setting permissions ==="
rsync_retry -ah "$STAGE/index.html" hostinger-vps:/var/www/sloom.studio/html/qindaqt/mirror/index.html
ssh -n hostinger-vps 'chown -R www-data:www-data /var/www/sloom.studio/html/qindaqt && chmod -R a+rX /var/www/sloom.studio/html/qindaqt && df -h / && du -sh /var/www/sloom.studio/html/qindaqt/mirror/*'
rm -rf "$STAGE"
echo "=== VPS MIRROR DEPLOYMENT COMPLETE ==="
