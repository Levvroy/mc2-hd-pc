#!/usr/bin/env python3
"""Control the running game from a script, inside WSL.
Needs: pip install python-xlib pillow

  game_window.py "step; step; ..."

  move X Y         move the cursor (window coordinates)
  click X Y        left click
  btn N, unbtn N   press, release a mouse button (1 left, 3 right)
  tap KEY          press and release a key (X11 name, e.g. e, space, Escape)
  down KEY, up KEY
  hold KEYS SEC    hold keys, e.g. "hold wd 1.5"
  turn YAW [PITCH] look in a direction, in radians
  wait SEC
  shot FILE        save a screenshot
  rec PREFIX N     save N screenshots, 12 per second
  state            print pitch, yaw, whether the player is aiming, and health
  quit             close the window

`turn` and `state` read the log, and need --pc-debug. `turn` needs --no-helper,
because with the helper only the real mouse is used. Keys are sent to the game's
window even if another window is active.
"""
import math
import os
import re
import sys
import threading
import time

from PIL import Image
from Xlib import XK, X, display
from Xlib.ext import xtest
from Xlib.protocol import event

LOG = os.environ.get("MC2_LOG") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "run.log")
STATE = re.compile(r"playing (\w+) pitch (\S+) yaw (\S+) aim (\d+) hp (\S+)")
RADIANS_PER_PIXEL = 0.0022

x11 = display.Display()


def find(window):
    try:
        if "touchHLE" in (window.get_wm_name() or "") and window.get_attributes().map_state == X.IsViewable:
            return window
    except Exception:  # windows can disappear while they are being listed
        pass
    for child in window.query_tree().children:
        found = find(child)
        if found:
            return found
    return None


class Game:
    def __init__(self):
        self.window = find(x11.screen().root)
        if not self.window:
            sys.exit("the game's window was not found")
        size = self.window.get_geometry()
        self.width, self.height = size.width, size.height

    def move(self, x, y):
        origin = self.window.translate_coords(x11.screen().root, 0, 0)
        xtest.fake_input(x11, X.MotionNotify, x=int(x) - origin.x, y=int(y) - origin.y)
        x11.sync()

    def button(self, number, down):
        xtest.fake_input(x11, X.ButtonPress if down else X.ButtonRelease, int(number))
        x11.sync()

    def key(self, name, down):
        # XTest sends keys to the active window, which may be another one.
        kind, mask = (event.KeyPress, X.KeyPressMask) if down else (event.KeyRelease, X.KeyReleaseMask)
        self.window.send_event(kind(
            time=int(time.monotonic() * 1000) & 0x7FFFFFFF, root=x11.screen().root, window=self.window,
            same_screen=1, child=X.NONE, root_x=0, root_y=0, event_x=5, event_y=5, state=0,
            detail=x11.keysym_to_keycode(XK.string_to_keysym(name))), event_mask=mask)
        x11.sync()

    def state(self):
        """The next state that is logged, as (playing, pitch, yaw, aiming, health)."""
        with open(LOG, errors="replace") as log:
            log.seek(0, os.SEEK_END)
            for _ in range(100):
                found = STATE.findall(log.read())
                if found:
                    playing, pitch, yaw, aiming, health = found[-1]
                    return playing == "true", float(pitch), float(yaw), aiming == "1", float(health)
                time.sleep(0.05)
        sys.exit("no state in the log, is --pc-debug on?")

    def turn(self, yaw, pitch=None):
        for _ in range(8):
            _, old_pitch, old_yaw, _, _ = self.state()
            dx = ((yaw - old_yaw + math.pi) % (2 * math.pi) - math.pi) / RADIANS_PER_PIXEL
            dy = 0 if pitch is None else (old_pitch - pitch) / RADIANS_PER_PIXEL
            if abs(dx) < 15 and abs(dy) < 70:
                return
            pointer = self.window.query_pointer()
            x, y = pointer.win_x, pointer.win_y
            new_x = min(max(x + dx, 12), self.width - 12)
            new_y = min(max(y + dy, 12), self.height - 12)
            if abs(new_x - x) < 5 and abs(dx) > 15:
                # No room left, so let --pc-edge-speed=700 do the turning.
                self.move(self.width - 2 if dx > 0 else 2, y)
                time.sleep(min(abs(dx) / 700, 1.5))
                self.move(self.width - 60 if dx > 0 else 60, y)
            else:
                self.move(new_x, new_y)
            time.sleep(0.05)

    def grab(self):
        raw = self.window.get_image(0, 0, self.width, self.height, X.ZPixmap, 0xFFFFFFFF)
        return Image.frombytes("RGB", (self.width, self.height), raw.data, "raw", "BGRX")

    def record(self, prefix, count):
        start = time.time()
        for i in range(count):
            self.grab().resize((640, 640 * self.height // self.width)).save("%s%03d.png" % (prefix, i), compress_level=1)
            time.sleep(max(0, start + (i + 1) / 12 - time.time()))

    def quit(self):
        protocols, delete = x11.intern_atom("WM_PROTOCOLS"), x11.intern_atom("WM_DELETE_WINDOW")
        self.window.send_event(event.ClientMessage(
            window=self.window, client_type=protocols, data=(32, [delete, 0, 0, 0, 0])))
        x11.flush()


def run(steps):
    game = Game()
    recordings = []
    for step in filter(None, (s.split() for s in steps.split(";"))):
        name, args = step[0], step[1:]
        if name == "move":
            game.move(*args)
        elif name == "click":
            game.move(*args)
            game.button(1, True)
            time.sleep(0.2)
            game.button(1, False)
        elif name in ("btn", "unbtn"):
            game.button(args[0], name == "btn")
        elif name == "tap":
            game.key(args[0], True)
            time.sleep(0.1)
            game.key(args[0], False)
        elif name in ("down", "up"):
            game.key(args[0], name == "down")
        elif name == "hold":
            for key in args[0]:
                game.key(key, True)
            time.sleep(float(args[1]))
            for key in args[0]:
                game.key(key, False)
        elif name == "turn":
            game.turn(*map(float, args))
        elif name == "wait":
            time.sleep(float(args[0]))
        elif name == "shot":
            game.grab().save(args[0])
        elif name == "rec":
            # A second process, because python-xlib doesn't like threads.
            recordings.append(threading.Thread(target=os.spawnlp, args=(
                os.P_WAIT, sys.executable, sys.executable, os.path.abspath(__file__), "_rec %s %s" % tuple(args))))
            recordings[-1].start()
        elif name == "_rec":
            game.record(args[0], int(args[1]))
        elif name == "state":
            playing, pitch, yaw, aiming, health = game.state()
            print("playing=%d pitch=%.3f yaw=%.3f aiming=%d health=%g" % (playing, pitch, yaw, aiming, health))
        elif name == "quit":
            game.quit()
        else:
            sys.exit("unknown step: " + name)
    for recording in recordings:
        recording.join()


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    run(sys.argv[1])
