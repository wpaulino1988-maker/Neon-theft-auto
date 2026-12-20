@echo off
setlocal
cd /d "%~dp0"
echo ====================================================================
echo  Neon Theft Auto - Build Self-Contained ai_runtime/ (Zero Installs)
echo ====================================================================
echo This freezes server.py + Moonshine + Kokoro into standalone EXEs so
echo players NEVER install Python, pip, or llama.cpp.
echo.

if not exist ".venv\Scripts\python.exe" (
    echo [1/4] Running setup_ai_models.py first...
    python setup_ai_models.py || exit /b 1
)

echo [2/4] Installing PyInstaller into .venv...
".venv\Scripts\pip.exe" install -q pyinstaller || exit /b 1

echo [3/4] Freezing voice_sidecar.exe (Moonshine + Kokoro + HTTP bridge)...
".venv\Scripts\pyinstaller.exe" --noconfirm --onedir --noconsole --name voice_sidecar ^
    --collect-all moonshine_onnx ^
    --collect-all kokoro_onnx ^
    --collect-all onnxruntime ^
    server.py || exit /b 1

set "OUT_DIR=%~dp0..\..\build\ai_runtime"
if not exist "%OUT_DIR%\models" mkdir "%OUT_DIR%\models"
xcopy /E /I /Y "dist\voice_sidecar" "%OUT_DIR%\voice_sidecar" >nul

echo [4/4] Copying bundled models and llama-server.exe into build\ai_runtime\...
if exist "models\kokoro-v1.0.int8.onnx" copy /Y "models\kokoro-v1.0.int8.onnx" "%OUT_DIR%\models\" >nul
if exist "models\voices-v1.0.bin" copy /Y "models\voices-v1.0.bin" "%OUT_DIR%\models\" >nul
if exist "models\Qwen3.5-2B-Q4_K_M.gguf" copy /Y "models\Qwen3.5-2B-Q4_K_M.gguf" "%OUT_DIR%\models\" >nul

for /f "delims=" %%I in ('where llama-server 2^>nul') do (
    copy /Y "%%I" "%OUT_DIR%\llama-server.exe" >nul
    for %%D in ("%%~dpI*.dll") do copy /Y "%%D" "%OUT_DIR%\" >nul
)

echo.
echo DONE! Copy the entire "build\ai_runtime" folder next to your exported
echo NeonTheftAuto.exe. Players just double-click the game - zero installs.
echo (If Qwen3.5-2B-Q4_K_M.gguf is omitted from ai_runtime\models\, the game
echo  will auto-download it into user://ai_models/ on first launch.)
pause
endlocal
