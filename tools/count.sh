#!/bin/bash
# count.sh outfile NAME... -- count calls of symbols per rendered frame (DRAWCOLS is the frame marker)
H=$(dirname "$(realpath "$0")")
. "$H/config.sh"
SYM=$H/../build/spire.sym
OUTF=$1; shift
M=""
for n in DRAWCOLS "$@"; do a=$(awk -v n="$n" '$2==n{split($1,x,":"); print x[2]}' "$SYM"); M="$M${n,,}=$a,"; done
resolve_pokes "$SYM"
S_MARKS="$M" S_PER=drawcols S_OUT="$OUTF" mame_headless cpc6128 -flop1 "$H/../dsk/triangle.dsk" -autoboot_script "$H/count.lua" >/dev/null 2>&1
cat "$OUTF"
