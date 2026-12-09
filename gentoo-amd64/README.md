# QindaQt Full Desktop Suite — Gentoo Linux (`amd64`, systemd)

Portage overlay mirror, prebuilt `amd64` binary package host (`binpkgs/`), public GPG signing key, and `qindafox-bin` distfile for the **QindaQt Wayland Desktop Suite** on Gentoo Linux (systemd, 23.0 profile).

## Live Mirror (`sloom.studio`)

- **Overlay (Git)**: `https://sloom.studio/qindaqt/mirror/gentoo/qindaqt.git` (mirrors `https://github.com/Es00bac/QindaGentoo.git`)
- **Overlay Snapshot**: `https://sloom.studio/qindaqt/mirror/gentoo/qindaqt-overlay-2026.12.08.tar.zst`
- **Binary Package Host (41 latest QindaQt/overlay `.gpkg.tar` packages)**: `https://sloom.studio/qindaqt/mirror/gentoo/binpkgs/`
- **Binhost GPG Public Key**: `https://sloom.studio/qindaqt/mirror/gentoo/qindaqt-binhost.asc` (fingerprint `D1D453A84F0C34DCE86E5B23A8EDE14F4FDA54D2`)
- **QindaFox 155.0.1 Distfile** (for `www-client/qindafox-bin`): `https://sloom.studio/qindaqt/mirror/gentoo/distfiles/qindafox-bin-155.0.1-amd64.tar.xz`

## Quick Setup

### 1. Add the `qindaqt` Portage overlay
```bash
sudo emerge --ask app-eselect/eselect-repository dev-vcs/git
sudo eselect repository add qindaqt git https://sloom.studio/qindaqt/mirror/gentoo/qindaqt.git
# (or GitHub upstream: https://github.com/Es00bac/QindaGentoo.git)
sudo emaint sync -r qindaqt
```

### 2. Optional: enable the QindaQt binary host (speeds up desktop/office/app installs)
```bash
sudo mkdir -p /etc/portage/binrepos.conf
curl -fsSL https://sloom.studio/qindaqt/mirror/gentoo/qindaqt-binhost.conf \
  | sudo tee /etc/portage/binrepos.conf/qindaqt.conf
# Optional: import signing key for signature verification
curl -fsSL https://sloom.studio/qindaqt/mirror/gentoo/qindaqt-binhost.asc \
  | sudo gpg --homedir /etc/portage/gnupg --import
```

### 3. Optional: fetch `qindafox-bin` distfile (required for `www-client/qindaweb`)
```bash
sudo mkdir -p /var/cache/distfiles
sudo curl -fSL https://sloom.studio/qindaqt/mirror/gentoo/distfiles/qindafox-bin-155.0.1-amd64.tar.xz \
  -o /var/cache/distfiles/qindafox-bin-155.0.1-amd64.tar.xz
```

### 4. Select profile and emerge `@profile`
See `INSTALL.md` (bundled here) for full instructions, including the one-time `dev-libs/qindatk -qindaqt` bootstrap step and license grants (`x11-themes/qinda-seven`, `app-office/obsidian`), or run:
```bash
sudo ./install.sh --mirror    # or --offline when unpacked from the GitHub release tarball
```
