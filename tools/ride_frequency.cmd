@echo off
setlocal
if exist "%~dp0..\.godot\rust\cargo\bin\rustc.exe" (
set "RUSTUP_HOME=%~dp0..\.godot\rust\rustup"
set "CARGO_HOME=%~dp0..\.godot\rust\cargo"
set "PATH=%~dp0..\.godot\rust\cargo\bin;%PATH%"
)
if not exist "%CARGO_HOME%\bin\rustc.exe" (
    where rustc.exe >nul 2>nul || exit /b 1
)
if not exist "%~dp0..\.godot\bin" mkdir "%~dp0..\.godot\bin"
set "REPORT=%~dp0..\.godot\bin\ride_frequency.exe"
rustc --edition 2024 "%~dp0ride_frequency.rs" -o "%REPORT%" || exit /b 1
"%REPORT%" "%~dp0..\core\vehicles\car_vehicle.gd"
exit /b %ERRORLEVEL%
