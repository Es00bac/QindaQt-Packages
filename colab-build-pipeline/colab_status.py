#!/usr/bin/env python3
"""Fast parallel log/RC checker and raw binary downloader using Colab's proxy HTTP endpoint."""
import argparse, base64, concurrent.futures, json, os, sys
from urllib.parse import quote
import requests

def load_session(name):
    sessions = json.load(open(os.path.expanduser("~/.config/colab-cli/sessions.json")))
    return sessions[name]

def fetch_text(sess, path, tail_bytes=None):
    base = sess["url"].rstrip("/")
    tok = sess["token"]
    headers = {"Range": f"bytes=-{tail_bytes}"} if tail_bytes else {}
    r = requests.get(f"{base}/files/{quote(path.strip('/'), safe='/')}",
                     params={"authuser": "0", "colab-runtime-proxy-token": tok},
                     headers=headers, timeout=15)
    if r.status_code in (200, 206):
        return r.text
    if r.status_code == 404:
        raise FileNotFoundError(path)
    if r.status_code == 416 and tail_bytes:
        r = requests.get(f"{base}/files/{quote(path.strip('/'), safe='/')}",
                         params={"authuser": "0", "colab-runtime-proxy-token": tok}, timeout=15)
        if r.status_code == 200:
            return r.text
    r = requests.get(f"{base}/api/contents/{quote(path.strip('/'), safe='/')}",
                     params={"authuser": "0", "colab-runtime-proxy-token": tok, "content": "1"}, timeout=15)
    r.raise_for_status()
    d = r.json()
    return base64.b64decode(d["content"]).decode(errors="replace") if d.get("format") == "base64" else str(d.get("content", ""))

def check_one(spec, tail):
    sname, job = spec.split(":", 1)
    sess = load_session(sname)
    try:
        rc = fetch_text(sess, f"content/jobs/{job}.rc").strip()
    except Exception:
        rc = "(running)"
    try:
        txt = fetch_text(sess, f"content/jobs/{job}.log", tail_bytes=32768)
        lines = txt.splitlines()
        body = "\n".join(lines[-tail:])
        return f"=== {sname}:{job} [rc={rc}, tail_lines={len(lines)}] ===\n{body}"
    except Exception as e:
        return f"=== {sname}:{job} [rc={rc}] ===\n(log error: {e})"

def download_file(sname, remote_path, local_path):
    sess = load_session(sname)
    base = sess["url"].rstrip("/")
    tok = sess["token"]
    url = f"{base}/files/{quote(remote_path.strip('/'), safe='/')}"
    os.makedirs(os.path.dirname(os.path.abspath(local_path)), exist_ok=True)
    with requests.get(url, params={"authuser": "0", "colab-runtime-proxy-token": tok}, stream=True, timeout=600) as r:
        r.raise_for_status()
        total = 0
        with open(local_path, "wb") as f:
            for chunk in r.iter_content(chunk_size=1024 * 1024):
                if chunk:
                    f.write(chunk)
                    total += len(chunk)
    print(f"Downloaded {remote_path} -> {local_path} ({total / (1024*1024):.1f} MiB)", flush=True)

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p1 = sub.add_parser("check")
    p1.add_argument("specs", nargs="+", help="session:job")
    p1.add_argument("--tail", type=int, default=35)
    p2 = sub.add_parser("download")
    p2.add_argument("session"); p2.add_argument("remote"); p2.add_argument("local")
    args = ap.parse_args()
    if args.cmd == "check":
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(args.specs)) as ex:
            for res in ex.map(lambda s: check_one(s, args.tail), args.specs):
                print(res, "\n", flush=True)
    elif args.cmd == "download":
        download_file(args.session, args.remote, args.local)
