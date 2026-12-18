#!/bin/bash
# run_all_downloads.sh - start all AIRIS public-dataset downloads on the server.
#
#   bash run_all_downloads.sh --user NAME            check everything, then start all jobs
#   bash run_all_downloads.sh --user NAME pf ibd     only these groups (pf sld cvd ckd ibd)
#   bash run_all_downloads.sh --user NAME -y         start without asking first
#   bash run_all_downloads.sh --user NAME status     show what is running / done / failed
#   bash run_all_downloads.sh --user NAME stop       stop the manager and every download session
#
# Options:
#   --user NAME    your folder in /e/data1/airis-data (default: your login name, $USER)
#   --venv PATH    Python environment to use: its folder or its bin/activate file
#                  (default: the environment that is active when you run this)
#
#   MAX_PARALLEL=4 bash run_all_downloads.sh ...   downloads at once (default 6)
#   FORCE=1 bash run_all_downloads.sh ...          also re-run jobs that already finished OK
#
# Each download runs in its own tmux session named dl_<name>. A small session named
# dl-manager starts them, at most MAX_PARALLEL at a time, and starts the next one
# whenever one finishes. Logs: /e/data1/airis-data/<user>/logs/downloads/logs/<name>.log
#
#   tmux attach -t dl_gse276945      watch one download (leave with Ctrl+B then D)
#
# Re-run this file at any time: jobs that finished OK are skipped, the others resume.
# tmux sessions live on ONE login node: come back to the same node to see them.

usage() { sed -n '2,26p' "$SELF" | sed 's/^# \{0,1\}//'; }
SELF=$(readlink -f "$0")
CODE=$(dirname "$SELF")                  # folder with the download_*.py scripts and urls/
AIRIS=${AIRIS:-/e/data1/airis-data}

# ======================================================================= arguments
ME=${USER:-}; VENV_ARG=""; ACTION=start; YES=0; GROUPS_WANTED=()
while [ $# -gt 0 ]; do
  case $1 in
    -u|--user)  [ $# -ge 2 ] || { echo "$1 needs a value"; exit 1; }; ME=$2; shift ;;
    --venv)     [ $# -ge 2 ] || { echo "$1 needs a value"; exit 1; }; VENV_ARG=$2; shift ;;
    -y|--yes)   YES=1 ;;
    status|stop|--manager) ACTION=$1 ;;
    pf|sld|cvd|ckd|ibd)    GROUPS_WANTED+=("$1") ;;
    -h|--help)  usage; exit 0 ;;
    *)          echo "Unknown argument: $1"; echo; usage; exit 1 ;;
  esac
  shift
done
if [ -z "$ME" ]; then echo "Give your airis-data folder name with --user NAME"; exit 1; fi

if [ -n "$VENV_ARG" ]; then
  VENV=$VENV_ARG; [ -d "$VENV" ] && VENV="$VENV/bin/activate"
elif [ -n "${VIRTUAL_ENV:-}" ]; then
  VENV="$VIRTUAL_ENV/bin/activate"
else
  VENV=""
fi

WORK=${WORK:-$AIRIS/$ME/logs/downloads}
LOGDIR=$WORK/logs
STATUS=$WORK/status
JOBDIR=$WORK/jobs

# ======================================================================= job list
JOBS=()                                   # "group|name|command"
job() { JOBS+=("$1|$2|$3"); }

# pf
job pf  gse276945        "python $CODE/download_geo.py pf_005 GSE276945"
job pf  zenodo_12806420  "python $CODE/download_zenodo.py pf_006 12806420"
job pf  nihchestxrays    "python $CODE/download_kaggle.py pf_011 nih-chest-xrays/data"
job pf  covidblues       "python $CODE/download_hugging.py pf_012 jannisborn/COVID-BLUES"
job pf  chestindiana     "python $CODE/download_kaggle.py pf_013 raddar/chest-xrays-indiana-university"
job pf  cellxgene_pf007  "python $CODE/download_urls.py pf_007 $CODE/urls/cellxgene_pf_007.txt"
job pf  cellxgene_pf008  "python $CODE/download_urls.py pf_008 $CODE/urls/cellxgene_pf_008.txt"
job pf  lungmap_pf009    "python $CODE/download_urls.py pf_009 $CODE/urls/lungmap_pf_009.txt"
job pf  lungmap_pf010    "python $CODE/download_urls.py pf_010 $CODE/urls/lungmap_pf_010.txt"

