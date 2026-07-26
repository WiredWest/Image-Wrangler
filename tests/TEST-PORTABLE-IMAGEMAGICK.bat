@echo off
title Test Image Wrangler Portable ImageMagick
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-PORTABLE-IMAGEMAGICK.ps1"
echo.
pause
