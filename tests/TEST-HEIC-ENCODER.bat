@echo off
title Image Wrangler HEIC Encoder Test
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-HEIC-ENCODER.ps1"
echo.
pause
