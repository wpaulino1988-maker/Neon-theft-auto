@echo off
setlocal
set "DIR=%~dp0"
set "POD_DIR=%~1"
if "%POD_DIR%"=="" set "POD_DIR=%APPDATA%\Godot\app_userdata\FreeRoam Base World\radio\metro_talk"

echo [METRO TALK 92.3] Slicing ^& transcribing podcasts in:
echo   "%POD_DIR%"
if exist "%DIR%.venv\Scripts\python.exe" (
    "%DIR%.venv\Scripts\python.exe" "%DIR%prep_podcasts.py" "%POD_DIR%"
) else (
    python "%DIR%prep_podcasts.py" "%POD_DIR%"
)
pause
