param([ValidateSet("city_observations","window_modes")][string]$Scene = "city_observations", [switch]$CrowdSmoke, [switch]$Capture)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = Resolve-GodotConsole $env:GODOT
$psi.Arguments = "--path `"$RepoRoot`" res://tests/$Scene.tscn"
$psi.WorkingDirectory = $RepoRoot
if ($CrowdSmoke -or $Capture) { $psi.Arguments += " --" }
if ($CrowdSmoke) { $psi.Arguments += " --crowd-smoke" }
if ($Capture) { $psi.Arguments += " --capture" }
$psi.UseShellExecute = $false
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$profile = New-IsolatedGodotProfile $psi
try {
    $r = Invoke-IsolatedGodotProcess $psi 600
    if ($r.timedOut) { throw "Observation timed out" }
    $lines = ($r.stdout + "`n" + $r.stderr) -split "\r?\n"
    $lines | Where-Object { $_ -match '^(CITY |WINDOW |ERROR:|SCRIPT ERROR:|   at:)' }
    if ($lines -match '^(SCRIPT ERROR:|ERROR:)' -or $lines -notcontains 'CITY PASS' -and $lines -notcontains 'WINDOW PASS') { exit 1 }
    exit $r.code
} finally {
    Remove-IsolatedGodotProfile $profile
}