# sld
job sld nafldkaggle      "python $CODE/download_kaggle.py sld_001 utkarshx27/non-alcohol-fatty-liver-disease"
job sld behsof           "python $CODE/download_kaggle.py sld_002 mahendarbyra/behsof-dataset"
job sld gse156059        "python $CODE/download_geo.py sld_003/standard_diet_data GSE156059"
job sld gse192742        "python $CODE/download_geo.py sld_003/deposit_liver_atlas GSE192742"
job sld gse280514        "python $CODE/download_geo.py sld_003/sc_rna_seq GSE280514"
job sld gse280515        "python $CODE/download_geo.py sld_003/visium GSE280515"
job sld gse280652        "python $CODE/download_geo.py sld_003/bulk_rna_seq GSE280652"
job sld openhrf          "python $CODE/download_hf_subset.py sld_004 nvidia/Open-H-RF stanford-murine --force"

# cvd
job cvd imagecas         "python $CODE/download_kaggle.py cvd_005 xiaoweixumedicalai/imagecas"
job cvd cvd_kaggle       "python $CODE/download_kaggle.py cvd_006 jocelyndumlao/cardiovascular-disease-dataset"
job cvd mitdb            "python $CODE/download_physionet.py cvd_007 mitdb 1.0.0"
job cvd mimic_iv_ecg     "python $CODE/download_physionet.py cvd_008 mimic-iv-ecg 1.0"
job cvd ptb_xl           "python $CODE/download_physionet.py cvd_009 ptb-xl 1.0.3"
job cvd caircvd          "python $CODE/download_urls.py cvd_010 $CODE/urls/mendeley_cvd_010.txt"
job cvd cubs             "python $CODE/download_urls.py cvd_011 $CODE/urls/mendeley_cvd_011.txt"
job cvd cvd12_1          "python $CODE/download_urls.py cvd_012/all_images $CODE/urls/heart_atlas_cvd012_allimages.txt"
job cvd cvd12_2          "python $CODE/download_urls.py cvd_012/single_cell_rna_atac $CODE/urls/heart_atlas_cvd012_singlerna.txt"
job cvd cvd12_3          "python $CODE/download_urls.py cvd_012/visium $CODE/urls/heart_atlas_cvd012_visium.txt"
job cvd tue_aaa          "python $CODE/download_hf_subset.py cvd_001 nvidia/Open-H-RF tue-aaa --force"
job cvd tue_carotid      "python $CODE/download_hf_subset.py cvd_002 nvidia/Open-H-RF tue-carotid --force"
job cvd tue_cardiac      "python $CODE/download_hf_subset.py cvd_003 nvidia/Open-H-RF tue-cardiac --force"
job cvd oslo             "python $CODE/download_hf_subset.py cvd_004 nvidia/Open-H-RF oslo --force"
job cvd cvd13_6578047    "python $CODE/download_zenodo.py cvd_013/part1 6578047"
job cvd cvd13_6580069    "python $CODE/download_zenodo.py cvd_013/part2 6580069"
job cvd cvd13_6778620    "python $CODE/download_zenodo.py cvd_013/part3 6778620"

# ckd
job ckd ckd_kaggle1      "python $CODE/download_kaggle.py ckd_005 rabieelkharoua/chronic-kidney-disease-dataset-analysis"
job ckd ckd_kaggle2      "python $CODE/download_kaggle.py ckd_006 zaynebnouiri/renal-data"
job ckd ckd_kaggle3      "python $CODE/download_kaggle.py ckd_007 davidechicco/chronic-kidney-disease-ehrs-abu-dhabi"
job ckd ckd8             "python $CODE/download_urls.py ckd_008 $CODE/urls/ckd_008.txt"
job ckd gse104954        "python $CODE/download_geo.py ckd_001 GSE104954"
job ckd gse287118        "python $CODE/download_geo.py ckd_002 GSE287118"
job ckd gse66494         "python $CODE/download_geo.py ckd_003 GSE66494"
job ckd gse253439        "python $CODE/download_geo.py ckd_004 GSE253439"
job ckd gse211785        "python $CODE/download_geo.py ckd_009 GSE211785"

# ibd
job ibd gse193677        "python $CODE/download_geo.py ibd_001 GSE193677"
job ibd gse325894        "python $CODE/download_geo.py ibd_002 GSE325894"
job ibd gse317366        "python $CODE/download_geo.py ibd_003 GSE317366"
job ibd ibdcolepi        "python $CODE/download_hugging.py ibd_004 andreped/IBDColEpi"
job ibd ibdkaggle        "python $CODE/download_kaggle.py ibd_005 davidechicco/arterial-disease-and-ibd-ehrs-from-france"
job ibd zenodo_13839321  "python $CODE/download_zenodo.py ibd_006 13839321"
job ibd zenodo_7671550   "python $CODE/download_zenodo.py ibd_007 7671550"
job ibd zenodo_14509802  "python $CODE/download_zenodo.py ibd_009 14509802"
job ibd ibdome_3         "python $CODE/download_urls.py ibd_008/transcriptomics_data $CODE/urls/ibdome_ibd_008_ts_data.txt"
job ibd ibdome_5         "python $CODE/download_urls.py ibd_008/transcriptomics_tpm $CODE/urls/ibdome_ibd_008_ts_tpm.txt"
job ibd biad1753         "ebi_mirror $AIRIS/public_datasets/ibd/ibd_008/he_images S-BIAD/753/S-BIAD1753"

