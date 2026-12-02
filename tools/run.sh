#!/bin/bash
# run.sh outdir [machine] -- boot dsk/triangle.dsk headless with tools/run.lua (S_* env passed through)
H=$(dirname "$(realpath "$0")")
. "$H/config.sh"
OUT=$(realpath -m "$1"); M=${2:-cpc6128}
rm -rf "$OUT"; mkdir -p "$OUT"
EXP="-flop1"; [ "$M" = cpc464 ] && EXP="-exp ddi1 -flop"
SYM=$H/../build/spire.sym
if [ -z "$S_STAT" ] && [ -f "$SYM" ]; then
  fa=$(awk '$2=="FRAMES"{split($1,a,":"); print a[2]}' "$SYM"); na=$(awk '$2=="NRENDER"{split($1,a,":"); print a[2]}' "$SYM")
  export S_STAT="$fa,$na,${S_FROM:-450}"
fi
resolve_pokes "$SYM"
S_SHOTS="$OUT" mame_headless $M $EXP "$H/../dsk/triangle.dsk" -snapshot_directory "$OUT" \
  -autoboot_script "$H/run.lua" > "$OUT/mame.log" 2>&1
ls "$OUT" | grep -c png; cat "$OUT/stat.txt" 2>/dev/null
