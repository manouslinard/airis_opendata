import os, sys
import kagglehub

directory = "pf_003"
kaggle_name = 'osic-pulmonary-fibrosis-progression'

if len(sys.argv) >= 3:
    directory, kaggle_name = sys.argv[1], sys.argv[2]
else:
    raise ValueError('Please provide the directory name and kaggle name. Example: `python download_kaggle.py pf_001 osic-pulmonary-fibrosis-progression`')

DEST = f"/e/data1/airis-data/public_datasets/pf/{directory}"
os.makedirs(DEST, exist_ok=True)

path = kagglehub.competition_download(
    kaggle_name,
    output_dir=DEST,
)
print("Path to competition files:", path)