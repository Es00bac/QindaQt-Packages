#!/bin/bash
set -euo pipefail

echo "=== [ARCH] Step 1: Unpack overlay assets & download public GitHub sources ==="
mkdir -p /content/sources /content/out/arch-x86_64 /chroots/arch
tar -xzf /content/overlay-assets.tar.gz -C /content/

download_src() {
  local name="$1" url="$2"
  if [ ! -s "/content/sources/$name" ]; then
    echo "  Downloading $name ..."
    curl -fsSL --retry 3 "$url" -o "/content/sources/$name.tmp" && mv "/content/sources/$name.tmp" "/content/sources/$name"
  fi
}

download_src qindaqt-93ed2f375.tar.gz          "https://github.com/Es00bac/QindaQt/archive/93ed2f375e30e1f6ba6df89fe90381b0f557ea1d.tar.gz" &
download_src qindaqt-kwin-ac4872d87.tar.gz     "https://github.com/Es00bac/qindaqt-kwin/archive/ac4872d87db39c8203da4924446610d4f9009d31.tar.gz" &
download_src qindatk-c0a09495d.tar.gz          "https://github.com/Es00bac/QindaTK/archive/c0a09495d7984218dbc08aadcab10664dda15ecb.tar.gz" &
download_src qindaoffice-e9508ac30.tar.gz      "https://github.com/Es00bac/QindaOffice/archive/e9508ac308458b357e48a5ce1e5d031205654319.tar.gz" &
download_src qxlsx-4e82d6c07.tar.gz            "https://github.com/QtExcel/QXlsx/archive/4e82d6c0726dcc39020cc5491d0de77f787c18ef.tar.gz" &
download_src qindaweb-4019c50b5.tar.gz         "https://github.com/Es00bac/QindaWeb/archive/4019c50b5abd984785a693a3132c1e7e47087203.tar.gz" &
download_src qindafirewall-5d871924c.tar.gz    "https://github.com/Es00bac/QindaFirewall/archive/5d871924c9f70ecd6c3e0b446299787581dcd9af.tar.gz" &
download_src qqterm-215554ed2.tar.gz           "https://github.com/Es00bac/QindaQt_Apps/archive/215554ed20982ae9419884176376f693ce1d5272.tar.gz" &
download_src qindathemes-icons-ec9320a0.tar.gz "https://github.com/Es00bac/QindaThemes/archive/ec9320a0a6b3ffa6ccb0f51e83342f7395d73ef7.tar.gz" &
download_src qindathemes-seven-7387de43.tar.gz "https://github.com/Es00bac/QindaThemes/archive/7387de435541c29db07a455fb045ab1c8946a953.tar.gz" &
download_src qindaiconart-2efd8795.tar.gz      "https://github.com/Es00bac/QindaIconArt/archive/2efd8795ce9a124106a541f39766cd95c8c0ef54.tar.gz" &
download_src qindampv-26552d25.tar.gz          "https://github.com/Es00bac/QindaMPV/archive/26552d25069cc88ecc604223678000076a84aa3e.tar.gz" &
download_src qindaarchive-449554c4.tar.gz      "https://github.com/Es00bac/QindaArchive/archive/449554c49fd219e5464d75ed909edd95bfa56f14.tar.gz" &
download_src gabbee-2701fd49.tar.gz            "https://github.com/Es00bac/gabbee/archive/2701fd4997a6b29083d2fe5c46cec51eecc23965.tar.gz" &
download_src barlow-1.408.tar.gz               "https://github.com/jpt/barlow/archive/refs/tags/v1.408.tar.gz" &
wait

echo "=== [ARCH] Step 2: Bootstrap Arch Linux rootfs ==="
apt-get -qq update && apt-get -qq install -y zstd >/dev/null
if [ ! -f /content/archlinux-bootstrap-x86_64.tar.zst ]; then
  curl -fsSL --retry 3 https://geo.mirror.pkgbuild.com/iso/latest/archlinux-bootstrap-x86_64.tar.zst \
    -o /content/archlinux-bootstrap-x86_64.tar.zst
fi

ROOT=/chroots/arch/root.x86_64
if [ ! -f "$ROOT/etc/os-release" ]; then
  tar --zstd -xf /content/archlinux-bootstrap-x86_64.tar.zst -C /chroots/arch
fi

# Configure fast mirror & disable Landlock/Sandbox if container kernel restricts it
cat > "$ROOT/etc/pacman.d/mirrorlist" <<'EOF'
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
Server = https://mirror.rackspace.com/archlinux/$repo/os/$arch
Server = https://mirrors.kernel.org/archlinux/$repo/os/$arch
EOF
sed -i 's/^CheckSpace/#CheckSpace/' "$ROOT/etc/pacman.conf"
grep -q '^DisableSandbox' "$ROOT/etc/pacman.conf" || sed -i '/^\[options\]/a DisableSandbox' "$ROOT/etc/pacman.conf"
cp /etc/resolv.conf "$ROOT/etc/resolv.conf"

