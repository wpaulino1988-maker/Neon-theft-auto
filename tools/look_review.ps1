param(
    [ValidateSet("low","medium","high","ultra_high")][string]$Quality = "medium",
    [string]$OutDir = (Join-Path $env:TEMP ("nta-review-" + (Get-Date -Format yyyyMMdd-HHmmss))),
    [int]$TimeoutSec = 240,
    [ValidateSet("standard","demo","pilot")][string]$Set = "standard"
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"
$exe = Resolve-GodotConsole $env:GODOT
if (!$exe) { throw "Set GODOT to the Godot console executable" }
$dir = (New-Item -ItemType Directory -Path $OutDir).FullName
$profileDir = (New-Item -ItemType Directory -Path (Join-Path $dir "profile")).FullName
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.Arguments = "--windowed --resolution 1920x1080 --path `"$RepoRoot`" res://tests/look_review.tscn"
$psi.UseShellExecute = $false
$psi.EnvironmentVariables["APPDATA"] = $profileDir
$psi.EnvironmentVariables["LOCALAPPDATA"] = $profileDir
$psi.EnvironmentVariables["SNAP_DIR"] = $dir
$psi.EnvironmentVariables["LOOK_QUALITY"] = $Quality.ToLowerInvariant()
$psi.EnvironmentVariables["LOOK_SET"] = $Set
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$result = Invoke-IsolatedGodotProcess $psi $TimeoutSec
if ($result.timedOut) { throw "Review timed out in $dir" }
$log = $result.stdout + "`n" + $result.stderr
$log | Set-Content (Join-Path $dir "run.log")
$expectedCount = if ($Set -eq "demo") { 32 } elseif ($Set -eq "pilot") { 8 } else { 24 }
if ($result.code -or $log -match 'ERROR:' -or $log -notmatch ("LOOK_REVIEW PASS $expectedCount")) {
    throw "Review failed. See $dir\run.log"
}
Write-Output "PASS $Quality | $dir\overview.png | $dir\review.json"
