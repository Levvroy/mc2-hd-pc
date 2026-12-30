# Case studies

The method was the same each time: run the game, take the last message or the wrong behaviour, find the code in the binary, and make the smallest change that explains all the evidence. After two failed attempts at the same symptom, stop guessing and measure.

## Startup crash: a missing class

**Symptom.** touchHLE stops because the class `GKSession` doesn't exist.

**Evidence.** `macho_xref.py xref` shows two places that create a session. In both, the disassembly has a check for nil that logs that Bluetooth isn't available, and continues.

**Change.** A `GKSession` whose initializer returns nil. The game's own error handling does the rest.

## A menu that runs but doesn't react

**Symptom.** The title screen animates at 60 FPS. Clicks do nothing.

**Wrong idea.** A run loop problem with `performSelector:afterDelay:`. The game doesn't use that selector.

**Evidence.** Two thread dumps, four seconds apart, both show the main thread waiting for mutex 31, owned by the game thread. The main thread locks it once per frame in `drawView`. The game thread unlocks it and locks it again a few instructions later. touchHLE switches threads only when one blocks or has used up its time, so the main thread never got a chance.

**Change.** `pthread_mutex_unlock` gives other threads a turn if one is waiting for that mutex.

**Later correction.** `pthread_cond_wait` calls the same function and adds itself to the list of waiting threads *after* it. With a switch in between, another thread could signal the condition before anyone was waiting, and the first one would sleep forever. I never saw this happen; it came up in a code review. The function now unlocks without giving up its turn.

## A picture that's cut off on the left

**Symptom.** At 1366x768, the left 342 pixels are missing.

**Evidence.** 342 is 1366 - 1024. The view in the app's nib file has the fixed size of an iPad screen, while the viewport already had the new width.

**Change.** Full-screen views from a nib file get the size of the screen.

## A key that does nothing

**Symptom.** G never throws a grenade. The key arrives, but the event is never sent.

**Evidence.** PC mode only sends an event if its HUD control is active. Each control has a script, and its first instruction is the event it sends. I dumped these from memory (`--pc-debug` still does this). Event 0x14 belongs to the control at `Hud+0x668`. I had used `0x674`, the area for throwing a grenade that's already in the hand.

**Change.** The right control for this event. The same list also corrected the airstrike and the tank rocket.

**A wrong test.** To see a throw earlier in the game, I forced the event in the first level. The game crashed in `Character::TakeGrenade`, because that level has no grenades loaded. This was caused by the test and not by the patch, so the test was removed.

## Mouse look that spins at the edges

**Symptom.** Under WSLg, the camera stops when the cursor reaches the edge of the window. With turning at the edges, it never stops.

**Evidence.** SDL's relative mouse mode has no effect. WSLg doesn't support it, and the issue is still open. `/proc/config.gz` also shows a kernel without `CONFIG_INPUT_JOYSTICK`, so controllers can't work either.

