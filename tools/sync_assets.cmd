@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0sync_assets.ps1" %*
exit /b %ERRORLEVEL%
