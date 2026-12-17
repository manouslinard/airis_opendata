# Code for downloading public datasets for AIRIS

Scripts that download public datasets straight into `/e/data1/airis-data/public_datasets/`
on the JSC server.

## Setup

Install the requirements in your Python environment first:

```
pip install -r requirements.txt
```

Kaggle downloads also need your Kaggle token in `~/.kaggle/access_token`.

## Download scripts

Every script takes a folder name and a dataset id:

```
python download_geo.py pf_005 GSE276945
```

The part of the folder name before the `_` picks the disease folder, so `pf_005` is saved in
`public_datasets/pf/pf_005` and `ckd_001/raw` in `public_datasets/ckd/ckd_001/raw`.

| Script | Source | Dataset id example |
|---|---|---|
| `download_geo.py` | GEO | `GSE276945` |
| `download_zenodo.py` | Zenodo | `12806420` (record number) |
| `download_kaggle.py` | Kaggle datasets and competitions | `raddar/chest-xrays-indiana-university` |
| `download_hugging.py` | Hugging Face (whole dataset) | `jannisborn/COVID-BLUES` |
| `download_hf_subset.py` | Hugging Face (some folders only) | `nvidia/Open-H-RF tue-aaa oslo` |
| `download_physionet.py` | PhysioNet | `mitdb` (version optional) |
| `download_urls.py` | Any direct links (CELLxGENE, LungMAP, ...) | a text file with one URL per line, e.g. `urls/lungmap_pf_009.txt` |

Re-running a script is safe: finished files are skipped and interrupted downloads resume.

## Running one download

Use tmux, so the download keeps going after you disconnect:

```
tmux new -s gse276945
source /e/data1/airis-data/<your_username>/envs/<your_env>/bin/activate
python ~/download_geo.py pf_005 GSE276945
```

Press Ctrl+B, then D, to detach. `tmux attach -t gse276945` brings it back.

## Running everything at once

`run_all_downloads.sh` holds the full list of downloads. It checks that all scripts and URL lists
exist, then starts each download in its own tmux session, 6 at a time.

```
source /e/data1/airis-data/<your_username>/envs/<your_env>/bin/activate
bash run_all_downloads.sh --user <your_username>
```

Useful extras:

```
bash run_all_downloads.sh --user <your_username> status     # running / done / failed for each download
bash run_all_downloads.sh --user <your_username> stop       # stop everything (partial files are kept)
bash run_all_downloads.sh --user <your_username> ckd ibd    # only some disease groups
tmux attach -t dl_gse276945                                 # watch one download
```

- Logs are in `/e/data1/airis-data/<your_username>/logs/downloads/logs/`.
- `MAX_PARALLEL=4 bash run_all_downloads.sh ...` changes how many run at once.
- Running it again skips downloads that finished and resumes the rest.
- tmux sessions only exist on the login node where you started them, so log back in to the same node.
