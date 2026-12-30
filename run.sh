#!/usr/bin/env bash
# Run the game with the touchHLE made by build.sh. The log goes to run.log.
#
#   bash run.sh [--windowed[=WIDTHxHEIGHT]] [--native] [--no-helper] [--gpu=NAME] [touchHLE options]
#
# In fullscreen, the display is set to at most 1200 lines while the game runs,
# because WSLg is too slow for more. --native keeps the resolution.
# touchHLE's own options are listed in OPTIONS_HELP.txt in its source folder.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src=${MC2_SRC:-$HOME/touchHLE-src}
exe=$src/target/release/touchHLE
log=$here/run.log

die() { echo "$*" >&2; exit 1; }

display=(--screen-size=auto --fullscreen --scale-hack=2)
use_helper=1
lower_display=1
while (($#)); do
  case $1 in
    --windowed)   display=(--screen-size=1366x768); lower_display= ;;
    --windowed=*) display=("--screen-size=${1#*=}"); lower_display= ;;
    --native)     lower_display= ;;
    --no-helper)  use_helper= ;;
    --gpu=*)      export MESA_D3D12_DEFAULT_ADAPTER_NAME=${1#*=} ;;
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
controls=(--pc-mode --pc-edge-speed=700 --present-thread)
if [ -n "$use_helper" ] && command -v powershell.exe >/dev/null \
    && helper=$(wslpath -w "$here/pc-helper.ps1" 2>/dev/null); then
  controls+=("--pc-helper=$helper")
fi

cd "$src" || exit 1
# Without this, Mesa in WSL falls back to llvmpipe, which renders on the CPU.
export GALLIUM_DRIVER="${GALLIUM_DRIVER:-d3d12}"
# WSLg copies every frame through system RAM. On a laptop with both, an NVIDIA
# GPU was faster at that than the integrated one. Mesa picks the default GPU if
# there is none with this name.
if [ -e /usr/lib/wsl/lib/nvidia-smi ]; then
  export MESA_D3D12_DEFAULT_ADAPTER_NAME="${MESA_D3D12_DEFAULT_ADAPTER_NAME:-NVIDIA}"
fi

# WSLg shows windows through memory shared with Windows. A bug in WSL often breaks
# that when the distribution starts again (github.com/microsoft/openvmm/issues/4274).
# WSLg then sends every frame through RDP: 8 FPS were visible in fullscreen, while
# the game ran at 60. Only the first attempt fails, so restarting Weston, WSLg's
# compositor, fixes it. WSLg starts a new one by itself.
weston_log=/mnt/wslg/weston.log
display_is_slow() {
  [ "$(grep -o 'use_gfxredir = [01]' "$weston_log" 2>/dev/null | tail -n 1)" = "use_gfxredir = 0" ]
}
# Restarting Weston closes every Linux window. One connection is WSLg's own.
other_windows() {
  command -v ss >/dev/null || return 1
  (($(ss -xH state connected | grep -cE '/(X11-unix/X|wayland-)[0-9]+ ') > 1))
}
windows_connections() { grep -c 'NEW width:[1-9]' "$weston_log"; }
restart_display() {
  command -v wsl.exe >/dev/null && [ -n "${WSL_DISTRO_NAME:-}" ] || return 1
  local before
  before=$(windows_connections)
  timeout 15 wsl.exe -d "$WSL_DISTRO_NAME" --system -u root -- \
    pkill -x weston </dev/null >/dev/null 2>&1 || return 1
  for _ in {1..40}; do
    sleep 0.25
    (($(windows_connections) > before)) && return 0
  done
  return 1
}
# The script keeps the lower resolution until its input is closed, which also
# happens when this script stops for any reason.
display_size=
if [ -n "$lower_display" ] && command -v powershell.exe >/dev/null \
    && script=$(wslpath -w "$here/display-mode.ps1" 2>/dev/null); then
  coproc display_mode { powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$script" 2>/dev/null; }
  read -r -t 15 display_size <&"${display_mode[0]}"
  display_size=${display_size%$'\r'}
fi

display_note=
if display_is_slow; then
  if other_windows; then
    display_note="Display: slow (WSLg's copy mode), not restarted because of other Linux windows"
    echo "WSLg is in its slow mode, so the game will stutter. To fix that, close all other"
    echo "Linux windows and start the game again."
  else
    echo "WSLg is in its slow mode. Restarting its display..."
    if restart_display && ! display_is_slow; then
      display_note="Display: fast, after restarting WSLg's compositor"
    else
      display_note="Display: slow (WSLg's copy mode), restarting it didn't help"
      echo "That didn't help, so the game will stutter. To fix that, close everything that"
      echo "uses WSL (also Docker), run this in PowerShell, and try again: wsl --shutdown"
    fi
  fi
fi

# Wait until WSLg knows the new resolution, because the game asks for it once.
if [[ $display_size == *x* ]]; then
  for _ in {1..20}; do
    [[ $(grep 'NEW width:[1-9]' "$weston_log" | tail -n 1) == *"width:${display_size%x*}, height:${display_size#*x},"* ]] && break
    sleep 0.25
  done
fi

# More frames than WSLg passes on to Windows (60 per second by default, see
# docs/DEBUGGING.md) would only cost power. The game's speed doesn't change.
fps_limit=$(grep -o 'refresh_rate: [0-9]*' "$weston_log" 2>/dev/null | tail -n 1 | grep -o '[0-9]*$')
fps_limit=$((${fps_limit:-60000} / 1000))
((fps_limit > 120)) && fps_limit=120
# A large window can't be shown that often, and frames are more even with 60.
if [[ " ${display[*]} " == *" --fullscreen "* && $display_size != *x* ]]; then
  height=$(grep -o 'NEW width:[1-9][0-9]*, height:[0-9]*' "$weston_log" 2>/dev/null | tail -n 1 | grep -o '[0-9]*$')
  ((${height:-0} > 1200)) && fps_limit=60
fi
controls+=("--fps-limit=$fps_limit")

sound_works() {
  command -v python3 >/dev/null || return 0  # can't check
  for _ in 1 2 3; do
    python3 "$here/tools/pulse_alive.py" && return 0
    sleep 0.5
  done
  return 1
}
# WSLg's sound server sometimes hangs. It runs in WSLg's own system distribution
# and ignores a normal kill then. WSLg starts a new one by itself.
restart_sound() {
  command -v wsl.exe >/dev/null && [ -n "${WSL_DISTRO_NAME:-}" ] || return 1
  timeout 15 wsl.exe -d "$WSL_DISTRO_NAME" --system -u root -- \
    pkill -KILL -x pulseaudio </dev/null >/dev/null 2>&1
}
sound_note=
if ! sound_works; then
  echo "WSLg's sound server doesn't answer. Restarting it..."
  if restart_sound && sound_works; then
    echo "The sound server works again."
    sound_note="Sound: on, after restarting WSLg's sound server"
  else
    echo "That didn't help. To get sound, close everything that uses WSL (also Docker),"
    echo "run this in PowerShell, and start the game again: wsl --shutdown"
    if [ -t 0 ]; then
      read -rp "Play without sound this time? [y/N] " answer
      [[ $answer == [yY]* ]] || exit 1
    fi
    # Without this, touchHLE waits for the server and then stops.
    export ALSOFT_DRIVERS=null
    sound_note="Sound: off, WSLg's sound server doesn't answer"
  fi
fi
{ command -v glxinfo >/dev/null && timeout 20 glxinfo -B 2>/dev/null | grep -i 'renderer string'; } > "$log"
echo "The game is running. Close its window to quit."
[ -z "$display_note" ] || echo "$display_note" >> "$log"
[ -z "$sound_note" ] || echo "$sound_note" >> "$log"
"$exe" "$app" "${display[@]}" "${controls[@]}" "$@" 2>> "$log"
code=$?
echo "Exit code: $code" | tee -a "$log"
exit "$code"
