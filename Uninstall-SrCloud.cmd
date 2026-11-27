@echo off
setlocal
title Cloud Star Rail - uninstall
echo This removes the desktop/Start Menu shortcuts, the GPU preference,
echo and (unless you keep it) the saved login profile.
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Uninstall-SrCloud.ps1" -NoPause %*
echo.
pause
