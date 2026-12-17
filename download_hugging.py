import os, sys
from huggingface_hub import snapshot_download

# ---- settings ----
directory = "pf_012"                       # change to the folder you want
repo_id = "jannisborn/COVID-BLUES"
# ------------------

if len(sys.argv) >= 3:
    directory, repo_id = sys.argv[1], sys.argv[2]
else:
    raise ValueError('Please provide the directory name and dataset id. Example: `python download_hugging.py pf_012 jannisborn/COVID-BLUES`')

BASE_DIR = f"/e/data1/airis-data/public_datasets/{directory.split('/')[0].split('_')[0]}"

DEST = os.path.join(BASE_DIR, directory)
os.makedirs(DEST, exist_ok=True)

path = snapshot_download(repo_id=repo_id, repo_type="dataset", local_dir=DEST)
print("Saved to:", path)

for root, _, files in os.walk(DEST):
    if ".cache" in root:
        continue
    size = sum(os.path.getsize(os.path.join(root, f)) for f in files)
    print(f"{size / 1e6:8.1f} MB  {len(files):5d} files  {os.path.relpath(root, DEST)}")