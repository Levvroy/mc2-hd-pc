# Changelog

Development stages, newest first. There are no releases, because touchHLE has to be built with your own copy of the game at hand.

## 2026-12-29

- **Repository:** patches split by topic, English tools and documentation, smoke test in the real game
- Starts without sound if WSLg's sound server doesn't answer, instead of not starting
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
