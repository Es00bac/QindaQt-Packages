import subprocess, os

script = r'''
echo "=== UNAME / OS ==="
uname -a
cat /etc/os-release
echo "=== CPU / RAM / DISK ==="
nproc
free -h
df -h
echo "=== CAPABILITIES & TOOLS ==="
id
grep -E 'CapEff|CapBnd|NoNewPrivs' /proc/self/status
for t in docker podman unshare chroot systemd-nspawn bwrap proot debootstrap rpmbuild dpkg-deb pacman dnf apt-get cmake ninja g++ git curl tar xz zstd fpm; do
  if command -v "$t" >/dev/null 2>&1; then
    echo "  found: $t ($(command -v "$t"))"
  fi
done
echo "=== CHROOT / MOUNT TEST ==="
mkdir -p /tmp/mnttest/a /tmp/mnttest/b
mount --bind /tmp/mnttest/a /tmp/mnttest/b 2>&1 && echo "mount --bind OK" && umount /tmp/mnttest/b || echo "mount --bind FAILED"
unshare --mount --pid --fork true 2>&1 && echo "unshare mount+pid OK" || echo "unshare FAILED"
echo "=== NETWORK TEST ==="
curl -sI https://github.com/Es00bac/QindaQt | head -n 5
echo "=== CHECK REAL DATE ==="
curl -sI https://www.google.com | grep -i '^date:'
'''
r = subprocess.run(["bash", "-c", script], capture_output=True, text=True)
print(r.stdout)
if r.stderr:
    print("STDERR:", r.stderr)
