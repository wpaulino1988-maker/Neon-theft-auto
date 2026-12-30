@echo off
rem Practice boats uses a separate, disposable save slot under nta-look.
setlocal
for %%G in ("%~dp0..\..\..\..") do set "GAME=%%~fG"
if not exist "%GAME%\project.godot" for %%G in ("%~dp0..\..\..\Neon-theft-auto") do set "GAME=%%~fG"
if not exist "%GAME%\project.godot" (echo Cannot locate Neon-theft-auto. & exit /b 1)
set "ENGINE=%GAME%\.godot\bin\Godot_v4.8-stable_win64.exe"
if not exist "%ENGINE%" (echo Godot 4.8 is missing. & exit /b 1)
for %%P in ("%GAME%\..\nta-look\Profiles\BoatPractice") do set "PROFILE=%%~fP"
set "APPDATA=%PROFILE%\appdata"
set "LOCALAPPDATA=%PROFILE%\localappdata"
set "DATA=%APPDATA%\Godot\app_userdata\FreeRoam Base World"
if not exist "%DATA%\saves" mkdir "%DATA%\saves"
if not exist "%LOCALAPPDATA%" mkdir "%LOCALAPPDATA%"
copy /y "%~dp0slot_1.json" "%DATA%\saves\slot_1.json" >nul || (echo The practice save is missing. & pause & exit /b 1)
start "" "%ENGINE%" --path "%GAME%"
