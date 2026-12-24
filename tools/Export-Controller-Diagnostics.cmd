@echo off
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Export-Controller-Diagnostics.ps1"
if errorlevel 1 pause
