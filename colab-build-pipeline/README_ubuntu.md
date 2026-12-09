# QindaQt Full Desktop Suite — Ubuntu 26.10 (`stonking`, amd64)

Self-contained native `.deb` package repository and installer for the complete **QindaQt Wayland Desktop Suite**, built in a clean Ubuntu 26.10 (`stonking`) chroot on Google Colab.

## Included First-Party & Patched Packages

- **Compositor & Desktop**: `qindaqt-kwin` (`6.6.6.1`, co-installable KWin 6.6 fork), `qindaqt-desktop` (Wayland shell, compositor plugin, decorations, keyring + `pam_qindaqt_keyring.so`, portals, settings, file manager, text editor, image/PDF viewer, wallpapers, screensavers)
- **Patched Qt6 Wayland**: `qt6-wayland` (`6.11.2-1+qinda11` — official Ubuntu 26.10 source rebuilt with QindaQt's 9 compositor patches for v5 precision pointer frames, multi-touch, clipboard, keyboard resources, and dma-buf feedback)
- **Shared Toolkit**: `qindatk` (built with full QindaQt integration) & `qindatk-raster`
- **Desktop Companions**: `qindaqt-system-monitor`, `qindaqt-removable-media`, `qindalink`
- **Applications**:
  - **QindaOffice** (`qindaoffice`: Write, Calc, Show, Note, Mail, Books, Base, Diagram, Plan — with vendored QXlsx and charts)
  - **QindaWeb** (`qindaweb`, `qindaweb-agent`) + **QindaFox** (`qindafox-bin` 155.0.1 runtime + native launcher) + `python3-adblock`
  - **QindaFirewall** (`qindafirewall`: UI, privileged helper, polkit policy, background monitor)
  - **QQ_Term** (`qqterm` 0.4.0)
  - **QindaMPV** (`qqmpv`)
  - **QindaArchive** (`qindaarchive` 0.1.2)
  - **Gabbee** (`gabbee` dictation & `org.qindaqt.Voice1` service) + `dotool`
- **Themes, Icons, Fonts & System Policy**: `qinda-icons`, `qinda-seven`, `qinda-breeze-painted`, `qinda-breeze-handdrawn`, `qindaqt-fonts-barlow`, `noise-suppression-for-voice`, `qindaqt-lock-pam`, `qindaqt-xdg-menu`, `qindaqt-printing`, `qindaqt-sddm-pam`, `qindaqt-full`

## Layout

- `install.sh` — automated installer (`--offline` default, or `--online`, plus optional `--enable-services`)
- `full-repo/` — complete offline APT repository containing all QindaQt `.deb`s **and** the full transitive Ubuntu 26.10 runtime dependency closure
- `qindaqt-repo/` — lightweight APT repository containing only QindaQt & custom/patched `.deb`s (resolves standard packages from Ubuntu 26.10 mirrors)
- `packages/` — direct `.deb` files + `SHA256SUMS`
- `recipes/` — Debian `control` / `postinst` packaging metadata
- `verification-report.txt` — clean-chroot offline install audit (`dpkg --audit`, `ldd`, smoke checks)

## Installation

### Offline / Full-Bundle Install (default, zero network required)
```bash
sudo ./install.sh --offline --enable-services
```

### Online Install (uses Ubuntu 26.10 mirrors for upstream deps)
```bash
sudo ./install.sh --online --enable-services
```

### Log In
Reboot (or start `sddm.service`) and choose **QindaQt (Wayland)** on the SDDM login screen. `install.sh` automatically runs `qindaqt-configure-sddm-pam` so logging in via SDDM unlocks the QindaQt keyring.
