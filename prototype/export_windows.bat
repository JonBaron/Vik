@echo off
REM Export Vik to Vik.exe (run from prototype folder or repo root).
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0export_windows.ps1"
pause
