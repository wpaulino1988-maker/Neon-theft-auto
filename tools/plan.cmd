@echo off
node "%~dp0plan.cjs" %*
exit /b %errorlevel%
