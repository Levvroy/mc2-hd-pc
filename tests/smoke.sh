#!/usr/bin/env bash
# Start the real game in a window, go through the menus into mission 1, look
# around, walk, open and close the pause menu, and quit. Takes about a minute.
# Screenshots go to tests/shots/.
#
#   bash tests/smoke.sh [--keep]      --keep leaves the game running at the end
#
# Needs a build, the game, and `pip install python-xlib pillow` for $PYTHON.
# The clicks are at fixed positions in the 1366x768 menus. This starts mission 1
# in the current save.
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
log=$here/run.log
shots=$here/tests/shots
python=${PYTHON:-python3}
fail=0

game() { "$python" -B "$here/tools/game_window.py" "$1"; }
check() { if eval "$2"; then echo "ok: $1"; else echo "FAILED: $1"; fail=1; fi; }
wait_for() { for _ in $(seq "$2"); do grep -qE "$1" "$log" && return 0; sleep 0.5; done; return 1; }
value() { sed -E "s/.*$1=([^ ]+).*/\1/" <<< "$state"; }
playing() { state=$(game state 2>/dev/null) && [ "$(value playing)" = 1 ]; }
# For a moment before the first cutscene, the game says it's being played. The
# camera direction is still 0 then.
started() { playing && [ "$(value yaw)" != 0.000 ]; }

pgrep -x touchHLE >/dev/null && { echo "The game is already running."; exit 1; }
mkdir -p "$shots"
cd "$shots" || exit 1
: > "$log"
bash "$here/run.sh" --windowed --no-helper --no-error-popup --print-fps --pc-debug >/dev/null &
runner=$!
sleep 1

check "the game draws frames" 'wait_for "FPS: [1-9]" 50'
check "the GPU is used" '! grep -qi llvmpipe "$log"'
((fail)) && { grep -m1 -A1 panicked "$log"; pkill -x touchHLE; exit 1; }
grep "^Sound: off" "$log"
sleep 3
game "click 683 370; wait 2.5; click 1200 145; wait 1; shot menu.png"
for _ in $(seq 40); do
  grep -q "PC hud" "$log" && break
  game "click 1230 690; wait 0.3"
done
check "a mission loads" 'wait_for "PC hud" 10'
for _ in $(seq 15); do
  started && break
  game "down space; wait 0.2; up space; wait 1"
done
check "cutscenes can be skipped and gameplay starts" started
sleep 1
playing; health=$(value health)
check "the player has health ($health)" '(( ${health%.*} > 0 ))'
yaw=$(value yaw)
game "move 683 384; wait 0.3; move 583 384; wait 0.5"
playing
check "the mouse turns the camera ($yaw to $(value yaw))" '[ "$yaw" != "$(value yaw)" ]'
game "tap Escape; wait 1.5; shot pause.png"
playing
check "Escape pauses" '[ "$(value playing)" = 0 ]'
fps=$(grep -oE "FPS: [0-9.]+" "$log" | tail -1)
echo "last measurement: $fps"

if [ "${1:-}" = --keep ]; then
  echo "The game is still running."
else
  game quit
  wait "$runner"
  code=$?
  check "it quits with exit code 0 (got $code)" '[ "$code" = 0 ]'
fi
check "no panic in the log" '! grep -q panicked "$log"'
exit "$fail"
