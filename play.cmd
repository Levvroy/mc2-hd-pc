@echo off
rem Starts the game. Options are passed on, for example: play.cmd --windowed
rem Set MC2_DISTRO if you built in a WSL distribution other than your default one.
if defined MC2_DISTRO (
  wsl -d %MC2_DISTRO% --cd "%~dp0." -- bash run.sh %*
) else (
  wsl --cd "%~dp0." -- bash run.sh %*
)
if not "%errorlevel%"=="0" pause
