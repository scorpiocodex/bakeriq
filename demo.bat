@echo off
rem BakeriQ demo launcher. Double-click to start EVERYTHING: Docker stack, Ollama, ngrok tunnel,
rem the Android phone emulator, and a readiness check. On a PC that is missing something, it lists
rem what is missing and offers to install it first (see docs\OTHER-PC.md).
rem
rem   demo.bat                 start everything (default)
rem   demo.bat setup           check this PC and install what is missing (-DryRun to just look)
rem   demo.bat pack            on your laptop: bundle everything into portable\ for a USB stick
rem   demo.bat cleanup         on a borrowed PC afterwards: remove your keys, logins and data
rem   demo.bat stop            stop tunnel, containers and emulator (data kept)
rem   demo.bat check           readiness check (sends nothing)
rem   demo.bat reset           replay onboarding: wipe the demo phone's data (asks for YES)
rem   demo.bat phone           send owner alerts to the demo phone's number
rem   demo.bat emulator        just the phone emulator
rem   demo.bat help           list everything
rem   Options for the start: -NoEmulator  -NoBrowser  -Rebuild  -ColdBoot
title BakeriQ demo
setlocal
rem if started from a PowerShell 7 terminal, do not pass its module path on to Windows PowerShell
set "PSModulePath="
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\windows\demo.ps1" %*
echo.
pause
