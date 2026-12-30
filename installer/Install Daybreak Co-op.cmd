@echo off
title Nightreign Daybreak Co-op setup
echo Opening setup...
if not exist "%~dp0Install.ps1" (echo Unzip the whole folder first: right-click the zip and choose Extract All. & pause & exit /b 1)
powershell -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0Install.ps1" %*
if not "%errorlevel%"=="0" (echo. & echo Setup could not start. Send a photo of this window to whoever sent you the installer. & pause)
