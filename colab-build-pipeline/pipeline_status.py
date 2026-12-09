#!/usr/bin/env python3
"""Ultra-fast (~1.5s) dashboard of all 3 Colab VMs across core -> apps -> verify -> archive."""
import argparse, concurrent.futures, sys, time, requests
sys.path.insert(0, "/home/cabewse/.gemini/antigravity-cli/brain/cabbbccc-d21f-44d8-8afd-c0874ff171ff/scratch")
import colab_status

TARGETS = [
    ("ubuntu", "qinda-pkg-builder", "core_ubuntu"),
    ("arch",   "qinda-build-arch",  "core_arch"),
    ("fedora", "qinda-build-fedora","core_fedora_3"),
]

def inspect_distro(distro, sess_name, core_job, compact=False):
    try:
        sess = colab_status.load_session(sess_name)
    except KeyError:
        return f"[{distro:6s}] DELIVERED & VM STOPPED"
    base = sess["url"].rstrip("/")
    tok = sess["token"]
    rs = requests.Session()
    r = rs.get(f"{base}/api/contents/content/jobs",
               params={"authuser": "0", "colab-runtime-proxy-token": tok, "content": "1"}, timeout=20)
    r.raise_for_status()
    names = {item["name"] for item in r.json().get("content", [])}

    stages = [
        ("core", core_job),
        ("apps", f"apps_{distro}"),
        ("verify", f"verify_{distro}"),
        ("archive", f"archive_{distro}"),
        ("chain", f"chain_{distro}"),
    ]
    st_map = {}
    active_job = None
    failed_job = None
    for label, job in stages:
        rc_name = f"{job}.rc"
        log_name = f"{job}.log"
        if rc_name in names:
            rc = rs.get(f"{base}/files/content/jobs/{rc_name}",
                        params={"authuser": "0", "colab-runtime-proxy-token": tok}, timeout=20).text.strip()
            st = f"rc={rc}"
            if rc != "0" and label != "chain":
                failed_job = (label, job, rc)
        elif log_name in names:
            st = "RUN"
            if label != "chain":
                active_job = (label, job)
        else:
            st = "-"
        st_map[label] = st

    show = failed_job[:2] if failed_job else active_job
    tail_lines = []
    if show:
        label, job = show
        rlog = rs.get(f"{base}/files/content/jobs/{job}.log",
                      params={"authuser": "0", "colab-runtime-proxy-token": tok},
                      headers={"Range": "bytes=-32768"}, timeout=20)
        if rlog.status_code == 416:
            rlog = rs.get(f"{base}/files/content/jobs/{job}.log",
                          params={"authuser": "0", "colab-runtime-proxy-token": tok}, timeout=20)
        tail_lines = [l for l in rlog.text.splitlines() if l.strip()]

    if compact and not failed_job:
        summary = " ".join(f"{k}:{v}" for k, v in st_map.items())
        useful = [l for l in tail_lines if not l.startswith(("Detected locale", "Qt depends on", "If this causes", "for more information."))]
        last = useful[-1][:110] if useful else (tail_lines[-1][:110] if tail_lines else "")
        return f"[{distro:6s}] {summary} | {last}"

    out = [f"=== {distro.upper()} ({sess_name}) ==="]
    for label, job in stages:
        out.append(f"  {label:7s} ({job:14s}): {st_map[label]}")
    if show:
        n = 18 if failed_job else 4
        out.append(f"  --- tail ({show[0]}: {show[1]}) ---")
        for l in tail_lines[-n:]:
            out.append(f"    {l[:140]}")
    return "\n".join(out)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--compact", action="store_true")
    ap.add_argument("--pace", type=float, default=0.0)
    ap.add_argument("--only", help="Comma-separated distro names to poll")
    args = ap.parse_args()
    if args.pace > 0:
        time.sleep(args.pace)
    targets = TARGETS
    if args.only:
        want = set(args.only.split(","))
        targets = [t for t in TARGETS if t[0] in want]
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, len(targets))) as ex:
        futs = [(t[0], ex.submit(inspect_distro, *t, args.compact)) for t in targets]
        for distro, f in futs:
            try:
                print(f.result())
            except Exception as e:
                print(f"[{distro:6s}] (transient poll error: {e.__class__.__name__})")

if __name__ == "__main__":
    main()
