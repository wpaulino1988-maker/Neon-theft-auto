<#
.SYNOPSIS
Windowed FPS gate (tests/fps_gate.tscn). Close the Godot editor and other heavy
programs, plug in the charger, then:
  .\tools\fps_gate.cmd -Flight            # two live jet crossings, full island width
  .\tools\fps_gate.cmd                    # P1.2 benchmark settings: Low, 1600x900
  .\tools\fps_gate.cmd -Quality own       # your own saved settings
  .\tools\fps_gate.cmd -Quality medium -Res 1920x1080
  .\tools\fps_gate.cmd -Police chase     # fixed 3-star chase at every spot
Police: calm (default) clears wanted and pauses police at every spot; chase forces
3 stars at every spot; live leaves police alone (varies run to run). Each spot
prints an FPS_GATE police line, and crimes and job starts are logged.
Prints the commit, then one FPS_GATE line per spot, and exits 0 (PASS) or 1 (FAIL).
Low is the only pass or fail (Will, 2026-12-23): 60 FPS in all four spots. Medium, High
and Ultra print their numbers, with an estimate for the card they aim at, and never fail.
V-Sync is off and settings.json is never changed.
#>
param(
    [string]$GodotPath = $env:GODOT,
    [ValidateSet("low","medium","high","ultra_high","own")][string]$Quality = "low",
    [string]$Res = "1600x900",
    [ValidateSet("calm", "chase", "live")][string]$Police = "calm",
    [int]$Seed = 41729,
    [switch]$Flight,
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
Write-Host "FPS_GATE commit=$commit ref=$branch quality=$Quality res=$Res police=$Police seed=$Seed"
$r = Invoke-FpsGate $GodotExe $script:RepoRoot $Quality $Res $TimeoutSec $Police $Seed $Flight.IsPresent
$r.lines | ForEach-Object { Write-Host $_ }
if ($r.invalid) {
    Write-Host "FPS_GATE FAIL: a script failed to load, so this run did not measure the real game"
    exit 1
}
if ($r.gpuErrors -gt 0) {
    Write-Host "FPS_GATE FAIL: $($r.gpuErrors) graphics memory errors, so models are missing and the numbers are not real"
    exit 1
}
exit $r.code
