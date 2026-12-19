<#
.SYNOPSIS
Windowed FPS gate on your own graphics settings (tests/fps_gate.tscn).
Close the Godot editor and other heavy programs, plug in the charger, then:
  .\tools\fps_gate.cmd
Prints one FPS_GATE line per spot and exits 0 (PASS) or 1 (FAIL).
#>
param(
    [string]$GodotPath = $env:GODOT,
    [int]$TimeoutSec = 240
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"
$GodotExe = Resolve-GodotConsole $GodotPath
if (-not $GodotExe) {
    Write-Error "Godot console executable not found. Set `$env:GODOT to Godot_*_console.exe."
    exit 1
}
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $GodotExe
$psi.Arguments = "--path `"$($script:RepoRoot)`" res://tests/fps_gate.tscn"
$psi.WorkingDirectory = $script:RepoRoot
$psi.UseShellExecute = $false
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$proc = [System.Diagnostics.Process]::Start($psi)
$outTask = $proc.StandardOutput.ReadToEndAsync()
$errTask = $proc.StandardError.ReadToEndAsync()
if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
    try { $proc.Kill() } catch {}
    Write-Host "FPS_GATE FAIL: timeout after ${TimeoutSec}s"
    exit 1
}
$lines = ($outTask.GetAwaiter().GetResult() + "`n" + $errTask.GetAwaiter().GetResult()) -split "\r?\n"
$lines | Where-Object { $_ -match "^FPS_GATE|SCRIPT ERROR|Parse Error" } | ForEach-Object { Write-Host $_ }
exit $proc.ExitCode
