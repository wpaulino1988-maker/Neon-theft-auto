@echo off
rem Practice boats: starts the game with its own save folder. Never reads or writes the real saves.
setlocal
set "GAME=C:\Dev\Neon-theft-auto"
set "APPDATA=C:\Dev\nta-look\practice\appdata"
set "DATA=%APPDATA%\Godot\app_userdata\FreeRoam Base World"
if not exist "%DATA%\saves" mkdir "%DATA%\saves"
copy /y "%~dp0slot_1.json" "%DATA%\saves\slot_1.json" >nul || (echo The practice save is missing. & pause & exit /b 1)
start "" "%GAME%\.godot\bin\Godot_v4.7.2-stable_win64_console.exe" --path "%GAME%"
