# tool locations: set them in the environment or in tools/config.local.sh
# (not in git), else they are taken from the PATH
_cfg_local="$(dirname "${BASH_SOURCE[0]}")/config.local.sh"
[ -f "$_cfg_local" ] && . "$_cfg_local"
: "${CPC_ROMS:=$HOME/.mame/roms}"   # cpc464, cpc6128, cpc_ddi1 romsets
: "${MAME:=mame}"
: "${IDSK:=iDSK}"
: "${RASM:=rasm}"
export CPC_ROMS MAME IDSK RASM
# headless MAME: no window on the user's screen, no sound, as fast as possible
mame_headless() {
  env -u WAYLAND_DISPLAY GDK_BACKEND=x11 timeout 600 xvfb-run -a \
    "$MAME" -rompath "$CPC_ROMS" -video none -sound none -nothrottle -skip_gameinfo "$@"
}
# resolve_pokes SYMFILE: S_POKE "frame:NAME[+off]=value,..." -> "frame:hex=value,..."
resolve_pokes() {
  [ -n "$S_POKE" ] && [ -f "$1" ] || return 0
  local P="" item fr rest name val off a
  for item in ${S_POKE//,/ }; do
    fr=${item%%:*}; rest=${item#*:}; name=${rest%%=*}; val=${rest#*=}
    off=0; case "$name" in *+*) off=${name#*+}; name=${name%%+*};; esac
    a=$(awk -v n="${name^^}" '$2==n{split($1,x,":"); print x[2]}' "$1"); [ -z "$a" ] && a=$name
    P="$P$fr:$(printf %X $((16#$a + off)))=$val,"
  done
  export S_POKE="$P"
}
