"""Download only some sub-folders of a (large) Hugging Face dataset into AIRIS-DATA.

Step 1 - list the sub-folders and their sizes (downloads nothing):
    python download_hf_subset.py <folder> nvidia/Open-H-RF

Step 2 - download the ones you pick:
    python download_hf_subset.py <folder> nvidia/Open-H-RF NAME1 NAME2 ...

Add --force to allow a selection larger than 500 GB.
Re-running is safe: finished files are skipped, partial files resume.
"""
import os
import sys

from huggingface_hub import HfApi, snapshot_download

args = [a for a in sys.argv[1:] if not a.startswith("--")]
force = "--force" in sys.argv
if len(args) < 2:
    sys.exit(__doc__)

directory, repo_id, picks = args[0], args[1], args[2:]
BASE_DIR = f"/e/data1/airis-data/public_datasets/{directory.split('/')[0].split('_')[0]}"
DEST = os.path.join(BASE_DIR, directory)

api = HfApi()
tree = list(api.list_repo_tree(repo_id, repo_type="dataset", recursive=False))
folders = sorted(e.path for e in tree if e.__class__.__name__ == "RepoFolder")
top_files = [e.path for e in tree if e.__class__.__name__ == "RepoFile"]


def folder_size(path):
    files = [e for e in api.list_repo_tree(repo_id, path_in_repo=path, repo_type="dataset", recursive=True)
             if e.__class__.__name__ == "RepoFile"]
    return len(files), sum(e.size for e in files)


if not picks:
    print(f"{repo_id}: {len(folders)} folders. Measuring sizes (can take a minute)...\n")
    total = 0
    for fo in folders:
        n, size = folder_size(fo)
        total += size
        print(f"{size / 1e9:10.1f} GB  {n:6d} files  {fo}")
    print(f"\n{total / 1e12:.2f} TB in total. Top-level files: {top_files}")
    print("Pick folders and run again with their names after the repo id.")
    sys.exit(0)

missing = [p for p in picks if p not in folders]
if missing:
    sys.exit(f"Not a folder in the repo: {missing}\nAvailable: {folders}")

sizes = {p: folder_size(p) for p in picks}
total = sum(s for _, s in sizes.values())
for p, (n, s) in sizes.items():
    print(f"{s / 1e9:10.1f} GB  {n:6d} files  {p}")
print(f"Selected: {total / 1e9:.1f} GB -> {DEST}")
if total > 500e9 and not force:
    sys.exit("Over 500 GB. Check free space (df -h /e/data1/airis-data), then add --force.")

os.makedirs(DEST, exist_ok=True)
path = snapshot_download(
    repo_id=repo_id,
    repo_type="dataset",
    local_dir=DEST,
    allow_patterns=[f"{p}/*" for p in picks] + ["README.md", "*.md"],
    max_workers=4,
)
print("Done:", path)