**Change.** Read both on Windows, see [ARCHITECTURE.md](ARCHITECTURE.md#mouse-and-controller-under-wslg). In a test with simulated input, 400 pixels turned the camera by 0.88 radians, exactly 400 x 0.0022, and the same distance back returned it to the start.

## A damage effect that doesn't reach the sides

![Before and after](images/damage-overlay.jpg)

**Symptom.** On a wide screen, the blood effect only covers the middle 1024 pixels.

**First attempt.** `HUDControl::RenderSelf` changes the sprite's scale, so I made it wider. The top and bottom were right, but there were gaps at the sides. `ASprite::PaintModule` shows why: this scale is applied to each piece of the picture around its own centre.

**Second attempt.** The same function has another factor before that, the HUD scale, which multiplies all coordinates from the left edge. With 1366 / 1024, the picture had no gaps but covered only 644 pixels.

**Evidence.** 644 / 1.334 is 483. The sprite is made for a 480 pixel wide screen, the size of an iPhone in 2010.

**Change.** A HUD scale of screen width / 480.

## No sound, and no game

**Symptom.** One day, after the laptop had slept, touchHLE stopped with "Could not open OpenAL device".

**Evidence.** The socket of WSLg's PulseAudio server accepted connections. With only the `pulse` and `null` drivers allowed, the game did start, but waited for about half a minute first. So the server was hanging, not gone.

**First change.** `tools/pulse_alive.py` sends the first message of PulseAudio's protocol and waits two seconds for any answer. If there was none, `run.sh` selected OpenAL's `null` driver, so the game ran without sound.

**What I got wrong.** Later the game was silent although the laptop hadn't slept since WSL started, so sleep isn't the only cause. The check passed in 9 of 9 fresh starts of WSL, so it isn't simply too early either. What makes the server hang is still unknown. Similar hangs are reported in microsoft/wslg issues 1508 and 1546.

**Second change.** `run.sh` checks up to three times. Then it kills the server in WSLg's system distribution, and WSLg starts a new one. If that doesn't help, it asks before starting without sound. This was tested by freezing the server with `SIGSTOP`, not with a real hang. According to issue 1508, some hangs need `wsl --shutdown`.

## Frame drops at 60 FPS

**Symptom.** The frame rate drops during play, although the log said about 60 FPS on average.

**Evidence.** I measured the parts of each frame in the first mission, full screen at 2880x1800. The game itself needed 3 ms. Swapping the buffers took 11 ms, and a backtrace showed it waiting in `XSync`. In a 1366x768 window it took 4 ms. So the cost is in copying the window's pixels, and only 0.7 ms of each frame was left. With six busy processes in the background, the swap took 23 ms and 43% of the frames were late.

**Change.** A second thread shows the frames, see [ARCHITECTURE.md](ARCHITECTURE.md#showing-frames).

| Full screen, six busy processes | Game | Window |
|---|---|---|
| before | about 34 FPS | the same |
| second thread, Intel Arc 140T | 60 FPS | 49 to 51 FPS |
| second thread, NVIDIA RTX 5050 | 60 FPS | 59 to 60 FPS |

**What I got wrong.** The first version sometimes crashed when quitting. `std::process::exit` unloads the OpenGL driver while the second thread may still be drawing. An exit handler now stops the thread first. Before that, 1 of 4 quits under load crashed, and afterwards 0 of 12.

**Still open.** In one of the test runs, before this change, about 10% of the frames took 30 ms longer in the game's part of the frame. It didn't happen again, so the cause is unknown.

## 8 FPS on the display, 60 in the log

**Symptom.** After the change above, the log showed a stable 60 FPS for the game and for its window.

**Evidence.** The log only counts frames up to the X server. I counted the frames that reach the display with Windows' desktop duplication API, while the camera was turning. Full screen, it was 8 per second. The title of the window said `[WARN:COPY MODE]`, and Weston's log said `rdp_allocate_shared_memory: Failed to open` and `use_gfxredir = 0`.

**Cause.** After the distribution restarts, the first file created in WSLg's shared memory always fails, because of [a bug in WSL](https://github.com/microsoft/openvmm/issues/4274). That first file is Weston's test, so it sends all pixels through RDP instead. This happened again whenever WSL had been idle for a while.

**Change.** `run.sh` restarts Weston in that case, unless other Linux windows are open. The second attempt works. Two more limits showed up after that: WSLg's own limit of 60 FPS, and the size of the display.

| Full screen, RTX 5050, 120 Hz display | Frames per second on the display |
|---|---|
| copy mode, 2880x1800 | 8 |
| shared memory | 51 to 56 |
| WSLg at 120 Hz, game at 60 | 47 to 59 |
| WSLg at 120 Hz, game at 120 | 65 |
| the same, display at 1920x1200 | 91 |
| the same, six busy processes | 66 to 79, with pauses of up to 0.2 s |

**What didn't work.** WSLg can let Windows enlarge a smaller window. That kept the display's resolution, but `msrdc.exe` enlarges on the CPU and only reached 36 FPS, for 1440x900 as well as for 1920x1200.

**Is the game's speed right at 120 FPS?** After about 30 seconds of the same scripted input, the player's position, the animations and the tutorial were at the same point as at 60. Fights were not compared.

## The mouse stops turning the camera

**Symptom.** After about 13 minutes of play, the camera didn't react to the mouse anymore. The mouse still worked in menus.

**Evidence.** The log showed no crash, and the helper script was still running. Dying, restarting from the checkpoint, pausing, and another window taking the focus didn't cause it. Menus don't use the helper, so that was the part left.

**Cause.** `pc-helper.ps1` receives mouse movement in an invisible window. The object for it was only in a local variable, so .NET's garbage collector could remove it, which closes the window. The rest of the script went on and kept the cursor locked.

**Check.** In a test version that forces a garbage collection, 0 of 40 movements arrived afterwards. With the object in a static field, all 40 did.

## A HUD that moves twice

**Symptom.** In the third mission, the crosshair is to the right of the centre, and the weapon display is off the screen.

**Wrong idea.** The game's post effects draw to a texture that is 1024 pixels wide, so I expected a cut-off 3D picture. A screenshot showed that the 3D picture was complete.

**Evidence.** At 1228x768, `--pc-debug` showed a control at 512 before the layout and at 716 later. One move is 102 pixels, so it was moved twice.

**Cause.** PC mode forgot the original positions whenever the game wasn't ready for a moment, because the next HUD could be at the same address. But it was often still the same HUD, so its changed positions were taken for original ones.

**Change.** The positions are only forgotten if no control is where PC mode put it. The crosshair stayed at 614 after continuing, restarting the mission, restarting from the checkpoint, and going through the main menu.
