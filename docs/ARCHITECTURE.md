# Architecture

## Why touchHLE

| Option | Result |
|---|---|
| Android version of the game | the copy I had doesn't include the engine, so there was nothing to run |
| New engine (Unity) with the original data | the data files can be read, but the gameplay code would have to be rewritten |
| Static recompilation to a Windows program | the iPhone OS functions would still have to be replaced, and the result would be another unsigned program |
| **touchHLE** | already runs the ARM code and replaces most of iPhone OS; what was missing was small and could be found one crash at a time |

The game is a good fit. It's a 2010 iPad app (iOS 3.2, ARMv6, 32-bit) loaded at a fixed address. Its engine, Glitch, has an OpenGL ES 2.0 and an ES 1.1 driver. touchHLE only supports ES 1.1, and the game falls back to it by itself.

## Patches

| Patch | Change |
|---|---|
| `0001-add-gksession-stub` | `GKSession` returns nil, which the game takes as "no Bluetooth" |
| `0002-fair-mutex-unlock` | threads waiting for a mutex get a turn when it's unlocked |
| `0003-add-pthread-exit-and-cancel` | functions the game calls when it quits |
| `0004-add-pc-mode` | everything about controls, HUD, screen size, and showing frames |

All except `0004` are general fixes. No two patches change the same file, so `patches/apply.sh` can handle them as one, and can take out an older version before applying a new one.

## PC mode

The code is in `src/mc2.rs`, which `0004` adds. `patch()` runs once after the game is loaded. It checks the app's identifier and the instructions it is about to replace, and if anything is different, PC mode stays off. `update()` runs before each frame is shown, on the thread that runs the game loop, so it doesn't race with the game.

**Movement.** `Hud::UpdateMovementControls` reads the on-screen stick. The patched instructions read two floats of ours instead. The game's own dead zones, speeds and animations still apply.

**Camera.** Mouse movement is added to the two values that the game's swipe code writes to, at 0.0022 radians per pixel. The game multiplies them by 0.13 and clears them each frame.

**Actions.** The HUD has an array with one byte per event, such as fire or reload. Touch buttons set these bytes. PC mode sets them too, but only while the button that normally sends the event is active. That way the game's rules still apply: a tutorial that hasn't enabled crouching yet can't be skipped with a key.

**Aiming** is a toggle in the game and a held button on a PC. PC mode asks the game's own `Character::IsInIronSight` for the state and presses the toggle when it's not the wanted one.

**HUD.** It's a tree of controls with positions for a 1024 pixel wide screen. Each control is moved so that it keeps its distance to the nearest edge or to the centre. Controls whose position the game changes itself, like names above characters, are left alone. Full-screen effects are stretched with the sprite's own HUD scale.

**Texts.** The file with the English texts is changed in memory when the game opens it. It has a table with the position of every text, so nothing may move. A new text can't be longer than the old one, and the rest is filled with zeroes. The checksum of the file is checked first.

## Showing frames

WSLg has no direct path from the GPU to the screen. Mesa copies each frame to system RAM and waits until the X server has it. For a 2880x1800 window this took about 11 ms of the 16.7 ms that a frame has at 60 FPS, and much longer when the CPU was busy. The game was stopped during that time.

With `--present-thread`, the game's thread copies its frame to a texture and continues. A second thread (`src/gles/present_thread.rs`) with its own OpenGL context draws that texture on the window. There are three textures. If the window can't keep up, the waiting frame is replaced by the newer one, so frames are skipped but the game keeps its speed.

`run.sh` turns this on. It also selects an NVIDIA GPU if WSL has one, which made the copy faster on the test laptop. `--gpu=intel` selects another one.

The frame then goes from the X server to Weston, and through shared memory to `msrdc.exe`, which draws it on Windows. Before the game starts, `run.sh` restarts Weston if that shared memory isn't used, and `display-mode.ps1` lowers the display's resolution, see [DEBUGGING.md](DEBUGGING.md#8-fps-on-the-display-60-in-the-log).

## Mouse and controller under WSLg

WSLg shows Linux windows through a remote desktop connection. It has no relative mouse mode ([microsoft/wslg#376](https://github.com/microsoft/wslg/issues/376)), and WSL's kernel is built without joystick support. A shooter needs both.

touchHLE therefore starts `powershell.exe` with `pc-helper.ps1`, and they talk through standard input and output:

| Direction | Line | Meaning |
|---|---|---|
| to the game | `r` | ready |
| | `m dx dy` | mouse movement |
| | `p buttons lx ly rx ry lt rt` | controller state |
| to the helper | `1`, `0` | capture or release the mouse |

The helper reads raw mouse input and XInput, but only while the game's window is active and the game asks for it. When the game ends, the pipe closes and the helper ends too. If it can't start or stops, the game goes back to normal mouse events and turns when the cursor is at the edge of the window.

It's a script and not a program because Smart App Control blocks unsigned programs, and turning that off was not an option.

## Data files

`tools/obfs.py` reads them. Files are stored under a number, which is the Fletcher-32 checksum of the original path. Files ending in `.obfs` are packed with raw LZMA after an 8-byte size. The contents are weapon values, object placement, and state machines for levels and enemies. PC mode doesn't need any of this, but it helped to understand the game.
