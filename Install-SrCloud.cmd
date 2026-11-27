@echo off
setlocal
title Cloud Star Rail - install
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-SrCloud.ps1" %*
echo.
pause
