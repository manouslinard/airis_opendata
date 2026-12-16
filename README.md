# Code for downloading public datasets for airis.

Make sure to have installed the files from requirements.txt first:

## Recommended:

Run the commands using temux:

```
tmux new -s gse276945
source /e/data1/airis-data/<your_username_here>/envs/stpbench311/bin/activate
python ~/download_geo.py pf_005 GSE276945
```
The dataset download scripts have the logic: 
python file, folder name and dataset id (as shown above)
