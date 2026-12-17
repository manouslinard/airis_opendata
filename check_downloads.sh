#!/bin/bash
# check_downloads.sh - one line per download job: is the dataset really complete?
#
#   bash check_downloads.sh --user NAME          quick check (sizes, file counts, markers)
#   bash check_downloads.sh --user NAME --sha    also verify PhysioNet SHA256SUMS (slow: reads every file)
#
# Columns:
#   result  OK = completeness confirmed, CHECK = look at the note, MISSING = nothing downloaded
#   job     job name in run_all_downloads.sh
#   folder  dataset folder under public_datasets/
#   size    disk use of the folder
#   files   number of data files (listing pages and caches not counted)
#   note    how completeness was decided
#
# How completeness is decided, per source:
#   Kaggle       kagglehub writes .complete only after a successful download + extraction
#   Zenodo       the log has no MD5 MISMATCH / Problems line and the script finished
#   PhysioNet    SHA256SUMS.txt present; with --sha every file is checked against it
#   EBI BIAD1753 number of .ndpi slides compared with the 1362 in the study
#   GEO, URLs,   the script checks each file's length and exits with an error if one is
#   Hugging Face incomplete, so a clean finish (exit 0) of the last run means complete

SELF=$(readlink -f "$0")
CODE=$(dirname "$SELF")
AIRIS=${AIRIS:-/e/data1/airis-data}
DATA=$AIRIS/public_datasets
ME=${USER:-}; SHA=0
while [ $# -gt 0 ]; do
  case $1 in
    -u|--user) ME=$2; shift ;;
    --sha)     SHA=1 ;;
    -h|--help) sed -n '2,22p' "$SELF" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)         echo "Unknown argument: $1"; exit 1 ;;
  esac
  shift
done
LOGS=$AIRIS/$ME/logs/downloads/logs
STATUS=$AIRIS/$ME/logs/downloads/status

last_exit() {    # exit code of the last finished run in a job's log, or "-" if none
  [ -f "$LOGS/$1.log" ] || { echo "-"; return; }
  grep -oE "END $1 exit=[0-9]+" "$LOGS/$1.log" | tail -1 | sed 's/.*exit=//' | grep . || echo "-"
}

printf '%-7s %-17s %-40s %7s %8s  %s\n' result job folder size files note
grep -E '^job ' "$CODE/run_all_downloads.sh" | while read -r _ group name cmd; do
  cmd=${cmd#\"}; cmd=${cmd%\"}
  case $cmd in
    ebi_mirror*) dir=$(awk '{print $2}' <<< "$cmd"); dir=${dir/\$AIRIS/$AIRIS} ;;
    *)           arg=$(awk '{print $3}' <<< "$cmd"); top=${arg%%/*}; dir=$DATA/${top%%_*}/$arg ;;
  esac
  rel=${dir#"$DATA"/}

  if [ ! -d "$dir" ]; then
    printf '%-7s %-17s %-40s %7s %8s  %s\n' MISSING "$name" "$rel" - 0 "folder does not exist"
    continue
  fi
  size=$(du -sh "$dir" 2>/dev/null | cut -f1)
  files=$(find "$dir" -type f ! -name 'index.html*' ! -name 'robots.txt' ! -name '*.tmp' \
               ! -path '*/.cache/*' ! -name '*.zip' 2>/dev/null | wc -l)
  rc=$(last_exit "$name")
  result=CHECK; note=""

  case $cmd in
    *download_kaggle.py*)
      if [ -e "$dir/.complete" ]; then result=OK; note="kaggle .complete marker present"
      else note="no .complete marker - download not finished"; fi ;;
    *download_zenodo.py*)
      if grep -qE "MISMATCH|Problems with" "$LOGS/$name.log" 2>/dev/null && [ "$rc" != 0 ]; then
        note="MD5 problems in log - rerun"
      elif [ "$rc" = 0 ] || grep -q "^Contents of" "$LOGS/$name.log" 2>/dev/null; then
        n=$(grep -c "MD5 OK" "$LOGS/$name.log"); result=OK; note="finished, $n MD5 OK lines in log"
      else note="never finished (last exit: $rc)"; fi ;;
    *download_physionet.py*)
      if [ -f "$dir/SHA256SUMS.txt" ]; then
        if [ $SHA = 1 ]; then
          bad=$( (cd "$dir" && sha256sum -c --quiet SHA256SUMS.txt 2>&1) | wc -l)
          if [ "$bad" -eq 0 ]; then result=OK; note="all files match SHA256SUMS.txt"
          else note="$bad file(s) missing or wrong vs SHA256SUMS.txt"; fi
        else
          want=$(wc -l < "$dir/SHA256SUMS.txt")
          have=$(awk '{print $2}' "$dir/SHA256SUMS.txt" | (cd "$dir" && while read -r f; do [ -e "$f" ] && echo; done) | wc -l)
          if [ "$have" -eq "$want" ]; then result=OK; note="all $want files in SHA256SUMS.txt exist (use --sha to verify contents)"
          else note="$have of $want files in SHA256SUMS.txt exist"; fi
        fi
      else note="no SHA256SUMS.txt yet - download not finished"; fi ;;
    ebi_mirror*)
      n=$(find "$dir" -name '*.ndpi' | wc -l)
      if [ "$n" -ge 1362 ] && [ "$rc" = 0 ]; then result=OK; note="$n of 1362 slides"
      else note="$n of 1362 slides (last exit: $rc)"; fi ;;
    *)
      if [ "$rc" = 0 ]; then result=OK; note="last run finished without errors"
      elif [ "$rc" = "-" ]; then note="no finished run in the log"
      else note="last run failed (exit $rc) - see $LOGS/$name.log"; fi ;;
  esac
  [ "$files" -eq 0 ] && { result=MISSING; note="folder is empty"; }
  printf '%-7s %-17s %-40s %7s %8s  %s\n' "$result" "$name" "$rel" "$size" "$files" "$note"
done
