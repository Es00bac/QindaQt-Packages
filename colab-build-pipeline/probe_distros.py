import subprocess, sys

script = r'''
set -e
echo "=== 1. UBUNTU RELEASES ==="
curl -s --max-time 15 http://archive.ubuntu.com/ubuntu/dists/ | grep -oE 'href="[a-z]+/"' | sort -u | tr '\n' ' '
echo ""
for suite in noble questing resolute; do
  echo "--- Ubuntu $suite ---"
  url="http://archive.ubuntu.com/ubuntu/dists/${suite}/universe/binary-amd64/Packages.gz"
  if curl -sfI --max-time 10 "$url" >/dev/null 2>&1; then
    curl -s --max-time 30 "$url" | gunzip | awk '
      /^Package: / { pkg=$2 }
      /^Version: / { ver=$2; if (pkg ~ /^(qt6-base-dev|qt6-wayland-dev|qt6-declarative-dev|qt6-webengine-dev|libkf6coreaddons-dev|liblayershellqtinterface-dev|libkwayland-dev|libpoppler-qt6-dev|libqtermwidget6-dev|libqtermwidget-qt6-dev|libsdl3-dev|libsqlite3-dev|g\+\+|extra-cmake-modules|libei-dev|libinput-dev|libwayland-dev|wayland-protocols|plasma-wayland-protocols)$/) print "  " pkg ": " ver }
    '
    curl -s --max-time 30 "http://archive.ubuntu.com/ubuntu/dists/${suite}/main/binary-amd64/Packages.gz" | gunzip | awk '
      /^Package: / { pkg=$2 }
      /^Version: / { ver=$2; if (pkg ~ /^(libsqlite3-dev|g\+\+|libwayland-dev|wayland-protocols|libei-dev|libinput-dev|libdrm-dev|libpipewire-0.3-dev|libwireplumber-0.5-dev|libnm-dev|libpoppler-qt6-dev)$/) print "  [main] " pkg ": " ver }
    '
  else
    echo "  (not found)"
  fi
done

echo "=== 2. ARCH LINUX CURRENT ==="
for pkg in qt6-base qt6-wayland qt6-declarative qt6-webengine kcoreaddons kwayland layer-shell-qt poppler-qt6 qtermwidget sdl3 sqlite gcc extra-cmake-modules wayland-protocols plasma-wayland-protocols libei libinput; do
  ver=$(curl -s --max-time 10 "https://archlinux.org/packages/search/json/?name=${pkg}" | python3 -c "import sys,json; d=json.load(sys.stdin); r=[x for x in d.get('results',[]) if x['pkgname']=='$pkg' and x['arch'] in ('x86_64','any')]; print(r[0]['pkgver']+'-'+r[0]['pkgrel'] if r else 'NOT FOUND')" 2>/dev/null)
  echo "  $pkg: $ver"
done

echo "=== 3. FEDORA RELEASES ==="
curl -s --max-time 15 https://dl.fedoraproject.org/pub/fedora/linux/releases/ | grep -oE 'href="[0-9]+/"' | sort -u | tail -n 6
for rel in 43 44 45; do
  echo "--- Fedora $rel ---"
  base="https://dl.fedoraproject.org/pub/fedora/linux/releases/${rel}/Everything/x86_64/os"
  if ! curl -sfI --max-time 10 "${base}/repodata/repomd.xml" >/dev/null 2>&1; then
    base="https://dl.fedoraproject.org/pub/fedora/linux/development/${rel}/Everything/x86_64/os"
  fi
  if curl -sfI --max-time 10 "${base}/repodata/repomd.xml" >/dev/null 2>&1; then
    echo "  Using $base"
    prim=$(curl -s --max-time 15 "${base}/repodata/repomd.xml" | grep -oE 'repodata/[a-f0-9]+-primary\.xml\.(gz|zst|xz)' | head -n 1)
    echo "  primary: $prim"
    curl -s --max-time 60 "${base}/${prim}" -o /tmp/fed_${rel}_primary
    python3 - "$rel" "/tmp/fed_${rel}_primary" "$prim" <<'PYEOF'
import sys, gzip, lzma, xml.etree.ElementTree as ET, subprocess
rel, path, name = sys.argv[1:]
if name.endswith('.gz'):
    f = gzip.open(path, 'rb')
elif name.endswith('.xz'):
    f = lzma.open(path, 'rb')
elif name.endswith('.zst'):
    p = subprocess.Popen(['zstd', '-dc', path], stdout=subprocess.PIPE)
    f = p.stdout
else:
    f = open(path, 'rb')
wanted = {'qt6-qtbase-devel','qt6-qtwayland-devel','qt6-qtdeclarative-devel','qt6-qtwebengine-devel','kf6-kcoreaddons-devel','kwayland-devel','layer-shell-qt-devel','poppler-qt6-devel','qtermwidget-devel','SDL3-devel','sqlite-devel','gcc-c++','extra-cmake-modules','wayland-protocols-devel','plasma-wayland-protocols-devel','libei-devel','libinput-devel'}
found = {}
for event, elem in ET.iterparse(f, events=('end',)):
    if elem.tag.endswith('package'):
        nm = elem.findtext('{http://linux.duke.edu/metadata/common}name')
        if nm in wanted:
            v = elem.find('{http://linux.duke.edu/metadata/common}version')
            if v is not None:
                found[nm] = f"{v.attrib.get('ver')}-{v.attrib.get('rel')}"
        elem.clear()
for k in sorted(wanted):
    print(f"  {k}: {found.get(k, 'NOT FOUND')}")
PYEOF
  else
    echo "  (not found)"
  fi
done
'''
p = subprocess.Popen(["bash", "-c", script], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
for line in p.stdout:
    sys.stdout.write(line)
    sys.stdout.flush()
sys.exit(p.wait())
