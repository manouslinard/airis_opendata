"""Download a GEO series (SOFT metadata + all supplementary files) into AIRIS-DATA.

Usage:
    python download_geo.py                      # uses the settings below
    python download_geo.py pf_003 GSE301181     # override directory and series
"""
import logging
import os
import re
import sys
import tarfile
import time
import urllib.error
import urllib.request

import GEOparse

# ---- settings ----
directory = "pf_003"
geo_name = "GSE301181"
extract = True             # also unpack any .tar supplementary files into DEST/raw
# ------------------

if len(sys.argv) >= 3:
    directory, geo_name = sys.argv[1], sys.argv[2]
else:
    raise ValueError('Please provide the directory name and geo dataset id. Example: `python download_geo.py pf_003 GSE301181`')

BASE_DIR = f"/e/data1/airis-data/public_datasets/{directory.split('/')[0].split('_')[0]}"

logging.getLogger("GEOparse").setLevel(logging.WARNING)   # hide per-sample DEBUG lines

DEST = os.path.join(BASE_DIR, directory)
os.makedirs(DEST, exist_ok=True)
print(f"Series {geo_name} -> {DEST}")


def download(url, path, chunk=1024 * 1024):
    """Resumable download with a one-line progress display. Returns True on success."""
    done = os.path.getsize(path) if os.path.exists(path) else 0
    req = urllib.request.Request(url, headers={"Range": f"bytes={done}-"} if done else {})
    try:
        resp = urllib.request.urlopen(req, timeout=60)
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
    size = os.path.getsize(path)
    if total and size != total:
        print(f"\nIncomplete: {size} of {total} bytes. Run again to resume.")
        return False
    print(f"\rSaved: {path} ({size / 1e6:.1f} MB)" + " " * 20)
    return True


# 1) Metadata + processed data (SOFT file)
gse = GEOparse.get_GEO(geo_name, destdir=DEST)
print(len(gse.gsms), "samples;", list(gse.gpls))
meta = gse.phenotype_data
meta.to_csv(os.path.join(DEST, f"{geo_name}_phenotype.csv"))

# 2) All supplementary files listed in the series' suppl/ folder
num = re.fullmatch(r"GSE(\d+)", geo_name).group(1)
stub = "GSE" + num[:-3] + "nnn"            # GSE47460 -> GSE47nnn, GSE123 -> GSEnnn
suppl_url = f"https://ftp.ncbi.nlm.nih.gov/geo/series/{stub}/{geo_name}/suppl/"

try:
    html = urllib.request.urlopen(suppl_url, timeout=60).read().decode()
except urllib.error.HTTPError as e:
    if e.code != 404:
        raise
    html = ""

files = [h for h in re.findall(r'href="([^"?/][^"]*)"', html)
         if not h.endswith("/") and "://" not in h]

if files:
    print("Supplementary files:", files)
else:
    print("No supplementary files on GEO for", geo_name)

downloaded = [fn for fn in files if download(suppl_url + fn, os.path.join(DEST, fn))]

# 3) Check and optionally unpack tar archives
for fn in downloaded:
    if fn.endswith(".tar"):
        with tarfile.open(os.path.join(DEST, fn)) as t:
            print(fn, "->", len(t.getnames()), "files in tar")
            if extract:
                t.extractall(os.path.join(DEST, "raw"), filter="data")
                print("Extracted to", os.path.join(DEST, "raw"))

# 4) Summary
relations = gse.metadata.get("relation", [])
if any(r.startswith("SRA") for r in relations) or any("BioProject" in r for r in relations):
    print("Note: raw sequencing reads may be in SRA (not downloaded):")
    for r in relations:
        print("   ", r)

print("\nContents of", DEST)
for name in sorted(os.listdir(DEST)):
    p = os.path.join(DEST, name)
    size = f"{os.path.getsize(p) / 1e6:8.1f} MB" if os.path.isfile(p) else "     <dir>  "
    print(f"{size}  {name}")

failed = [fn for fn in files if fn not in downloaded]
if failed:
    sys.exit(f"\nNot downloaded: {failed}. Run the same command again to retry.")
