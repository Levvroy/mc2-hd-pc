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

**Symptom.** After the laptop had slept, touchHLE stopped with "Could not open OpenAL device".

**Evidence.** The socket of WSLg's PulseAudio server accepted connections. With only the `pulse` and `null` drivers allowed, the game did start, but waited for about half a minute first. So the server was hanging, not gone.

**Change.** `tools/pulse_alive.py` sends the first message of PulseAudio's protocol and waits two seconds for any answer. If there is none, `run.sh` selects OpenAL's `null` driver and tells the player how to restart the server.
