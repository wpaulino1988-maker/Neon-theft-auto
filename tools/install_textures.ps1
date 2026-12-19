<#
.SYNOPSIS
Windows wrapper for tools/install_textures.py.
Usage:
  .\tools\install_textures.cmd --init
  .\tools\install_textures.cmd [--dry-run]
  .\tools\install_textures.cmd --flip-normal <slot>
  .\tools\install_textures.cmd --apply-import
#>
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$PassThruArgs
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"

$PyArgsPrefix = @()
$PythonExe = Resolve-RealPython
if (-not $PythonExe) {
    $pyCmd = Get-Command "py" -ErrorAction SilentlyContinue
    if ($pyCmd -and ($pyCmd.Source -notmatch "WindowsApps")) {
        $PythonExe = $pyCmd.Source
        $PyArgsPrefix = @("-3")
    }
}
if (-not $PythonExe) {
    $blenderPy = Get-ChildItem -Path "C:\Program Files\Blender Foundation\Blender *\*\python\bin\python.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1
    if ($blenderPy) {
        $PythonExe = $blenderPy.FullName
    }
}
if (-not $PythonExe) {
    Write-Error "Python 3 not found. Install Python 3 and Pillow (pip install pillow)."
    exit 1
}

$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
& $PythonExe @PyArgsPrefix -c "import PIL" 2>$null | Out-Null
$pilExit = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($pilExit -ne 0) {
    Write-Host "ERROR: Python Pillow package is not installed." -ForegroundColor Red
    Write-Host "Install it with: `"$PythonExe`" -m pip install --user pillow" -ForegroundColor Yellow
    exit 1
}

$GodotExe = Resolve-GodotConsole $env:GODOT
$ScriptPath = Join-Path $PSScriptRoot "install_textures.py"

$CmdArgs = @() + $PyArgsPrefix + @($ScriptPath)
if ($GodotExe) {
    $CmdArgs += @("--godot", $GodotExe)
}
if ($PassThruArgs) {
    $CmdArgs += $PassThruArgs
}

& $PythonExe @CmdArgs
exit $LASTEXITCODE
