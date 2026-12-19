<#
.SYNOPSIS
Windowed FPS gate (tests/fps_gate.tscn). Close the Godot editor and other heavy
programs, plug in the charger, then:
  .\tools\fps_gate.cmd                    # P1.2 benchmark settings: Low, 1600x900
  .\tools\fps_gate.cmd -Quality own       # your own saved settings
  .\tools\fps_gate.cmd -Quality medium -Res 1920x1080
Prints the commit, then one FPS_GATE line per spot, and exits 0 (PASS) or 1 (FAIL).
V-Sync is off and settings.json is never changed.
#>
param(
    [string]$GodotPath = $env:GODOT,
    [string]$Quality = "low",
    [string]$Res = "1600x900",
    [int]$TimeoutSec = 300
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"
$GodotExe = Resolve-GodotConsole $GodotPath
if (-not $GodotExe) {
    Write-Error "Godot console executable not found. Set `$env:GODOT to Godot_*_console.exe."
    exit 1
}
Push-Location $script:RepoRoot
$commit = (git rev-parse --short HEAD 2>$null)
$branch = (git rev-parse --abbrev-ref HEAD 2>$null)
Pop-Location
Write-Host "FPS_GATE commit=$commit ref=$branch quality=$Quality res=$Res"
$r = Invoke-FpsGate $GodotExe $script:RepoRoot $Quality $Res $TimeoutSec
$r.lines | ForEach-Object { Write-Host $_ }
exit $r.code