# ======================================================================= helpers
# EBI BioStudies folder: FTP if it works here, otherwise (or if FTP breaks) HTTPS.
ebi_mirror() {   # ebi_mirror <dest> <path under biostudies/fire>
  local dest=$1 path=$2 rc n
  local ftp="ftp://ftp.ebi.ac.uk/biostudies/fire/$path/"
  local https="https://ftp.ebi.ac.uk/biostudies/fire/$path/"
  mkdir -p "$dest"
  if curl -s --connect-timeout 15 --max-time 60 "$ftp" > /dev/null; then
    echo "FTP works here -> downloading over FTP"
    if wget -r -np -nH --cut-dirs=4 -c --timeout=60 --tries=3 -P "$dest" "$ftp"; then
      return 0
    fi
    echo "FTP download stopped with an error -> continuing over HTTPS"
  else
    echo "FTP is blocked here -> downloading over HTTPS"
  fi
  wget -r -np -nH --cut-dirs=4 -c --timeout=60 -R "index.html*" -P "$dest" "$https"
  rc=$?
  n=$(find "$dest" -type f ! -name 'index.html*' ! -name 'robots.txt' ! -name '.listing' | wc -l)
  echo "$n data files in $dest"
  if [ "$n" -eq 0 ]; then
    echo "No data files were saved (network error, or the site refused the recursive download). See the messages above."
    return 1
  fi
  return "$rc"
}

session_exists() { tmux has-session -t "=$1" 2>/dev/null; }
running_count()  { tmux ls -F '#S' 2>/dev/null | grep -c '^dl_'; }

job_state() {    # job_state <name> -> running | done | failed:<rc> | not started
  if session_exists "dl_$1"; then echo running
  elif [ -f "$STATUS/$1.exit" ]; then
    local rc; rc=$(cat "$STATUS/$1.exit")
    if [ "$rc" = 0 ]; then echo "done"; else echo "failed:$rc"; fi
  else echo "not started"; fi
}

print_status() {
  local entry g n c st
  for entry in "${JOBS[@]}"; do
    IFS='|' read -r g n c <<< "$entry"
    st=$(job_state "$n")
    case $st in failed:*) st="FAILED (exit ${st#failed:}) - see $LOGDIR/$n.log";; esac
    printf '%-4s %-17s %s\n' "$g" "$n" "$st"
  done
  if session_exists dl-manager; then echo "manager: running"; else echo "manager: not running"; fi
}

write_job() {    # write_job <name> <command>
  local name=$1 cmd=$2 log="$LOGDIR/$1.log"
  {
    echo '#!/bin/bash'
    echo 'set -o pipefail'
    declare -f ebi_mirror
    echo "source '$VENV'"
    echo 'export PYTHONUNBUFFERED=1'
    echo 'cd "$HOME" || exit 1'
    echo "rm -f '$STATUS/$name.exit'"
    echo "echo \"[\$(date '+%F %T')] START $name: $cmd\" | tee -a '$log'"
    echo "{ $cmd ; } 2>&1 | tee -a '$log'"
    echo 'rc=$?'
    echo "echo \$rc > '$STATUS/$name.exit'"
    echo "echo \"[\$(date '+%F %T')] END $name exit=\$rc\" | tee -a '$log'"
  } > "$JOBDIR/$name.sh"
}

# ======================================================================= manager (runs inside tmux)
manager() {
  local name max
  while read -r name; do
    [ -n "$name" ] || continue
    while :; do
      max=$(cat "$WORK/max_parallel" 2>/dev/null || echo 6)
      [ "$(running_count)" -lt "$max" ] && break
      sleep 20
    done
    if session_exists "dl_$name"; then
      echo "$(date '+%F %T') $name is already running, skipped"
      continue
    fi
    tmux new-session -d -s "dl_$name" "bash '$JOBDIR/$name.sh'"
    echo "$(date '+%F %T') started $name"
    sleep 2
  done < "$WORK/queue.txt"
  echo "$(date '+%F %T') all jobs started, waiting for them to finish..."
  while [ "$(running_count)" -gt 0 ]; do sleep 60; done
  echo "$(date '+%F %T') all finished:"
  print_status
  echo "Press Enter to close this window."
  read -r
}

# ======================================================================= main
unset TMUX                     # allow starting sessions from inside another tmux
mkdir -p "$LOGDIR" "$STATUS" "$JOBDIR"

