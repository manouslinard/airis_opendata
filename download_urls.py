"""Download a list of direct file URLs (CELLxGENE, LungMAP S3, any https link) into AIRIS-DATA.

Usage:
    python download_urls.py <folder> URL [URL ...]
    python download_urls.py <folder> urls.txt          # one URL per line, # for comments

Examples:
    python download_urls.py pf_007 https://datasets.cellxgene.cziscience.com/5f863718-....h5ad
    python download_urls.py pf_009 lungmap_pf_009.txt

Re-running is safe: finished files are skipped, partial files are resumed.
For CELLxGENE files it also looks up each dataset's title and writes it to manifest.tsv,
because the file names are only IDs.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

if len(sys.argv) < 3:
    sys.exit(__doc__)

directory, items = sys.argv[1], sys.argv[2:]
BASE_DIR = f"/e/data1/airis-data/public_datasets/{directory.split('/')[0].split('_')[0]}"

DEST = os.path.join(BASE_DIR, directory)
os.makedirs(DEST, exist_ok=True)

# Collect URLs from the command line and/or text files
urls = []
for item in items:
    if os.path.isfile(item):
        with open(item) as f:
            urls += [ln.strip() for ln in f if ln.strip() and not ln.lstrip().startswith("#")]
    else:
        urls.append(item)
urls = list(dict.fromkeys(urls))            # drop duplicates, keep order


def download(url, path, chunk=1024 * 1024):
    """Resumable download with a one-line progress display. Returns True on success."""
    done = os.path.getsize(path) if os.path.exists(path) else 0
    # Some hosts (e.g. Mendeley) reject urllib's default User-Agent with HTTP 403
    headers = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36"}
    if done:
        headers["Range"] = f"bytes={done}-"
    req = urllib.request.Request(url, headers=headers)
    try:
        resp = urllib.request.urlopen(req, timeout=60)
    except urllib.error.HTTPError as e:
        if e.code == 416:                          # nothing left to fetch
            print("Already complete:", os.path.basename(path))
            return True
        print(f"HTTP {e.code} for {url}")
        return False
    except urllib.error.URLError as e:
        print(f"Cannot reach {url}: {e.reason}")
        return False
    resumed = resp.status == 206
    if not resumed:
        done = 0                                   # server ignored Range, restart
    remaining = int(resp.headers.get("Content-Length", 0))
    total = done + remaining if remaining else 0
    print(f"Downloading {os.path.basename(path)}" + (f" (resuming at {done / 1e6:.0f} MB)" if resumed else ""))
    start, last, got = time.time(), 0.0, 0
    try:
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
    except (OSError, TimeoutError) as e:
        print(f"\nInterrupted ({e}). Run the same command again to resume.")
        return False
    size = os.path.getsize(path)
    if total and size != total:
        print(f"\nIncomplete: {size} of {total} bytes. Run again to resume.")
        return False
    print(f"\rSaved: {os.path.basename(path)} ({size / 1e6:.1f} MB)" + " " * 30)
    return True


def cellxgene_info(url):
    """Best-effort lookup of a CELLxGENE dataset's title; returns {} if it fails."""
    if "cellxgene.cziscience.com" not in url:
        return {}
    version_id = os.path.splitext(os.path.basename(urllib.parse.urlparse(url).path))[0]
    api = f"https://api.cellxgene.cziscience.com/curation/v1/dataset_versions/{version_id}"
    try:
        with urllib.request.urlopen(api, timeout=30) as r:
            d = json.load(r)
        return {
            "title": d.get("title", ""),
            "cells": d.get("cell_count", ""),
            "collection_id": d.get("collection_id", ""),
        }
    except Exception:
        return {}


print(f"{len(urls)} file(s) -> {DEST}")
rows, failed = [], []
for i, url in enumerate(urls, 1):
    name = urllib.parse.unquote(os.path.basename(urllib.parse.urlparse(url).path))
    print(f"\n[{i}/{len(urls)}] {name}")
    ok = download(url, os.path.join(DEST, name))
    if not ok:
        failed.append(url)
    info = cellxgene_info(url)
    if info.get("title"):
        print(f"  CELLxGENE: {info['title']} ({info['cells']} cells)")
    rows.append([name, url, "ok" if ok else "FAILED",
                 str(info.get("title", "")), str(info.get("cells", "")), str(info.get("collection_id", ""))])

# manifest.tsv: what each file is and where it came from
with open(os.path.join(DEST, "manifest.tsv"), "w") as f:
    f.write("file\turl\tstatus\ttitle\tcells\tcollection_id\n")
    for r in rows:
        f.write("\t".join(r) + "\n")

print("\nContents of", DEST)
for name in sorted(os.listdir(DEST)):
    p = os.path.join(DEST, name)
    if os.path.isfile(p):
        print(f"{os.path.getsize(p) / 1e6:10.1f} MB  {name}")
if failed:
    print(f"\n{len(failed)} failed - run the same command again to retry:")
    for u in failed:
        print("  ", u)
    sys.exit(1)
