# QindaQt Full Desktop Suite — Fedora 45 (`x86_64`)

Self-contained native RPM/DNF repository, `.spec` files, and installer for the complete **QindaQt Wayland Desktop Suite**, built in a clean Fedora 45 chroot on Google Colab.

## Included First-Party & Patched Packages

- **Compositor & Desktop**: `qindaqt-kwin` (`6.6.6.1`, co-installable KWin 6.6 fork), `qindaqt-desktop` (Wayland shell, compositor plugin, decorations, keyring + `pam_qindaqt_keyring.so`, portals, settings, file manager, text editor, image/PDF viewer, wallpapers, screensavers)
- **Patched Qt6 Wayland**: `qt6-qtwayland` (`6.11.2-2.qinda1.fc45` — official Fedora 45 SRPM rebuilt with QindaQt's compositor patches for v5 precision pointer frames, multi-touch, clipboard, keyboard resources, and dma-buf feedback)
- **Shared Toolkit**: `qindatk` (built with full QindaQt integration) & `qindatk-raster`
- **Desktop Companions**: `qindaqt-system-monitor`, `qindaqt-removable-media`, `qindalink`
- **Applications**:
  - **QindaOffice** (`qindaoffice`: Write, Calc, Show, Note, Mail, Books, Base, Diagram, Plan — with vendored QXlsx and charts)
  - **QindaWeb** (`qindaweb`, `qindaweb-agent`) + **QindaFox** (`qindafox-bin` 155.0.1 runtime + native launcher) + `python3-adblock`
  - **QindaFirewall** (`qindafirewall`: UI, privileged helper, polkit policy, background monitor)
  - **QQ_Term** (`qqterm` 0.4.0)
  - **QindaMPV** (`qqmpv`)
  - **QindaArchive** (`qindaarchive` 0.1.2)
  - **Gabbee** (`gabbee` dictation & `org.qindaqt.Voice1` service)
- **Themes, Icons, Fonts & System Policy**: `qinda-icons`, `qinda-seven`, `qinda-breeze-painted`, `qinda-breeze-handdrawn`, `qindaqt-fonts-barlow`, `noise-suppression-for-voice`, `qindaqt-lock-pam`, `qindaqt-xdg-menu`, `qindaqt-printing`, `qindaqt-sddm-pam`, `qindaqt-full`

## Layout

- `install.sh` — automated installer (`--offline` default, or `--online`, plus optional `--enable-services`)
- `full-repo/` — complete offline DNF repository (`repodata/`) containing all QindaQt RPMs **and** the full transitive Fedora 45 (+ RPM Fusion Free) runtime dependency closure
- `qindaqt-repo/` — lightweight DNF repository containing only QindaQt & custom/patched RPMs
- `packages/` — direct `.rpm` files + `SHA256SUMS`
- `recipes/` — complete RPM `.spec` files for every package
- `verification-report.txt` — clean-chroot offline install audit (`rpm -qa`, `ldd`, smoke checks)

## Installation

### Offline / Full-Bundle Install (default, zero network required)
```bash
sudo ./install.sh --offline --enable-services
```

### Online Install (uses Fedora 45 + RPM Fusion mirrors for upstream deps)
```bash
sudo ./install.sh --online --enable-services
```

### Log In
Reboot (or start `sddm.service`) and choose **QindaQt (Wayland)** on the SDDM login screen. `install.sh` automatically runs `qindaqt-configure-sddm-pam` so logging in via SDDM unlocks the QindaQt keyring.
