#!/bin/bash
# prof.sh outfile -- profile the render stages (S_KEYS etc. passed through)
H=$(dirname "$(realpath "$0")")
. "$H/config.sh"
SYM=$H/../build/spire.sym
a() { awk -v n="$1" '$2==n{split($1,x,":"); print x[2]}' "$SYM"; }
R=$((16#$(a PREP)))
M="tick=$(a TICK),setup=$(printf %X $R),clear=$(printf %X $((R+3))),scan=$(printf %X $((R+6))),zfill=$(a ZFILL),wait=$(a MAINLOOP.WF),cols=$(a DRAWCOLS),tri=$(a TRIDRAW),odraw=$(a ODRAW),hud=$(a HUD_FRAME),loop=$(a MAINLOOP)"
resolve_pokes "$SYM"
S_MARKS="$M" S_OUT="$1" mame_headless cpc6128 -flop1 "$H/../dsk/triangle.dsk" -autoboot_script "$H/prof.lua" >/dev/null 2>&1
cat "$1"
