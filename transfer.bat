@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\make_exchange.ps1"
if errorlevel 1 (
  echo Transfer failed. Close QEMU before rebuilding fat12.img.
  pause
  exit /b 1
)
pause
