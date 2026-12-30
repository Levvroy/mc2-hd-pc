![Modern Combat 2 HD on PC](docs/images/banner.jpg)

# Modern Combat 2 HD on PC

[![Patches: MPL-2.0](https://img.shields.io/badge/patches-MPL--2.0-blue)](LICENSE-MPL-2.0)
[![Scripts: MIT](https://img.shields.io/badge/scripts-MIT-blue)](LICENSE)
![touchHLE v0.3.0](https://img.shields.io/badge/touchHLE-v0.3.0-lightgrey)
![Windows 11 + WSL2](https://img.shields.io/badge/platform-Windows%2011%20%2B%20WSL2-lightgrey)

Patches for the iPhone OS emulator [touchHLE](https://touchhle.org) that make the iPad game *Modern Combat 2: Black Pegasus HD* 1.2.6 start on a PC and play like a PC shooter: keyboard, mouse or controller, widescreen, and no touch controls on the screen. They were made by reverse engineering the compiled game, without its source code.

You need your own copy of the game. There are no game files in this repository and no builds to download. This project is unofficial and has no connection to Gameloft or the touchHLE project.

![Shooting explosive barrels to open a wall](docs/images/gameplay.gif)

## Status

On an NVIDIA RTX 5050 Laptop, the game runs at 120 FPS in full screen, and about 90 of those reach the display (1920x1200, 120 Hz, with the setting from [docs/BUILDING.md](docs/BUILDING.md#more-than-60-fps)). The first mission has been played up to the first fight. **No mission has been finished yet**, and some controls have never been seen working. [docs/TESTING.md](docs/TESTING.md) lists what was checked and what was not.

## Features

- **Direct controls.** Input is written to the variables that the game's own touch controls write to, so there are no simulated swipes. Aiming is one-to-one with the mouse.
- **Widescreen.** The 3D view, the HUD and the full-screen effects follow the shape of the display.
- **Keyboard hints.** 23 tutorial texts now name keys instead of touch controls, for example "Reload your gun by pressing R".
- **Mouse capture and controllers under WSLg**, which supports neither. A small PowerShell script reads both on the Windows side.
- **Fixes in touchHLE** for a crash at startup, a menu that didn't react to touches, and a crash when quitting.

![Original touch HUD and PC mode](docs/images/hud-comparison.jpg)

## Playing

1. Set up WSL2 and put your copy of the game in `game/`, see [docs/BUILDING.md](docs/BUILDING.md).
2. In WSL, run `bash build.sh`.
3. In Windows, start `play.cmd`. Add `--windowed` for a window.

| | Keyboard and mouse | Controller |
|---|---|---|
| Move, look | W A S D, mouse | sticks |
| Fire, aim | left, right button | right, left trigger |
| Reload, switch weapon | R, Q or wheel | X, Y |
| Pick up, use | E | A |
| Crouch | C | B |
| Grenade, melee | G, V | right bumper, right stick |
| Pause | Esc | Start |

The full list is in [docs/CONTROLS.md](docs/CONTROLS.md).

## How it works

touchHLE runs the game's ARM code and replaces the parts of iPhone OS it calls. The patches add a PC mode to it that knows where this one version of the game keeps its controls, camera and HUD.

```mermaid
flowchart LR
  subgraph Windows
    M[Mouse, controller] --> H[pc-helper.ps1]
  end
  subgraph WSL2
    H -->|pipe| W[touchHLE window]
    K[Keyboard] --> W
    W --> P[PC mode]
    P -->|once per frame| G[(Game memory)]
    G --> C[Game code, ARMv6]
    C --> D[OpenGL ES 1.1] --> S[Screen]
  end
```

The game's file is never changed. All changes happen in memory. Code and texts are only replaced if the original is the expected one.

More in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Notes from development

**The menu that ignored touches.** The title screen ran at 60 FPS but didn't react. Two thread dumps, four seconds apart, both showed the main thread waiting for the same mutex. The game thread unlocked it and locked it again at once, and touchHLE only switches threads when one blocks. The fix gives waiting threads a turn after an unlock. A later review found that the same change could make `pthread_cond_wait` miss a signal, so that function now unlocks without giving up its turn.

**The grenade key that did nothing.** Each HUD control has a small script with the event it sends. Dumping those scripts from memory showed that I had tied the throw event to the wrong control, one that only becomes active when a grenade is already in the hand.

**Half a damage effect.** On a wide screen, the blood effect only covered the middle. My first fix scaled each piece of the picture around its own centre and left gaps. The game also has a separate HUD scale that is applied from the left edge, and its sprites turned out to be drawn for a 480 pixel wide screen.

**No sound, and no game.** One day the game stopped starting. WSLg's sound server still accepted connections but never answered. My first fix started the game without sound in that case, and I blamed sleep. Then it happened on a freshly started WSL, and the game was silent because of my own fix. The launcher now restarts the sound server, and asks before it starts the game without sound.

These and other cases are described in [docs/DEBUGGING.md](docs/DEBUGGING.md).

## Limits

- It needs WSL2. The patched source also compiles for Windows, but Smart App Control blocks unsigned programs like that one, so it has not been run there.
- Menus are used with the mouse, not with a controller.
- Keyboard hints exist only for the English game.
- The intro video is skipped, and online features don't work.

## Repository layout

```
patches/       changes to touchHLE v0.3.0, one file per topic
build.sh       gets touchHLE, applies the patches, compiles
play.cmd       starts the game from Windows
run.sh         starts the game from WSL
pc-helper.ps1  mouse capture and controllers, on the Windows side
display-mode.ps1  lower display resolution while the game runs
tools/         binary analysis, data file reader, game automation
tests/         patch check, unit tests, smoke test in the real game
docs/          architecture, build steps, controls, case studies, test results
```

## Credits

*Modern Combat 2: Black Pegasus* was made by Gameloft. touchHLE was made by hikari_no_yume and its contributors. Neither is involved in this project.

## License

The patches are derived from touchHLE and are under the [Mozilla Public License 2.0](LICENSE-MPL-2.0), like touchHLE itself. Everything else is under the [MIT License](LICENSE). See [NOTICE.md](NOTICE.md) for what neither covers.
