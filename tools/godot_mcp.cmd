@echo off
setlocal
set "MCP=%USERPROFILE%\.codex\mcp\godot\node_modules\@coding-solo\godot-mcp\build\index.js"
if not exist "%MCP%" (
    echo Godot MCP server missing at "%MCP%" 1>&2
    exit /b 1
)
set "GODOT_PATH=%~dp0..\.godot\bin\Godot_v4.8-stable_win64.exe"
if not exist "%GODOT_PATH%" (
    echo Missing Godot executable in .godot\bin 1>&2
    exit /b 1
)
if /i "%~1"=="--path" (
    echo %GODOT_PATH%
    exit /b 0
)
if /i "%~1"=="--configure" (
    rem Opt-in for MCP clients launched outside this repository.
    setx GODOT_PATH "%GODOT_PATH%"
    if errorlevel 1 exit /b 1
    echo Restart the MCP client to inherit GODOT_PATH.
    exit /b 0
)
node "%MCP%"
