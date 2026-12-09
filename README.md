# QindaQt Distro Packages & Repository Mirrors

Complete native packaging recipes, clean-chroot offline verification reports, Google Colab build pipeline, live package repository mirrors, and GitHub Release bundles for the full **QindaQt Wayland Desktop Suite** across **Ubuntu**, **Arch Linux**, **Fedora**, and **Gentoo**.

## Live Package Repository Mirrors (`sloom.studio`)

Live online repositories (QindaQt + patched Qt6 Wayland + custom packages, using standard distro mirrors for upstream dependencies) are hosted at:

- **Mirror Portal**: https://sloom.studio/qindaqt/mirror/
- **Ubuntu 26.10 (`stonking`, `amd64`, APT)**: https://sloom.studio/qindaqt/mirror/ubuntu/26.10/
- **Arch Linux (`x86_64`, Pacman)**: https://sloom.studio/qindaqt/mirror/arch/x86_64/
- **Fedora 45 (`x86_64`, DNF5)**: https://sloom.studio/qindaqt/mirror/fedora/45/x86_64/
- **Gentoo Linux (`amd64`, systemd — Portage Git Overlay + Binhost + QindaFox Distfile)**: https://sloom.studio/qindaqt/mirror/gentoo/

## GitHub Releases (Full Offline & Qinda-Only Bundles)

Every distribution has a dedicated release containing both lightweight Qinda-only packages and complete self-contained offline repositories with full transitive dependency closures:

| Distribution | Format | Release Tag | First-Party / Patched Pkgs | Full Offline Closure | Verification |
|---|---|---|---:|---:|---|
| **Ubuntu 26.10** (`amd64`) | `.deb` + APT | [`ubuntu-26.10-v2026.12.08`](https://github.com/Es00bac/QindaQt-Packages/releases/tag/ubuntu-26.10-v2026.12.08) | 42 | 885 | [`verification-report.txt`](ubuntu-26.10-amd64/verification-report.txt) |
| **Arch Linux** (`x86_64`) | `.pkg.tar.zst` + Pacman | [`arch-x86_64-v2026.12.08`](https://github.com/Es00bac/QindaQt-Packages/releases/tag/arch-x86_64-v2026.12.08) | 28 | 612 | [`verification-report.txt`](arch-x86_64/verification-report.txt) |
| **Fedora 45** (`x86_64`) | `.rpm` + DNF5 | [`fedora-45-x86_64-v2026.12.08`](https://github.com/Es00bac/QindaQt-Packages/releases/tag/fedora-45-x86_64-v2026.12.08) | 32 | 735 | [`verification-report.txt`](fedora-45-x86_64/verification-report.txt) |
| **Gentoo** (`amd64`, systemd) | Portage Overlay + `.gpkg.tar` | [`gentoo-amd64-v2026.12.08`](https://github.com/Es00bac/QindaQt-Packages/releases/tag/gentoo-amd64-v2026.12.08) | 41 binpkgs + overlay | `::gentoo` + `::qindaqt` | [`INSTALL.md`](gentoo-amd64/INSTALL.md) |

## Included Software

- **Compositor & Desktop**: `qindaqt-kwin` (6.6.6.1), patched `qt6-wayland` / `qt6-qtwayland` (all 9 QindaQt compositor patches), `qindatk` (Stage 2 with QindaQt integration) & `qindatk-raster`, `qindaqt-desktop` (Wayland shell, decorations, keyring + `pam_qindaqt_keyring.so`, portals, settings, file manager, text editor, image/PDF viewer, wallpapers, screensavers)
- **Applications**: **QindaOffice** (Write, Calc, Show, Note, Mail, Books, Base, Diagram, Plan + QXlsx), **QindaWeb** (`qindaweb`, `qindaweb-agent`) + **QindaFox** (`qindafox-bin` 155.0.1) + `python3-adblock`, **QindaFirewall**, **QQ_Term** (0.4.0), **QindaMPV**, **QindaArchive** (0.1.2), **QindaLink**, **Gabbee** (+ `dotool`), `qindaqt-system-monitor`, `qindaqt-removable-media`
- **Themes, Fonts & System Policy**: `qinda-icons`, `qinda-seven`, `qinda-breeze-painted`, `qinda-breeze-handdrawn`, `qindaqt-fonts-barlow`, `noise-suppression-for-voice`, `qindaqt-lock-pam`, `qindaqt-xdg-menu`, `qindaqt-printing`, `qindaqt-sddm-pam`, `qindaqt-full`

## Quick Offline Install (from GitHub Releases)

For releases over GitHub's 2 GiB single-asset limit (Arch & Fedora full-offline bundles), reassemble the `.part*` files first:
```bash
cat qindaqt-arch-x86_64-full-offline.tar.zst.part* > qindaqt-arch-x86_64-full-offline.tar.zst
sha256sum -c SHA256SUMS.arch-x86_64
tar -I "zstd -d -T0" -xf qindaqt-arch-x86_64-full-offline.tar.zst
cd arch-x86_64
sudo ./install.sh --offline --enable-services
```
(On Ubuntu 26.10, `qindaqt-ubuntu-26.10-amd64-full-offline.tar.zst` is under 2 GiB and needs no reassembly.)

## Reproducibility

Every Google Colab bootstrap, package build, offline repository generator, clean-chroot verification script, archive creator, and VPS mirror deployment script is included under [`colab-build-pipeline/`](colab-build-pipeline/).
