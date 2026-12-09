#!/usr/bin/env python3
"""Stream verified build bundles directly from Colab VMs to qinda:/mnt/storage/qindaqt-distro-packages/
without storing tokens on disk or passing them on remote command lines.
"""
import argparse, json, os, subprocess, sys
from urllib.parse import quote

QINDA_DEST = "/mnt/storage/qindaqt-distro-packages"

def stream_from_colab_to_qinda(session_name, remote_colab_path, qinda_dest_path):
    sessions = json.load(open(os.path.expanduser("~/.config/colab-cli/sessions.json")))
    s = sessions[session_name]
    base = s["url"].rstrip("/")
    tok = s["token"]
    url = f"{base}/files/{quote(remote_colab_path.strip('/'), safe='/')}?authuser=0&colab-runtime-proxy-token={tok}"
    # Pass URL via stdin to curl -K - on qinda so the token never appears in ps/argv or disk!
    remote_cmd = (
        f"mkdir -p $(dirname '{qinda_dest_path}') && "
        f"curl -fSL --retry 5 --retry-delay 3 -K - -o '{qinda_dest_path}' && "
        f"ls -lh '{qinda_dest_path}' && sha256sum '{qinda_dest_path}'"
    )
    p = subprocess.run(
        ["ssh", "qinda.tailf118c.ts.net", remote_cmd],
        input=f'url = "{url}"\n',
        text=True,
    )
    if p.returncode != 0:
        raise RuntimeError(f"Failed transferring {session_name}:{remote_colab_path} -> qinda:{qinda_dest_path}")

def deliver_distro(session_name, distro):
    files = [
        f"SHA256SUMS.{distro}",
        f"qindaqt-{distro}-qinda-only.tar.zst",
        f"qindaqt-{distro}-full-offline.tar.zst",
    ]
    for fn in files:
        print(f">>> Streaming {session_name}:/content/deliver/{fn} -> qinda:{QINDA_DEST}/{fn}", flush=True)
        stream_from_colab_to_qinda(session_name, f"content/deliver/{fn}", f"{QINDA_DEST}/{fn}")
    print(f">>> Verifying SHA-256 on qinda for {distro}...", flush=True)
    p = subprocess.run(
        ["ssh", "qinda.tailf118c.ts.net", f"cd '{QINDA_DEST}' && sha256sum -c 'SHA256SUMS.{distro}'"],
        text=True,
    )
    if p.returncode != 0:
        raise RuntimeError(f"SHA-256 verification failed on qinda for {distro}")
    print(f">>> {distro} DELIVERED & SHA-256 VERIFIED ON QINDA!", flush=True)

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--distro", help="Deliver all 3 release files for <distro> and verify SHA-256 on qinda")
    ap.add_argument("session")
    ap.add_argument("colab_path", nargs="?")
    ap.add_argument("qinda_path", nargs="?")
    args = ap.parse_args()
    if args.distro:
        deliver_distro(args.session, args.distro)
    else:
        if not args.colab_path or not args.qinda_path:
            ap.error("Provide either --distro <name> or <colab_path> <qinda_path>")
        stream_from_colab_to_qinda(args.session, args.colab_path, args.qinda_path)