# Bind-mount root onto itself (Arch requirement for pacman in chroot) + pseudo-fs
mountpoint -q "$ROOT" || mount --bind "$ROOT" "$ROOT"
for mp in proc sys dev dev/pts run build; do
  mkdir -p "$ROOT/$mp"
done
if [ ! -f /content/qindafox-runtime-155.0.1.tar.zst ] && ls /content/qfox_part_* >/dev/null 2>&1; then
  cat /content/qfox_part_* > /content/qindafox-runtime-155.0.1.tar.zst
  echo "cb40f6f5f0f33e56959f1dc5378e738c54bab5398cc212b89af59456a2880ce8  /content/qindafox-runtime-155.0.1.tar.zst" | sha256sum -c -
  rm -f /content/qfox_part_*
fi

mountpoint -q "$ROOT/proc"    || mount --rbind /proc "$ROOT/proc"
mountpoint -q "$ROOT/sys"     || mount --rbind /sys "$ROOT/sys"
mountpoint -q "$ROOT/dev"     || mount --rbind /dev "$ROOT/dev"
mountpoint -q "$ROOT/build"   || mount --bind /content "$ROOT/build"

echo "=== [ARCH] Step 3: Initialize pacman keyring, upgrade, create builder user & install build deps ==="
chroot "$ROOT" bash -euo pipefail -c '
[ -d /etc/pacman.d/gnupg/private-keys-v1.d ] || { pacman-key --init; pacman-key --populate archlinux; }
pacman -Syu --noconfirm

# Create non-root builder user for makepkg
id -u builder >/dev/null 2>&1 || useradd -m -G wheel builder
mkdir -p /etc/sudoers.d
echo "builder ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/builder
chmod 0440 /etc/sudoers.d/builder

# Configure makepkg for fast parallel builds
sed -i "s/^#MAKEFLAGS=.*/MAKEFLAGS=\"-j\$(nproc)\"/" /etc/makepkg.conf
sed -i "s/!debug/debug/; s/ debug / !debug /" /etc/makepkg.conf

pacman -S --noconfirm --needed \
  base-devel git cmake ninja pkgconf extra-cmake-modules python python-pip \
  python-setuptools python-wheel python-build python-installer python-pillow \
  rust maturin \
  qt6-base qt6-declarative qt6-wayland qt6-svg qt6-imageformats \
  qt6-websockets qt6-webengine qt6-multimedia qt6-quick3d qt6-shadertools \
  qt6-5compat qt6-tools \
  karchive kcalendarcore kcolorscheme kconfig kcoreaddons kcrash kdbusaddons \
  kdeclarative kglobalaccel kguiaddons ki18n kidletime kio kitemmodels \
  knotifications kpackage kservice sonnet ksvg syntax-highlighting \
  kwidgetsaddons kwindowsystem kirigami \
  kwayland layer-shell-qt plasma-wayland-protocols wayland wayland-protocols \
  qtermwidget poppler-qt6 sdl3 sqlite qtkeychain-qt6 libvterm mpv libarchive \
  networkmanager pipewire wireplumber libei libinput libdrm pam systemd \
  polkit polkit-qt6 libsndfile lcms2 alsa-lib ffmpeg libcups libepoxy \
  libdisplay-info libcanberra libxcvt libxcb xcb-util-cursor xcb-util-keysyms \
  xcb-util-wm libx11 libxi libxres libxkbcommon libxkbcommon-x11 libevdev \
  openssl fontconfig dbus mesa libglvnd libqaccessibilityclient-qt6 xorgproto

echo "=== Check SQLite session extension & Arch repo packages ==="
python3 - <<PY
import ctypes
lib = ctypes.CDLL("libsqlite3.so")
for sym in ("sqlite3session_create", "sqlite3_column_table_name"):
    print(f"sqlite3 {sym}:", hasattr(lib, sym))
PY
for p in python-adblock dotool ttf-fira-sans ttf-hack ttf-jetbrains-mono otf-barlow ttf-barlow noto-fonts noto-fonts-emoji ttf-dejavu wqy-microhei swh-plugins noise-suppression-for-voice python-faster-whisper libreoffice-fresh sddm kio-fuse nftables ufw; do
  ver=$(pacman -Si "$p" 2>/dev/null | awk "/^Version/ {print \$3; exit}")
  echo "  $p: ${ver:-MISSING}"
done
cmake --version | head -n 1
pkg-config --modversion Qt6Core poppler-qt6 vterm sqlite3 libnm libpipewire-0.3 wireplumber-0.5 sdl3 wayland-protocols plasma-wayland-protocols
'
echo "=== [ARCH] BOOTSTRAP COMPLETE ==="
