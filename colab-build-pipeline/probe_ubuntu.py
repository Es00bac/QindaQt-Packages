import subprocess, sys

script = r'''
echo "=== Ubuntu devel Release ==="
curl -s http://archive.ubuntu.com/ubuntu/dists/devel/Release | head -n 15
echo "=== Check Ubuntu 26.10 / s* dists ==="
for c in $(curl -s http://archive.ubuntu.com/ubuntu/dists/ | grep -oE '[a-z]+/' | tr -d '/' | sort -u); do
  rel=$(curl -s --max-time 5 "http://archive.ubuntu.com/ubuntu/dists/${c}/Release" | grep -E '^(Codename|Version|Suite|Date):' | tr '\n' ' ')
  if echo "$rel" | grep -qE '26\.|27\.'; then
    echo "  $c => $rel"
  fi
done
echo "=== Check Ubuntu 26.10 (if exists) packages ==="
for c in $(curl -s http://archive.ubuntu.com/ubuntu/dists/ | grep -oE '[a-z]+/' | tr -d '/' | sort -u); do
  ver=$(curl -s --max-time 5 "http://archive.ubuntu.com/ubuntu/dists/${c}/Release" | awk '/^Version:/ {print $2}')
  if [ "$ver" = "26.10" ]; then
    echo "--- Ubuntu 26.10 ($c) ---"
    curl -s "http://archive.ubuntu.com/ubuntu/dists/${c}/universe/binary-amd64/Packages.gz" | gunzip | awk '
      /^Package: / { pkg=$2 }
      /^Version: / { ver=$2; if (pkg ~ /^(qt6-base-dev|qt6-wayland-dev|qt6-declarative-dev|qt6-webengine-dev|libkf6coreaddons-dev|liblayershellqtinterface-dev|kwayland-dev|libpoppler-qt6-dev|libqtermwidget.*-dev|libsdl3-dev|libsqlite3-dev|extra-cmake-modules|plasma-wayland-protocols)$/) print "  " pkg ": " ver }
    '
    curl -s "http://archive.ubuntu.com/ubuntu/dists/${c}/main/binary-amd64/Packages.gz" | gunzip | awk '
      /^Package: / { pkg=$2 }
      /^Version: / { ver=$2; if (pkg ~ /^(libsqlite3-dev|g\+\+|libwayland-dev|wayland-protocols|libei-dev|libinput-dev|libdrm-dev|libpipewire-0.3-dev|libwireplumber-0.5-dev|libnm-dev)$/) print "  [main] " pkg ": " ver }
    '
  fi
done
'''
p = subprocess.Popen(["bash", "-c", script], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
for line in p.stdout:
    sys.stdout.write(line)
    sys.stdout.flush()
sys.exit(p.wait())
