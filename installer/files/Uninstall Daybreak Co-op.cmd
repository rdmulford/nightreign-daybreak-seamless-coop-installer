@echo off
title Uninstall Nightreign Daybreak Co-op
cd /d "%TEMP%"
set "COOPDIR=%~dp0."
echo This removes the Daybreak co-op mods. Your saves and normal Nightreign stay as they are.
choice /m "Remove Daybreak Co-op"
if errorlevel 2 exit /b
copy /y "%~dp0Setup.ps1" "%TEMP%\daybreak-coop-uninstall.ps1" >nul
powershell -NoProfile -ExecutionPolicy Bypass -Command "try { . (Join-Path $env:TEMP 'daybreak-coop-uninstall.ps1'); Uninstall-Setup $env:COOPDIR; 'Done.' } catch { Write-Host $_ -ForegroundColor Red }" & pause & exit
