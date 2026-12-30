# Testing

| Command (in WSL) | What it checks |
|---|---|
| `bash tests/check-patches.sh` | the patches apply to an unmodified touchHLE v0.3.0, applying them twice does nothing, and a changed patch replaces the old one |
| `python3 -m unittest discover tests` | checksum, unpacking, and index of the data file reader, without the game |
| `PYTHON=~/mc2-venv/bin/python bash tests/smoke.sh` | the real game: start, menus, mission 1, health, mouse look, pause, and a clean exit |

The smoke test needs the packages in `requirements.txt` and takes about 50 seconds. It clicks at fixed positions in the menus and starts mission 1 in the current save.

GitHub Actions runs the first two. The third needs the game, so it can only run on your own computer.

## Environment

Windows 11, WSL2 with Ubuntu 24.04, Intel Arc 140T and NVIDIA RTX 5050 Laptop (Mesa `d3d12`), 2880x1800. All results are from 2026-12-29.

## Works

| Area | Result |
|---|---|
| Automated smoke test | 9 of 9 checks |
| Frame rate | 120 FPS in the game; about 90 on the display in full screen at 1920x1200, and 107 in a 1366x768 window, measured on Windows (RTX 5050, WSLg at 120 Hz). Only measured in the first room of mission 1 |
| Start to gameplay | title, menus, briefing, cutscenes, and gameplay of mission 1 |
| Mission 1 | tutorial, first weapon, shooting the explosive barrels, wall opens, first enemies appear |
| Health | enemy fire does damage, health comes back, dying shows the "Mission Failed" screen, and restarting works |
| Movement, look, fire, aim, reload, pick up, crouch, pause | seen on screen with simulated input |
| Hint texts | seen on screen: look, crouch, pick up, reload, and fire; also the corrected typo in the compass hint |
| Helper: mouse | 20 of 20 movements of one pixel were read; 400 pixels turn the camera by 0.88 radians, and back again |
| Helper: controller | right stick and Start, with made-up controller data |
| Sound | measured at the Windows output while the game runs |
| Save | CONTINUE appears in the menu after a restart |
| Quit | exit code 0, no helper process left |

"Simulated input" means events sent by `tools/game_window.py`.

## Not tested

- finishing a mission, and everything after the first fight
- checkpoints in the middle of a mission
- defeating an enemy: shots were fired, but none was confirmed as a hit
- grenades, airstrike, tank, melee, and switching weapons; the keys reach the game's functions for grenades, but no throw has been seen
- a physical controller
- the helper with a real mouse in the hands of a player
- 18 of the 23 replaced hint texts
- how the sound actually sounds, for example crackling or delay
- the program compiled for Windows
- other computers, graphics cards, and WSL distributions

## Known problems

- Menus don't work with a controller.
- The intro video is skipped, because touchHLE can't play videos.
- `pthread_cancel` doesn't stop the thread. The game only seems to use it when quitting.
- Online features, the shop, and Facebook use many classes that touchHLE doesn't have, so avoid those menus.
