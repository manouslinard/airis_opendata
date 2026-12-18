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
#   Zenodo       every file listed in the saved zenodo_<id>_metadata.json exists with the right size
#                (the download script itself also checks MD5); works for runs started by hand too
#   GEO          every supplementary file has the size GEO reports (needs internet); works for runs by hand
#   PhysioNet    SHA256SUMS.txt present; with --sha every file is checked against it
#   EBI BIAD1753 number of .ndpi slides compared with the 1362 in the study
#   URLs, HF     the script checks each file's length and exits with an error if one is
#                incomplete, so a clean finish (exit 0) of the last run in the job log means complete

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

gb()  { awk -v b="$1" 'BEGIN{printf "%.1f GB", b/1e9}'; }
pct() { awk -v a="$1" -v b="$2" 'BEGIN{ if (b>0) printf "%.0f%%", 100*a/b; else printf "?" }'; }

zenodo_state() { # <dir> -> "files_ok files_total bytes_have bytes_expected", from every zenodo_*_metadata.json under dir
  python3 -I - "$1" <<'PY'
import glob, json, os, sys
ok = tot = have = want = 0
for meta in glob.glob(os.path.join(sys.argv[1], "**", "zenodo_*_metadata.json"), recursive=True):
    for f in json.load(open(meta)).get("files", []):
        p = os.path.join(os.path.dirname(meta), f["key"])
        size = os.path.getsize(p) if os.path.exists(p) else 0
        tot += 1; want += f["size"]; have += min(size, f["size"]); ok += size == f["size"]
print(ok, tot, have, want)
PY
}

geo_state() {    # <dir> <GSE id> -> "files_ok files_total bytes_have bytes_expected", sizes as reported by GEO now
  local dir=$1 gse=$2 num stub url f len size ok=0 tot=0 have=0 want=0
  num=${gse#GSE}; stub="GSE${num:0:$(( ${#num} > 3 ? ${#num} - 3 : 0 ))}nnn"
  url="https://ftp.ncbi.nlm.nih.gov/geo/series/$stub/$gse/suppl/"
  for f in $(curl -s --max-time 60 "$url" | grep -oE 'href="[^"?/][^"]*"' | cut -d'"' -f2 | grep -v -e '/$' -e '://'); do
    len=$(curl -sI --max-time 60 "$url$f" | tr -d '\r' | awk 'tolower($1)=="content-length:"{print $2}' | tail -1)
    [ -n "$len" ] || continue
    size=$(stat -c %s "$dir/$f" 2>/dev/null || echo 0)
    tot=$((tot+1)); want=$((want+len)); have=$((have + (size < len ? size : len)))
    [ "$size" = "$len" ] && ok=$((ok+1))
  done
  echo "$ok $tot $have $want"
}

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
      read -r okn totn have want <<< "$(zenodo_state "$dir")"
      if [ "$totn" = 0 ]; then note="no zenodo metadata yet - not started"
      elif [ "$okn" = "$totn" ]; then result=OK; note="all $totn files complete ($(gb "$want"))"
      else note="$okn of $totn files complete, $(gb "$have") of $(gb "$want") ($(pct "$have" "$want"))"; fi ;;
    *download_geo.py*)
      read -r okn totn have want <<< "$(geo_state "$dir" "$(awk '{print $4}' <<< "$cmd")")"
      if [ "$totn" = 0 ]; then
        if [ "$rc" = 0 ]; then result=OK; note="no supplementary files listed on GEO; last run finished OK"
        else note="could not read GEO's file list (no network?) and no finished run in the log"; fi
      elif [ "$okn" = "$totn" ]; then result=OK; note="all $totn GEO files complete ($(gb "$want"))"
      else note="$okn of $totn GEO files complete, $(gb "$have") of $(gb "$want") ($(pct "$have" "$want"))"; fi ;;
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
