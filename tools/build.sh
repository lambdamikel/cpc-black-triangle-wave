#!/bin/bash
# build.sh -- tables, cover, assemble, AMSDOS headers, disc image dsk/triangle.dsk
set -e
cd "$(dirname "$0")/.."
. tools/config.sh
mkdir -p build dsk
python3 -I tools/mktables.py src/tables.asm
rm -f build/spire.raw
( cd src && "$RASM" spire.asm -ob ../build/spire.raw -s -sz -os ../build/spire.sym 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | grep -v -E '^(Pre-processing|Assembling|Write|$)' || true )
[ -f build/spire.raw ] || { echo "build: assembly failed" >&2; exit 1; }
# cut the zero-filled work areas off the file (init clears them)
WS=$(awk '$2=="WORKSTART"{split($1,a,":"); print a[2]}' build/spire.sym)
python3 -I -c "import sys; d=open('build/spire.raw','rb').read(); open('build/spire.raw','wb').write(d[:int('$WS',16)-0x200])"
python3 -I tools/amsdos.py build/spire.raw TRIANGLE.GAM build/TRIANGLE.GAM 0200 0200
# the loader and its cover picture
python3 -I tools/mkcover.py build/cover.scr src/cover.inc build/cover.png
rm -f build/loader.raw
( cd src && "$RASM" loader.asm -ob ../build/loader.raw 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | grep -v -E '^(Pre-processing|Assembling|Write|$)' || true )
[ -f build/loader.raw ] || { echo "build: loader assembly failed" >&2; exit 1; }
python3 -I tools/amsdos.py build/loader.raw TRIANGLE.BIN build/TRIANGLE.BIN 9000 9000
python3 -I tools/amsdos.py build/cover.scr TRIANGLE.SCR build/TRIANGLE.SCR C000 C000
rm -f build/triangle.dsk
"$IDSK" build/triangle.dsk -n >/dev/null
for f in TRIANGLE.BIN TRIANGLE.SCR TRIANGLE.GAM; do "$IDSK" build/triangle.dsk -i build/$f >/dev/null 2>&1 || { echo "build: iDSK failed on $f" >&2; exit 1; }; done
cp build/triangle.dsk dsk/triangle.dsk
echo "  dsk/triangle.dsk ready"