case $ACTION in
  --manager) manager; exit ;;
  status)    print_status; exit ;;
  stop)
    tmux ls -F '#S' 2>/dev/null | grep -E '^dl[-_]' | while read -r s; do
      tmux kill-session -t "=$s" && echo "stopped $s"
    done
    echo "Partial files are kept; run this file again to resume."
    exit ;;
esac

if session_exists dl-manager; then
  echo "The manager is already running. Use '--user $ME status' or '--user $ME stop'."
  exit 1
fi

echo "== Checks"
for t in tmux wget curl python3; do
  command -v "$t" > /dev/null || { echo "MISSING program: $t"; exit 1; }
done
if [ -z "$VENV" ]; then
  echo "No Python environment: activate yours first, or add --venv PATH"; exit 1
fi
[ -f "$VENV" ] || { echo "MISSING environment: $VENV"; exit 1; }
echo "User folder: $AIRIS/$ME    Environment: $VENV"

START=(); SKIPPED=(); kaggle=0
for entry in "${JOBS[@]}"; do
  IFS='|' read -r g n c <<< "$entry"
  if [ ${#GROUPS_WANTED[@]} -gt 0 ] && [[ ! " ${GROUPS_WANTED[*]} " =~ \ $g\  ]]; then continue; fi

  st=$(job_state "$n")
  if [ "$st" = running ]; then SKIPPED+=("$n: already running"); continue; fi
  if [ "$st" = "done" ] && [ "${FORCE:-0}" != 1 ]; then SKIPPED+=("$n: already finished OK"); continue; fi

  reason=""
  for p in $(grep -oE "$CODE/[A-Za-z0-9_./-]+" <<< "$c"); do
    f=${p#"$CODE"/}
    if [ ! -s "$p" ]; then reason="missing file $f"; break; fi
    case $p in
      *.py)
        if [ "$g" != pf ] && grep -q 'public_datasets/pf' "$p"; then
          reason="$f still saves everything into public_datasets/pf (add the prefix rule)"; break
        fi ;;
      *.txt)
        dups=$(tr -d '\r' < "$p" | grep -v '^[[:space:]]*#' | sed 's#[?].*##; s#.*/##' | grep . | sort | uniq -d | head -3 | tr '\n' ' ')
        [ -n "$dups" ] && echo "WARNING $n: same file name more than once in $f: $dups(they would overwrite each other)"
        bad=$(tr -d '\r' < "$p" | grep -v '^[[:space:]]*#' | grep . | grep -vcE '^https?://')
        [ "$bad" -gt 0 ] && echo "WARNING $n: $bad line(s) in $f do not start with http(s)://" ;;
    esac
  done
  if [ -n "$reason" ]; then SKIPPED+=("$n: $reason"); continue; fi
  [[ $c == *download_kaggle.py* ]] && kaggle=1
  START+=("$n|$c")
done

if [ $kaggle = 1 ] && [ ! -s ~/.kaggle/access_token ] && [ ! -s ~/.kaggle/kaggle.json ] && [ -z "${KAGGLE_API_TOKEN:-}" ]; then
  echo "WARNING: no Kaggle token found (~/.kaggle/access_token) - the Kaggle jobs will fail."
fi

echo
if [ ${#SKIPPED[@]} -gt 0 ]; then
  echo "== Skipped (${#SKIPPED[@]})"
  printf '   %s\n' "${SKIPPED[@]}"
  echo
fi
if [ ${#START[@]} -eq 0 ]; then echo "Nothing to start."; exit 0; fi

MAX=${MAX_PARALLEL:-6}
echo "== Will start ${#START[@]} jobs, at most $MAX at a time"
for s in "${START[@]}"; do printf '   %s\n' "${s%%|*}"; done
if [ $YES != 1 ]; then
  read -r -p "Start now? [y/N] " ans
  [[ $ans =~ ^[Yy] ]] || { echo "Nothing started."; exit 0; }
fi

: > "$WORK/queue.txt"
for s in "${START[@]}"; do
  write_job "${s%%|*}" "${s#*|}"
  echo "${s%%|*}" >> "$WORK/queue.txt"
done
echo "$MAX" > "$WORK/max_parallel"

tmux new-session -d -s dl-manager "bash '$SELF' --manager --user '$ME'"
echo
echo "Started. Useful commands:"
echo "   bash $SELF --user $ME status    what is running / done / failed"
echo "   tmux attach -t dl-manager    the manager's own output"
echo "   tmux attach -t dl_<name>     one download (leave with Ctrl+B then D)"
echo "   ls $LOGDIR                   one log per download"
echo "   bash $SELF --user $ME stop      stop everything (partial files are kept)"
echo "This login node: $(hostname) - log in to the same node to see the sessions."
