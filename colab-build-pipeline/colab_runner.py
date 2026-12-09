#!/usr/bin/env python3
"""Reliable detached runner for Google Colab sessions via colab CLI.
Uploads a bash script to /content/jobs/<name>.sh, launches it detached via nohup,
and optionally waits/polls its log & exit code with automatic retry on websocket drops.
"""
import argparse, os, subprocess, sys, tempfile, time

def run_colab(session, code, timeout=90, retries=5):
    with tempfile.NamedTemporaryFile("w", suffix=".py", delete=False) as f:
        f.write(code)
        tmp = f.name
    try:
        for attempt in range(1, retries + 1):
            p = subprocess.run(
                ["qindaqt-keyringctl", "run", "--reason",
                 f"Executing build orchestration step on Google Colab session {session}.",
                 "--", "colab", "exec", "-s", session, "--timeout", str(timeout), "-f", tmp],
                capture_output=True, text=True
            )
            if p.returncode == 0:
                return p.stdout
            if "Connection was lost" in p.stderr or "Connection was lost" in p.stdout or "TimeoutError" in p.stdout or "TimeoutError" in p.stderr:
                time.sleep(3 * attempt)
                continue
            sys.stderr.write(f"[attempt {attempt}] rc={p.returncode}\nSTDOUT:\n{p.stdout}\nSTDERR:\n{p.stderr}\n")
            time.sleep(2 * attempt)
        raise RuntimeError(f"colab exec failed after {retries} attempts on {session}")
    finally:
        try:
            os.unlink(tmp)
        except OSError:
            pass

def upload_file(session, local_path, remote_path, retries=4):
    for attempt in range(1, retries + 1):
        p = subprocess.run(
            ["qindaqt-keyringctl", "run", "--reason",
             f"Uploading {os.path.basename(local_path)} to Google Colab session {session}.",
             "--", "colab", "upload", "-s", session, local_path, remote_path],
            capture_output=True, text=True
        )
        if p.returncode == 0:
            return
        sys.stderr.write(f"[upload attempt {attempt}] rc={p.returncode}: {p.stderr}\n")
        time.sleep(3 * attempt)
    raise RuntimeError(f"upload failed for {local_path} -> {session}:{remote_path}")

def start_job(session, name, script_path):
    upload_file(session, script_path, f"/content/jobs_{name}.sh")
    code = f"""
import os, subprocess
os.makedirs('/content/jobs', exist_ok=True)
sh = '/content/jobs/{name}.sh'
os.replace('/content/jobs_{name}.sh', sh)
os.chmod(sh, 0o755)
rc_file = '/content/jobs/{name}.rc'
if os.path.exists(rc_file):
    os.unlink(rc_file)
wrapper = f'''#!/bin/bash
bash "{{sh}}" > "/content/jobs/{name}.log" 2>&1
echo $? > "/content/jobs/{name}.rc"
'''
wpath = '/content/jobs/{name}.run.sh'
with open(wpath, 'w') as f:
    f.write(wrapper)
os.chmod(wpath, 0o755)
p = subprocess.Popen(['nohup', 'bash', wpath], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
with open('/content/jobs/{name}.pid', 'w') as f:
    f.write(str(p.pid))
print(f"STARTED {name} pid={{p.pid}}")
"""
    print(run_colab(session, code).strip(), flush=True)

def status_job(session, name, tail_lines=40):
    code = f"""
import os
rc_file = '/content/jobs/{name}.rc'
log_file = '/content/jobs/{name}.log'
pid_file = '/content/jobs/{name}.pid'
pid = open(pid_file).read().strip() if os.path.exists(pid_file) else ''
alive = False
if pid.isdigit():
    try:
        os.kill(int(pid), 0)
        alive = True
    except OSError:
        alive = False
rc = open(rc_file).read().strip() if os.path.exists(rc_file) else ''
print(f"STATE pid={{pid}} alive={{alive}} rc={{rc}}")
if os.path.exists(log_file):
    lines = open(log_file, errors='replace').readlines()
    print(f"LOG_LINES={{len(lines)}}")
    for l in lines[-{tail_lines}:]:
        print(l, end='')
"""
    print(run_colab(session, code), flush=True)

def wait_job(session, name, poll_sec=20, tail_lines=30):
    last_lines = 0
    while True:
        code = f"""
import os
rc_file = '/content/jobs/{name}.rc'
log_file = '/content/jobs/{name}.log'
pid_file = '/content/jobs/{name}.pid'
pid = open(pid_file).read().strip() if os.path.exists(pid_file) else ''
alive = False
if pid.isdigit():
    try:
        os.kill(int(pid), 0)
        alive = True
    except OSError:
        alive = False
rc = open(rc_file).read().strip() if os.path.exists(rc_file) else ''
lines = open(log_file, errors='replace').readlines() if os.path.exists(log_file) else []
print(f"META|{{alive}}|{{rc}}|{{len(lines)}}")
for l in lines[{last_lines}:{last_lines + 200}]:
    print(l, end='')
"""
        out = run_colab(session, code)
        out_lines = out.splitlines()
        meta = [l for l in out_lines if l.startswith("META|")]
        if not meta:
            time.sleep(poll_sec)
            continue
        _, alive_s, rc_s, n_s = meta[0].split("|")
        idx = out_lines.index(meta[0])
        new_body = out_lines[idx+1:]
        if new_body:
            print("\n".join(new_body), flush=True)
            last_lines = min(int(n_s), last_lines + len(new_body))
        if rc_s != "":
            # print any remaining lines
            if last_lines < int(n_s):
                status_job(session, name, tail_lines=int(n_s) - last_lines)
            print(f"[{session}:{name}] FINISHED rc={rc_s}", flush=True)
            sys.exit(int(rc_s))
        if alive_s == "False" and rc_s == "":
            print(f"[{session}:{name}] PROCESS EXITED WITHOUT RC", flush=True)
            status_job(session, name, tail_lines=tail_lines)
            sys.exit(1)
        time.sleep(poll_sec)

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p1 = sub.add_parser("start")
    p1.add_argument("session"); p1.add_argument("name"); p1.add_argument("script")
    p2 = sub.add_parser("status")
    p2.add_argument("session"); p2.add_argument("name"); p2.add_argument("--tail", type=int, default=40)
    p3 = sub.add_parser("wait")
    p3.add_argument("session"); p3.add_argument("name"); p3.add_argument("--poll", type=int, default=20)
    args = ap.parse_args()
    if args.cmd == "start":
        start_job(args.session, args.name, args.script)
    elif args.cmd == "status":
        status_job(args.session, args.name, args.tail)
    elif args.cmd == "wait":
        wait_job(args.session, args.name, args.poll)
