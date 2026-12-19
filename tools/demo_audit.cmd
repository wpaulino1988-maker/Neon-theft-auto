@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0demo_audit.ps1" %*
exit /b %errorlevel%
