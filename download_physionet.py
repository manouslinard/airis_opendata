"""Download an open PhysioNet project into AIRIS-DATA with wget (resumable).

Usage:
    python download_physionet.py <folder> <project> [version]
    python download_physionet.py cvd_005 mitdb            # latest version, found automatically
    python download_physionet.py cvd_005 mitdb 1.0.0      # a specific version

    # credentialed projects (needs your PhysioNet username; wget asks for the password):
    python download_physionet.py cvd_006 mimic-iv-ecg 1.0 --user YOUR_USERNAME

<project> is the name in the project URL, https://physionet.org/content/<project>/
Re-running is safe: finished files are skipped (-N), partial files resume (-c).
"""
import os
import re
import shutil
import subprocess
import sys
import urllib.request

args = [a for a in sys.argv[1:]]
user = None
if "--user" in args:
    i = args.index("--user")
    user = args[i + 1] if i + 1 < len(args) else None
    del args[i:i + 2]

if len(args) not in (2, 3) or "--user" in sys.argv and not user:
    sys.exit(__doc__)
if shutil.which("wget") is None:
    sys.exit("wget not found on this machine.")

directory, project = args[0], args[1]
version = args[2] if len(args) == 3 else None
BASE_DIR = f"/e/data1/airis-data/public_datasets/{directory.split('/')[0].split('_')[0]}"
DEST = os.path.join(BASE_DIR, directory)
os.makedirs(DEST, exist_ok=True)

if version is None:
    # The project folder lists one sub-folder per released version; take the highest.
    try:
        with urllib.request.urlopen(f"https://physionet.org/files/{project}/", timeout=60) as r:
            html = r.read().decode()
        versions = re.findall(r'href="(\d+(?:\.\d+)*)/?"', html)
        version = max(versions, key=lambda v: tuple(int(x) for x in v.split(".")))
        print(f"Latest version found: {version} (all: {sorted(set(versions))})")
    except Exception as e:
        sys.exit(f"Could not find the versions automatically ({e}).\n"
                 f"Add the version as the last argument, e.g. 1.0.0 "
                 f"(see https://physionet.org/content/{project}/).")

url = f"https://physionet.org/files/{project}/{version}/"
print(f"{url} -> {DEST}")

cmd = [
    "wget", "-r", "-N", "-c", "-np",          # same flags as the PhysioNet page
    "-nH", "--cut-dirs=3",                    # files/<project>/<version>/ -> straight into DEST
    "-R", "index.html*",
    "-P", DEST,
]
if user:
    cmd += ["--user", user, "--ask-password"]
cmd.append(url)

rc = subprocess.call(cmd)

n = size = 0
for root, _, files in os.walk(DEST):
    for f in files:
        n += 1
        size += os.path.getsize(os.path.join(root, f))
print(f"\n{n} files, {size / 1e6:.1f} MB in {DEST}")
if rc != 0:
    sys.exit(f"wget exited with code {rc}. Run the same command again to resume.")