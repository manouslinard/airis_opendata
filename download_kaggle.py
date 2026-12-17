import os, sys
import kagglehub

if len(sys.argv) >= 3:
    directory, kaggle_name = sys.argv[1], sys.argv[2]
else:
    raise ValueError(
        "Usage: python download_kaggle.py <folder> <kaggle name>\n"
        "  competition: python download_kaggle.py pf_001 osic-pulmonary-fibrosis-progression\n"
        "  dataset:     python download_kaggle.py pf_007 raddar/chest-xrays-indiana-university"
    )

BASE_DIR = f"/e/data1/airis-data/public_datasets/{directory.split('/')[0].split('_')[0]}"

DEST = os.path.join(BASE_DIR, directory)
os.makedirs(DEST, exist_ok=True)

if "/" in kaggle_name:                      # owner/dataset -> regular dataset
    kind = "dataset"
    download = kagglehub.dataset_download
else:                                       # no owner -> competition
    kind = "competition"
    download = kagglehub.competition_download

try:
    path = download(kaggle_name, output_dir=DEST)
except TypeError:
    raise SystemExit(
        f"Your kagglehub is too old to save {kind}s to a chosen folder. "
        "Run: uv pip install -U kagglehub"
    )
except FileExistsError:
    # kagglehub refuses to write into a non-empty folder. A finished download leaves a
    # ".complete" marker; anything else is an interrupted download, which is restarted.
    if os.path.exists(os.path.join(DEST, ".complete")):
        print("Already downloaded:", DEST)
        path = DEST
    else:
        print("Unfinished download found in", DEST, "- starting it again")
        path = download(kaggle_name, output_dir=DEST, force_download=True)

print(f"Path to {kind} files:", path)
for name in sorted(os.listdir(DEST))[:20]:
    print("  ", name)