#!/usr/bin/env bash
# Run the game with the touchHLE made by build.sh. The log goes to run.log.
#
#   bash run.sh [--windowed[=WIDTHxHEIGHT]] [--no-helper] [touchHLE options]
#
# touchHLE's own options are listed in OPTIONS_HELP.txt in its source folder.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src=${MC2_SRC:-$HOME/touchHLE-src}
exe=$src/target/release/touchHLE
log=$here/run.log

die() { echo "$*" >&2; exit 1; }

display=(--screen-size=auto --fullscreen --scale-hack=2)
use_helper=1
while (($#)); do
  case $1 in
    --windowed)   display=(--screen-size=1366x768) ;;
    --windowed=*) display=("--screen-size=${1#*=}") ;;
    --no-helper)  use_helper= ;;
    *) break ;;
  esac
  shift
done

[ -x "$exe" ] || die "Not built yet. Run: bash build.sh"
[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] || die \
  "No display (WSLg). In PowerShell, run: wsl --update, then wsl --shutdown"

# Copy the game to the Linux disk once, because reading through /mnt/c is slow.
shopt -s nullglob
ipas=("$here"/game/*.ipa)
if ((${#ipas[@]} > 1)); then
  die "There is more than one .ipa in game/. Keep only version 1.2.6."
elif ((${#ipas[@]})); then
  app=$src/touchHLE_apps/$(basename "${ipas[0]}")
  if [ "$(stat -c %s "$app" 2>/dev/null)" != "$(stat -c %s "${ipas[0]}")" ]; then
    echo "Copying the game to WSL..."
    { cp "${ipas[0]}" "$app.part" && mv "$app.part" "$app"; } || die "Copying failed."
  fi
else
  copied=("$src"/touchHLE_apps/*.ipa)
  ((${#copied[@]} == 1)) || die "No game found. See game/README.md."
  app=${copied[0]}
fi

# WSLg can't capture the mouse and has no controller support, so a script on
# the Windows side does both. --pc-edge-speed is the fallback without it.
controls=(--pc-mode --pc-edge-speed=700)
if [ -n "$use_helper" ] && command -v powershell.exe >/dev/null \
    && helper=$(wslpath -w "$here/pc-helper.ps1" 2>/dev/null); then
  controls+=("--pc-helper=$helper")
fi

cd "$src" || exit 1
# Without this, Mesa in WSL falls back to llvmpipe, which renders on the CPU.
export GALLIUM_DRIVER="${GALLIUM_DRIVER:-d3d12}"
sound=1
if command -v python3 >/dev/null && ! python3 "$here/tools/pulse_alive.py"; then
  # Without this, touchHLE waits for the server and then stops.
  sound=
  export ALSOFT_DRIVERS=null
  echo "WSLg's sound server doesn't answer, so there is no sound. This can happen after sleep."
  echo "To restart it, close everything that uses WSL, then in PowerShell: wsl --shutdown"
fi
{ command -v glxinfo >/dev/null && timeout 20 glxinfo -B 2>/dev/null | grep -i 'renderer string'; } > "$log"
echo "The game is running. Close its window to quit."
[ -n "$sound" ] || echo "Sound: off, WSLg's sound server doesn't answer" >> "$log"
"$exe" "$app" "${display[@]}" "${controls[@]}" "$@" 2>> "$log"
code=$?
echo "Exit code: $code" | tee -a "$log"
exit "$code"
