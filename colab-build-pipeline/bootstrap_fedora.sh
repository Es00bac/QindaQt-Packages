#!/bin/bash
set -euo pipefail

echo "=== [FEDORA] Step 1: Unpack overlay assets & download public GitHub sources ==="
mkdir -p /content/sources /content/out/fedora-45-x86_64 /chroots/fedora-45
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

echo "=== [FEDORA] Step 2: Download Fedora 45 Container Base rootfs ==="
apt-get -qq update && apt-get -qq install -y zstd xz-utils python3 >/dev/null
BASE_URL="https://dl.fedoraproject.org/pub/fedora/linux/releases/45/Container/x86_64/images"
IMG_NAME=$(curl -fsSL "$BASE_URL/" | grep -oE 'Fedora-Container-Base-Generic-45-[0-9.]+\.x86_64\.oci\.tar\.xz' | head -n 1)
if [ -z "$IMG_NAME" ]; then
  IMG_NAME=$(curl -fsSL "$BASE_URL/" | grep -oE 'Fedora-Container-Base[^"]+\.tar\.xz' | head -n 1)
fi
echo "Selected Fedora 45 image: $IMG_NAME"
if [ ! -f "/content/$IMG_NAME" ]; then
  curl -fsSL --retry 3 "$BASE_URL/$IMG_NAME" -o "/content/$IMG_NAME"
fi

ROOT=/chroots/fedora-45
if [ ! -f "$ROOT/etc/os-release" ]; then
  mkdir -p /tmp/fed_oci
  tar -xf "/content/$IMG_NAME" -C /tmp/fed_oci
  # Extract OCI blob layers (or Docker layer.tar)
  python3 - /tmp/fed_oci "$ROOT" <<'PY'
import json, os, sys, tarfile
oci_dir, root = sys.argv[1], sys.argv[2]
index_path = os.path.join(oci_dir, "index.json")
if os.path.exists(index_path):
    idx = json.load(open(index_path))
    m_digest = idx["manifests"][0]["digest"].split(":")[1]
    manifest = json.load(open(os.path.join(oci_dir, "blobs", "sha256", m_digest)))
    for layer in manifest["layers"]:
        ld = layer["digest"].split(":")[1]
        lpath = os.path.join(oci_dir, "blobs", "sha256", ld)
        print("Extracting layer:", lpath)
        with tarfile.open(lpath) as tf:
            tf.extractall(root, filter='fully_trusted')
else:
    # legacy docker save layout
    for r, dirs, files in os.walk(oci_dir):
        for fn in files:
            if fn.endswith(".tar"):
                with tarfile.open(os.path.join(r, fn)) as tf:
                    tf.extractall(root, filter='fully_trusted')
PY
  rm -rf /tmp/fed_oci
fi

if [ ! -f /content/fedora-45-minbase.tar.zst ]; then
  echo "=== [FEDORA] Saving pristine minbase snapshot for verification ==="
  tar --zstd -cf /content/fedora-45-minbase.tar.zst -C "$ROOT" .
fi

cp /etc/resolv.conf "$ROOT/etc/resolv.conf"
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

echo "=== [FEDORA] Step 3: Install RPM build tools & Qt6/KF6/Plasma devel deps ==="
chroot "$ROOT" bash -euo pipefail -c '
dnf -y upgrade
# Enable RPM Fusion Free for ffmpeg-devel & mpv-devel if needed, and install build deps
dnf -y install \
  "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-45.noarch.rpm" || true
dnf -y install \
  rpm-build rpmdevtools createrepo_c dnf5-plugins \
  gcc gcc-c++ make cmake ninja-build pkgconf-pkg-config git patch curl tar xz zstd \
  python3 python3-devel python3-pip python3-setuptools python3-wheel python3-pillow \
  cargo rust maturin \
  extra-cmake-modules \
  qt6-qtbase-devel qt6-qtbase-private-devel qt6-qtdeclarative-devel qt6-qtdeclarative-private-devel \
  qt6-qtwayland-devel qt6-qtsvg-devel qt6-qtimageformats \
  qt6-qtwebsockets-devel qt6-qtwebengine-devel qt6-qtmultimedia-devel \
  qt6-qtquick3d-devel qt6-qtshadertools-devel qt6-qt5compat-devel qt6-qttools-devel \
  qt6-qtbase-mysql qt6-qtbase-gui \
  kf6-karchive-devel kf6-kcalendarcore-devel kf6-kcolorscheme-devel kf6-kconfig-devel \
  kf6-kcoreaddons-devel kf6-kcrash-devel kf6-kdbusaddons-devel kf6-kdeclarative-devel \
  kf6-kglobalaccel-devel kf6-kguiaddons-devel kf6-ki18n-devel kf6-kidletime-devel \
  kf6-kio-devel kf6-kitemmodels-devel kf6-knotifications-devel kf6-kpackage-devel \
  kf6-kservice-devel kf6-sonnet-devel kf6-ksvg-devel kf6-syntax-highlighting-devel \
  kf6-kwidgetsaddons-devel kf6-kwindowsystem-devel kf6-kirigami-devel \
  kwayland-devel layer-shell-qt-devel plasma-wayland-protocols-devel \
  wayland-devel wayland-protocols-devel \
  qtermwidget-devel poppler-qt6-devel SDL3-devel sqlite-devel \
  qtkeychain-qt6-devel libvterm-devel libarchive-devel \
  NetworkManager-libnm-devel pipewire-devel wireplumber-devel \
  libei-devel libinput-devel libdrm-devel pam-devel systemd-devel \
  polkit-qt6-1-devel polkit-devel libsndfile-devel lcms2-devel \
  alsa-lib-devel cups-devel libepoxy-devel libdisplay-info-devel \
  libcanberra-devel libxcvt-devel libxcb-devel xcb-util-cursor-devel \
  xcb-util-keysyms-devel xcb-util-wm-devel xcb-util-image-devel \
  libX11-devel libXi-devel libXres-devel libxkbcommon-devel libxkbcommon-x11-devel \
  libevdev-devel openssl-devel fontconfig-devel dbus-devel \
  mesa-libGL-devel mesa-libEGL-devel mesa-libgbm-devel \
  libqaccessibilityclient-qt6-devel xorg-x11-proto-devel \
  ffmpeg-free-devel mpv-devel --skip-unavailable

echo "=== Check SQLite session extension & Fedora 45 packages ==="
python3 - <<PY
import ctypes
lib = ctypes.CDLL("libsqlite3.so.0")
for sym in ("sqlite3session_create", "sqlite3_column_table_name"):
    print(f"sqlite3 {sym}:", hasattr(lib, sym))
PY
for p in python3-adblock dotool mozilla-fira-sans-fonts google-barlow-fonts jetbrains-mono-fonts hack-fonts google-exo-2-fonts google-noto-sans-fonts google-noto-emoji-color-fonts dejavu-sans-fonts wqy-microhei-fonts ladspa-swh-plugins noise-suppression-for-voice python3-faster-whisper libreoffice sddm kio-fuse nftables ufw mpv-devel ffmpeg-free-devel ffmpeg-devel qt6-qtwayland-private-devel; do
  ver=$(dnf -q info "$p" 2>/dev/null | awk "/^Version/ {print \$3; exit}")
  echo "  $p: ${ver:-MISSING}"
done
cmake --version | head -n 1
pkg-config --modversion Qt6Core poppler-qt6 vterm sqlite3 libnm libpipewire-0.3 wireplumber-0.5 sdl3 wayland-protocols plasma-wayland-protocols
'
echo "=== [FEDORA] BOOTSTRAP COMPLETE ==="
