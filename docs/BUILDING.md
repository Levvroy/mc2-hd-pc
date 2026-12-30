# Building

## You need

- Windows 11 with WSL2 and Ubuntu 24.04, the only version this was built on. In PowerShell: `wsl --install -d Ubuntu-24.04`. If it isn't your default distribution, also run `setx MC2_DISTRO Ubuntu-24.04`
- About 10 GB of free disk space
- Your own copy of the game: *Modern Combat 2: Black Pegasus HD* for **iPad**, version **1.2.6**, as an unencrypted `.ipa`

Other versions have not been tried. PC mode turns itself off if the code it checks is different.

## Steps

1. **Get this repository** with `git clone`, into a folder on a Windows drive. Files from a downloaded ZIP are marked as coming from the internet, and Windows then refuses to run `pc-helper.ps1`. If you did download a ZIP, run `Unblock-File pc-helper.ps1` in PowerShell.

2. **Add the game.** Put the `.ipa` in `game/`. Git ignores it.

3. **Build**, in WSL, from this folder:

   ```bash
   bash build.sh
   ```

   This installs Ubuntu packages (it asks for your password), Rust if it's missing, and touchHLE v0.3.0 in `~/touchHLE-src`. It then applies the patches and compiles. You can run it again at any time, also after the patches have changed.

4. **Play.** Start `play.cmd` in Windows. The first start copies the game into WSL, because reading it through `/mnt/c` is slow.

## Options

`play.cmd` and `run.sh` take the same options:

| Option | Effect |
|---|---|
| `--windowed`, `--windowed=1228x768` | a window instead of the full screen; the height has to be 768, because the HUD is only laid out for other widths |
| `--native` | keep the display's resolution in full screen; above 1200 lines the picture is sharper but less smooth, and the frame rate is limited to 60 |
| `--no-helper` | don't start `pc-helper.ps1`; turn at the edges of the window |
| `--gpu=intel` | use the GPU with this in its name; the default is NVIDIA if there is one |
| `--pc-sensitivity=1.5` | mouse sensitivity |
| `--print-fps` | write the frame rate to `run.log` |
| anything else | passed to touchHLE, see `OPTIONS_HELP.txt` in `~/touchHLE-src` |

The first three have to come before the others. `MC2_SRC` changes the source folder. `MC2_DISTRO` selects a WSL distribution for `play.cmd`.

## More than 60 FPS

WSLg passes at most 60 frames per second to Windows by default. For a faster display, create the file `.wslgconfig` in your Windows user folder (`%USERPROFILE%`), with your display's refresh rate:

```ini
[system-distro-env]
WESTON_RDP_MONITOR_REFRESH_RATE=120
```

Then run `wsl --shutdown`, which stops everything that runs in WSL. `run.sh` reads the rate that is in use and limits the game to it, up to 120. [WSLg's wiki](https://github.com/microsoft/wslg/wiki/Controlling-WSLg-frame-rate) names another folder, but WSLg 1.0.71 ignored the file there.

## Problems

| Symptom | Cause and solution |
|---|---|
| "WSLg's sound server doesn't answer" | This can happen after sleep. Close everything that uses WSL and run `wsl --shutdown`. |
| Very slow | See the first line of `run.log`. `llvmpipe` means that the CPU does the rendering. Update the graphics driver and run `wsl --update`. |
| Frame drops | Close programs that keep the CPU busy, or try `--windowed`. Fewer pixels have to be copied then. |
| The mouse isn't captured | `run.log` should contain "PC helper is ready". If not, see step 1. |
| No window | Run `wsl --update`, then `wsl --shutdown`. |

## Native Windows

The patched source has also been compiled for Windows, following touchHLE's own build instructions. It has not been run, because Smart App Control blocks unsigned programs and was left on. The mouse is captured without a helper script there.

## Tools for analysis

```bash
sudo apt install python3-venv
python3 -m venv ~/mc2-venv
~/mc2-venv/bin/pip install -r requirements.txt
~/mc2-venv/bin/python tools/macho_xref.py      # prints its help
```
