@echo off
setlocal
cd /d "%~dp0"
echo Starting Neon Theft Auto Voice NPC Sidecar...
echo Usage: start_voice_sidecar.cmd [--mock]
if exist ".venv\Scripts\python.exe" (
    ".venv\Scripts\python.exe" server.py %*
) else (
    python server.py %*
)
endlocal
