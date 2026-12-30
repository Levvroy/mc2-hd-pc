# Changelog

Development stages, newest first. There are no releases, because touchHLE has to be built with your own copy of the game at hand.

## 2026-12-30

- Fixed the HUD moving too far to the right, partly off the screen, after a mission started or restarted

## 2026-12-29

- **Repository:** patches split by topic, English tools and documentation, smoke test in the real game
- Frames are shown from a second thread, and an NVIDIA GPU is used if there is one, so the game no longer slows down when the computer is busy
- Fixed the mouse no longer turning the camera after some minutes of play
- Full screen went from 8 to about 90 FPS on the display: WSLg's compositor is restarted when it is in its slow copy mode, the display is set to 1200 lines while the game runs, and the frame limit follows WSLg's refresh rate
- Restarts WSLg's sound server if it doesn't answer, and asks before starting without sound
- Fixed a crash when the game asks a label to shrink its text to fit
- The damage effect covers the whole width of the screen
- **Review:** fixed a possible missed wake-up in `pthread_cond_wait`, a skip touch that could get stuck, keys held during a cutscene being ignored, and a camera that kept turning after Alt+Tab without the helper
- The helper script also starts on computers with the default PowerShell execution policy
- **Helper on the Windows side:** real mouse capture and XInput controllers under WSLg
- Hint texts name keys and mouse buttons
- Grenades, airstrike and tank rockets use the right controls
- **PC mode:** direct movement, camera, and actions; touch controls hidden; HUD laid out for wide screens
- Clean exit (`pthread_exit`, `pthread_cancel`)
- Menu reacts to input (fair mutex)
- Hardware rendering under WSL
- **First start:** stub for `GKSession`
