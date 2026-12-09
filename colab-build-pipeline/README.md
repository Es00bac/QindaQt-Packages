# QindaQt Multi-Distro Google Colab Build Pipeline

Reproducible scripts used on Google Colab high-RAM CPU VMs (8 cores, 50 GiB RAM) to build, package, resolve full transitive dependency closures, and clean-chroot offline-verify the complete QindaQt desktop suite for:

- **Ubuntu 26.10 (`stonking`, `amd64`)** — native `.deb` packages + APT repos
- **Arch Linux (`x86_64`)** — native `.pkg.tar.zst` packages + Pacman repos + PKGBUILDs
- **Fedora 45 (`x86_64`)** — native `.rpm` packages + DNF5 repos + `.spec` files

## Pipeline Stages

1. **Bootstrap clean distro chroots** (`bootstrap_ubuntu.sh`, `bootstrap_arch.sh`, `bootstrap_fedora.sh`)
   - Captures pristine minimal base snapshots (`ubuntu-26.10-minbase.tar.zst`, `archlinux-bootstrap-x86_64.tar.zst`, `fedora-45-minbase.tar.zst`) for clean-chroot offline verification.
   - Installs Qt6, KF6, Plasma, Wayland, Poppler, SDL3, SQLite, and compiler toolchains.
2. **Phase A — Core & Patched Base** (`build_core_ubuntu.sh`, `build_core_arch.sh`, `build_core_fedora.sh`)
   - Rebuilds distro-native `qt6-wayland` / `qt6-qtwayland` with QindaQt's 9 compositor Wayland patches.
   - Builds `qindaqt-fonts-barlow`, `dotool` (Ubuntu/Arch), `noise-suppression-for-voice` (Ubuntu/Fedora), `python3-adblock` (Ubuntu/Fedora), `qinda-icons`, `qinda-breeze-painted`, `qinda-breeze-handdrawn`, `qindaqt-lock-pam`, `qindaqt-xdg-menu`, `qindaqt-printing`, `qindaqt-kwin`, `qindatk` (Stage 1 bootstrap) + `qindatk-raster`, `qindaqt-desktop`, and `qindatk` (Stage 2 final with `-DQINDATK_PREVIEW_QINDAQT=ON`).
3. **Phase B — Full Application Suite & Metapackage** (`build_apps_ubuntu.sh`, `build_apps_arch.sh`, `build_apps_fedora.sh`)
   - Builds `qindaqt-system-monitor`, `qindaqt-removable-media`, `qindalink`, `qinda-seven`, `qqterm` (QQ_Term 0.4.0), `qqmpv`, `qindaarchive`, `qindafirewall`, `qindaoffice` (with vendored QXlsx), `qindafox-bin` (155.0.1 runtime + native launcher), `qindaweb` + `qindaweb-agent`, `gabbee`, `qindaqt-sddm-pam`, and `qindaqt-full`.
4. **Phase C — Repository Generation, Full Dependency Closure & Clean-Chroot Offline Verification** (`repo_verify_ubuntu.sh`, `repo_verify_arch.sh`, `repo_verify_fedora.sh`)
   - Builds `qindaqt-repo/` and downloads the full transitive runtime dependency closure into `full-repo/`.
   - Generates `install.sh` and `SHA256SUMS`.
   - Extracts a fresh minimal chroot, **removes all online mirrors**, runs `./install.sh --offline`, audits package DB integrity, verifies `ldd` with 0 missing libraries across every installed ELF binary, checks runtime integration files, and runs headless smoke tests.
5. **Archive & Delivery** (`make_archives.sh`, `deliver_to_qinda.py`, `verify_and_unpack_on_qinda.sh`)
   - Produces both `qindaqt-<distro>-qinda-only.tar.zst` and `qindaqt-<distro>-full-offline.tar.zst` with SHA-256 verification.
