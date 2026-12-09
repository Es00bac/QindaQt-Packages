import subprocess
for url in [
    "https://changelogs.ubuntu.com/meta-release-development",
    "https://releases.ubuntu.com/",
]:
    print("=== " + url + " ===")
    out = subprocess.run(["curl", "-s", "--max-time", "10", url], capture_output=True, text=True).stdout
    print("\n".join(out.splitlines()[-35:]))
