@echo off
rem BakeriQ demo launcher. Double-click to start EVERYTHING: Docker stack, Ollama, ngrok tunnel,
rem the Android phone emulator, and a readiness check.
rem
rem   demo.bat                 start everything (default)
rem   demo.bat stop            stop tunnel, containers and emulator (data kept)
rem   demo.bat check           readiness check (sends nothing)
rem   demo.bat reset           replay onboarding: wipe the demo phone's data (asks for YES)
rem   demo.bat phone           send owner alerts to the demo phone's number
rem   demo.bat emulator        just the phone emulator
rem   demo.bat help           list everything
rem   Options for the start: -NoEmulator  -NoBrowser  -Rebuild  -ColdBoot
title BakeriQ demo
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\windows\demo.ps1" %*
echo.
pause
