#!/usr/bin/env python3
"""Run on qinda after delivery & unpacking to audit all 3 distro bundles against every requirement."""
import glob, os, re, subprocess, sys

DEST = "/mnt/storage/qindaqt-distro-packages"
DISTROS = [
    ("ubuntu-26.10-amd64", ".deb", "dpkg --audit: CLEAN"),
    ("arch-x86_64", ".pkg.tar.zst", "pacman -Dk: CLEAN"),
    ("fedora-45-x86_64", ".rpm", "Total missing libs flag: 0"),
]
REQUIRED_PKGS = [
    "qindaqt-kwin", "qindatk", "qindaqt-desktop", "qindaoffice",
    "qindaweb", "qindafox-bin", "qindafirewall", "qqterm",
    "qqmpv", "qindaarchive", "qindalink", "gabbee", "qindaqt-full",
]

ok = True
for distro, ext, audit_marker in DISTROS:
    print(f"\n==================== {distro} ====================")
    ddir = os.path.join(DEST, distro)
    for req_file in ["install.sh", "README.md", "SHA256SUMS", "verification-report.txt"]:
        p = os.path.join(ddir, req_file)
        if not os.path.isfile(p):
            print(f"FAIL: missing {p}")
            ok = False
    for arch in [f"qindaqt-{distro}-qinda-only.tar.zst", f"qindaqt-{distro}-full-offline.tar.zst"]:
        ap = os.path.join(DEST, arch)
        if not os.path.isfile(ap):
            print(f"FAIL: missing archive {ap}")
            ok = False
        else:
            sz = os.path.getsize(ap) / (1024 * 1024)
            print(f"  Archive: {arch} ({sz:.1f} MiB)")

    pkgs = sorted(glob.glob(os.path.join(ddir, "packages", f"*{ext}")))
    full_pkgs = []
    for root, _, files in os.walk(os.path.join(ddir, "full-repo")):
        for fn in files:
            if fn.endswith(ext) or (ext == ".pkg.tar.zst" and fn.endswith(".pkg.tar.xz")):
                full_pkgs.append(os.path.join(root, fn))
    print(f"  First-party/patched packages: {len(pkgs)}")
    print(f"  Full-repo total packages (with transitive closure): {len(full_pkgs)}")

    pkg_names = [os.path.basename(p) for p in pkgs]
    for rp in REQUIRED_PKGS:
        if not any(n.startswith(rp + "-") or n.startswith(rp + "_") for n in pkg_names):
            print(f"FAIL: required package {rp} missing in {distro}/packages/")
            ok = False

    rep_p = os.path.join(ddir, "verification-report.txt")
    if os.path.isfile(rep_p):
        rep = open(rep_p).read()
        for marker in [audit_marker, "Total missing libs flag: 0", "python3 adblock OK:", "python3 gabbee OK:"]:
            if marker not in rep:
                print(f"FAIL: verification-report.txt missing marker: {marker!r}")
                ok = False
            else:
                print(f"  Verified: {marker}")
        fails = [ln for ln in rep.splitlines() if ln.startswith("FAIL ")]
        if fails:
            print(f"FAIL: {len(fails)} ldd/check failures in verification-report.txt:")
            for ln in fails[:10]:
                print("   ", ln)
            ok = False

print("\nOVERALL AUDIT:", "PASS" if ok else "FAIL")
sys.exit(0 if ok else 1)
