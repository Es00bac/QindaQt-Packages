#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "=== [UBUNTU] Step 1: Unpack overlay assets & download public GitHub sources ==="
mkdir -p /content/sources /content/out/ubuntu-26.10-amd64 /chroots/ubuntu-26.10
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
ls -lh /content/sources/

echo "=== [UBUNTU] Step 2: Download official Ubuntu 26.10 (stonking) base rootfs ==="
apt-get -qq update && apt-get -qq install -y zstd >/dev/null
if [ ! -f /content/ubuntu-base-26.10-base-amd64.tar.gz ]; then
  curl -fsSL --retry 3 https://cdimage.ubuntu.com/ubuntu-base/releases/26.10/release/ubuntu-base-26.10-base-amd64.tar.gz \
    -o /content/ubuntu-base-26.10-base-amd64.tar.gz
fi

ROOT=/chroots/ubuntu-26.10
if [ ! -f "$ROOT/etc/os-release" ] || [ -d "$ROOT/debootstrap" ]; then
  rm -rf "$ROOT"
  mkdir -p "$ROOT"
  tar -xzf /content/ubuntu-base-26.10-base-amd64.tar.gz -C "$ROOT"
fi

# Save a pristine tarball of minimal Ubuntu 26.10 for clean-chroot verification later!
if [ ! -f /content/ubuntu-26.10-minbase.tar.zst ]; then
  echo "=== [UBUNTU] Saving pristine minbase snapshot for verification ==="
  tar --zstd -cf /content/ubuntu-26.10-minbase.tar.zst -C "$ROOT" .
fi

rm -f "$ROOT/etc/apt/sources.list"
sed -i 's/^Types: deb$/Types: deb deb-src/' "$ROOT/etc/apt/sources.list.d/ubuntu.sources" || true
sed -i 's/^Components:.*/Components: main restricted universe multiverse/' "$ROOT/etc/apt/sources.list.d/ubuntu.sources" || true
cp /etc/resolv.conf "$ROOT/etc/resolv.conf"

# Mount chroot filesystems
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

# Prevent services starting in chroot
cat > "$ROOT/usr/sbin/policy-rc.d" <<'EOF'
#!/bin/sh
exit 101
EOF
chmod +x "$ROOT/usr/sbin/policy-rc.d"

echo "=== [UBUNTU] Step 3: Install build toolchain & all Qt6/KF6/Plasma dev deps ==="
chroot "$ROOT" env DEBIAN_FRONTEND=noninteractive bash -euo pipefail -c '
apt-get update
apt-get -y upgrade
apt-get -y install \
  ca-certificates curl git patch pkg-config cmake ninja-build build-essential \
  debhelper dpkg-dev devscripts fakeroot dh-python python3-all python3-pip \
  python3-setuptools python3-wheel python3-pil zstd xz-utils \
  extra-cmake-modules \
  qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev \
  qt6-wayland-dev qt6-wayland-private-dev qt6-svg-dev qt6-image-formats-plugins \
  qt6-websockets-dev qt6-webengine-dev qt6-multimedia-dev qt6-quick3d-dev \
  qt6-shadertools-dev qt6-5compat-dev qt6-tools-dev qt6-tools-dev-tools \
  qt6-l10n-tools libqt6sql6-sqlite \
  libkf6archive-dev libkf6calendarcore-dev libkf6colorscheme-dev libkf6config-dev \
  libkf6coreaddons-dev libkf6crash-dev libkf6dbusaddons-dev libkf6declarative-dev \
  libkf6globalaccel-dev libkf6guiaddons-dev libkf6i18n-dev libkf6idletime-dev \
  libkf6kio-dev libkf6itemmodels-dev libkf6notifications-dev libkf6package-dev \
  libkf6service-dev libkf6sonnet-dev libkf6svg-dev libkf6syntaxhighlighting-dev \
  libkf6widgetsaddons-dev libkf6windowsystem-dev \
  kwayland-dev liblayershellqtinterface-dev plasma-wayland-protocols \
  wayland-protocols libwayland-dev libwayland-bin \
  libqtermwidget6-2-dev libpoppler-qt6-dev libsdl3-dev libsqlite3-dev \
  qtkeychain-qt6-dev libvterm-dev libmpv-dev libarchive-dev \
  libnm-dev libpipewire-0.3-dev libwireplumber-0.5-dev \
  libei-dev libinput-dev libdrm-dev libpam0g-dev libsystemd-dev \
  libpolkit-qt6-1-dev libpolkit-gobject-1-dev libsndfile1-dev liblcms2-dev \
  libasound2-dev libavcodec-dev libavformat-dev libavutil-dev libswscale-dev \
  libcups2-dev libepoxy-dev libdisplay-info-dev libcanberra-dev libxcvt-dev \
  libxcb1-dev libxcb-composite0-dev libxcb-cursor-dev libxcb-damage0-dev \
  libxcb-glx0-dev libxcb-icccm4-dev libxcb-image0-dev libxcb-keysyms1-dev \
  libxcb-present-dev libxcb-randr0-dev libxcb-render0-dev libxcb-shape0-dev \
  libxcb-shm0-dev libxcb-sync-dev libxcb-xfixes0-dev libxcb-xinerama0-dev \
  libxcb-xinput-dev libxcb-xkb-dev libx11-dev libxi-dev libxres-dev \
  libxkbcommon-dev libxkbcommon-x11-dev libudev-dev libevdev-dev \
  libssl-dev libfontconfig-dev libdbus-1-dev libgl-dev libegl-dev libgbm-dev \
  libqaccessibilityclient-qt6-dev x11proto-dev \
  golang-go scdoc
apt-get -y install libkirigami-dev || apt-get -y install kirigami6-dev || true

echo "=== Check any missing Ubuntu dev packages & SQLite session extension ==="
python3 - <<PY
import ctypes, subprocess
# Check sqlite3 symbols
lib = ctypes.CDLL("libsqlite3.so.0")
for sym in ("sqlite3session_create", "sqlite3_column_table_name"):
    print(f"sqlite3 {sym}:", hasattr(lib, sym))
PY
echo "=== Check optional runtime packages in Ubuntu 26.10 ==="
for p in python3-adblock dotool fonts-barlow fonts-firacode fonts-fira-sans fonts-hack fonts-jetbrains-mono fonts-exo2 fonts-noto fonts-noto-color-emoji fonts-dejavu fonts-wqy-microhei swh-plugins rnnoise-ladspa noise-suppression-for-voice python3-faster-whisper libkf6kio-dev qt6-wayland-dev-tools libqt6opengl6-dev; do
  cand=$(apt-cache policy "$p" 2>/dev/null | awk "/Candidate:/ {print \$2}")
  echo "  $p: ${cand:-MISSING}"
done
echo "=== Check Qt6 QML & cmake versions ==="
cmake --version | head -n 1
qmake6 -v || /usr/lib/qt6/bin/qmake -v || true
pkg-config --modversion Qt6Core poppler-qt6 vterm sqlite3 libnm libpipewire-0.3 wireplumber-0.5 sdl3 wayland-protocols plasma-wayland-protocols
'
echo "=== [UBUNTU] BOOTSTRAP COMPLETE ==="
