"""Download all files of an open Zenodo record into AIRIS-DATA, with MD5 check.

Usage:
    python download_zenodo.py                      # uses the settings below
    python download_zenodo.py pf_004 12806420      # override directory and record id
"""
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

# ---- settings ----
directory = "pf_004"
record_id = "12806420"
# ------------------

if len(sys.argv) >= 3:
    directory, record_id = sys.argv[1], sys.argv[2]
else:
    raise ValueError('Please provide the directory name and Zenodo record id. Example: `python download_zenodo.py pf_004 12806420`')

BASE_DIR = f"/e/data1/airis-data/public_datasets/{directory.split('/')[0].split('_')[0]}"

DEST = os.path.join(BASE_DIR, directory)
os.makedirs(DEST, exist_ok=True)


def open_url(req, tries=10):
    """urlopen that waits and retries when Zenodo says 'Too Many Requests' (429) or is busy (503)."""
    for attempt in range(1, tries + 1):
        try:
            return urllib.request.urlopen(req, timeout=60)
        except urllib.error.HTTPError as e:
            if e.code not in (429, 503) or attempt == tries:
                raise
            try:
                wait = int(e.headers.get("Retry-After", ""))
            except ValueError:
                wait = 0
            wait = max(wait, min(60 * attempt, 600))     # 1, 2, 3 ... up to 10 minutes
            print(f"\nHTTP {e.code} from Zenodo (rate limit). Waiting {wait} s, then retry {attempt}/{tries - 1}...",
                  flush=True)
            time.sleep(wait)


def download(url, path, chunk=1024 * 1024):
    """Resumable download with a one-line progress display. Returns True on success."""
    done = os.path.getsize(path) if os.path.exists(path) else 0
    req = urllib.request.Request(url, headers={"Range": f"bytes={done}-"} if done else {})
    try:
        resp = open_url(req)
    except urllib.error.HTTPError as e:
        if e.code == 416:                          # nothing left to fetch
            print("Already complete:", path)
            return True
        if e.code == 404:
            print("Not found:", url)
            return False
        raise
    resumed = resp.status == 206
    if not resumed:
        done = 0                                   # server ignored Range, restart
    remaining = int(resp.headers.get("Content-Length", 0))
    total = done + remaining if remaining else 0
    print(f"Downloading {os.path.basename(path)}")
    start, last, got = time.time(), 0.0, 0
    with resp, open(path, "ab" if resumed else "wb") as f:
        while block := resp.read(chunk):
            f.write(block)
            got += len(block)
            now = time.time()
            if now - last >= 1:
                last = now
                cur = done + got
                speed = got / max(now - start, 1e-6) / 1e6
                pct = f"{100 * cur / total:5.1f}%  of {total / 1e9:.2f} GB" if total else ""
                print(f"\r{cur / 1e6:8.1f} MB  {pct}  {speed:5.1f} MB/s", end="", flush=True)
    print(f"\rSaved: {path} ({os.path.getsize(path) / 1e6:.1f} MB)" + " " * 20)
    return True


def md5sum(path, chunk=8 * 1024 * 1024):
    h = hashlib.md5()
    with open(path, "rb") as f:
        while block := f.read(chunk):
            h.update(block)
    return h.hexdigest()


# 1) Ask Zenodo for the record's file list
api = f"https://zenodo.org/api/records/{record_id}"
with open_url(api) as r:
    rec = json.load(r)

title = rec.get("metadata", {}).get("title", "")
files = rec.get("files", [])
print(f"Record {record_id}: {title}")
print(f"{len(files)} files, {sum(f['size'] for f in files) / 1e9:.2f} GB -> {DEST}")

# Keep the record's metadata next to the data
with open(os.path.join(DEST, f"zenodo_{record_id}_metadata.json"), "w") as f:
    json.dump(rec, f, indent=2)

# 2) Download and verify each file
bad = []
for fi in files:
    name = fi["key"]
    url = fi.get("links", {}).get("self") or \
        f"https://zenodo.org/records/{record_id}/files/{urllib.parse.quote(name)}?download=1"
    path = os.path.join(DEST, name)
    if not download(url, path):
        bad.append(name)
        continue
    algo, _, expected = fi.get("checksum", "").partition(":")
    if algo == "md5":
        ok = md5sum(path) == expected
        print(f"  MD5 {'OK' if ok else 'MISMATCH'}: {name}")
        if not ok:
            bad.append(name)

# 3) Summary
print("\nContents of", DEST)
for name in sorted(os.listdir(DEST)):
    p = os.path.join(DEST, name)
    if os.path.isfile(p):
        print(f"{os.path.getsize(p) / 1e6:10.1f} MB  {name}")
if bad:
    print("\nProblems with:", bad, "- delete those files and run again.")
    sys.exit(1)