@echo off
title Nightreign Daybreak Co-op
cd /d "%~dp0"
tasklist /fi "imagename eq nightreign.exe" 2>nul | find /i "nightreign.exe" >nul && (echo Nightreign is already running. Close it first. & pause & exit /b 1)
tasklist /fi "imagename eq steam.exe" 2>nul | find /i "steam.exe" >nul && goto play
echo Starting Steam...
start "" steam://open/main
timeout /t 20 /nobreak >nul
:play
echo Starting Nightreign with Daybreak. You can minimize this window.
"me3\bin\me3.exe" launch --auto-detect -p "%~dp0daybreak-coop.me3"
if not "%errorlevel%"=="0" (echo. & echo The game did not start. Send a photo of this window to whoever set this up. & pause)
