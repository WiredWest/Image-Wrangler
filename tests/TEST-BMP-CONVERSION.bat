@echo off
title Test Image Wrangler BMP Conversion
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-BMP-CONVERSION.ps1"
echo.
pause
