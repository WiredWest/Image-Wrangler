@echo off
title Test Image Wrangler HEIC Without ImageMagick
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-HEIC-NO-IMAGEMAGICK.ps1"
echo.
pause
