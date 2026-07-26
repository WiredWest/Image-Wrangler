@echo off
title Test Image Wrangler Windows HEIC Encoder
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-WINDOWS-HEIC.ps1"
echo.
pause
