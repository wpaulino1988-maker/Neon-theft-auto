param(
    [ValidateSet("city_observations","window_modes")][string]$Scene = "city_observations",
    [switch]$CrowdSmoke,
    [switch]$MovingSmoke,
    [switch]$Capture,
    [switch]$VerboseEngine
)
$ErrorActionPreference = "Stop"
if ($Scene -eq "city_observations") {
    if ($CrowdSmoke.IsPresent -eq $MovingSmoke.IsPresent) {
        throw "Choose exactly one of -CrowdSmoke or -MovingSmoke. CITY-002 is on hold."
    }
    $marker = "CITY PASS"
} else {
    if ($CrowdSmoke -or $MovingSmoke) { throw "Smoke modes require the city_observations scene." }
    $marker = "WINDOW PASS"
}
. "$PSScriptRoot\_env.ps1"
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = Resolve-GodotConsole $env:GODOT
$psi.Arguments = "--path `"$RepoRoot`" res://tests/$Scene.tscn"
$psi.WorkingDirectory = $RepoRoot
if ($VerboseEngine) { $psi.Arguments += " --verbose" }
if ($CrowdSmoke -or $MovingSmoke -or $Capture) { $psi.Arguments += " --" }
if ($CrowdSmoke) { $psi.Arguments += " --crowd-smoke" }
if ($MovingSmoke) { $psi.Arguments += " --moving-smoke" }
if ($Capture) { $psi.Arguments += " --capture" }
$psi.UseShellExecute = $false
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$profile = New-IsolatedGodotProfile $psi
try {
    $r = Invoke-IsolatedGodotProcess $psi 240
    # Keep both streams intact, including warning headers, backtraces and shutdown diagnostics.
    $lines = ($r.stdout + "`n" + $r.stderr) -split "\r?\n"
    $lines
    Write-Output "[observe] engine exit=$($r.code) timedOut=$($r.timedOut)"
    if ($r.timedOut) { throw "Observation timed out" }
    if ($r.code -ne 0) { exit $r.code }
    if ($lines -notcontains $marker -or $lines -match '^\s*(SCRIPT ERROR:|ERROR:|CITY INVALID|WINDOW FAIL|Leaked instance:|WARNING: .*ObjectDB instances?\b.*leaked)') {
        Write-Output "FAIL [observe] missing $marker, invalid result, engine error or shutdown leak"
        exit 1
    }
    if ($MovingSmoke) {
        # Accept a complete set of distinct sites, each with both denominators and no violations.
        $sites = @('arts_neon', 'airfield', 'beach')
        $rows = @($lines -cmatch '^CITY moving\b')
        if ($rows.Count -ne $sites.Count) {
            Write-Output "FAIL [observe] expected $($sites.Count) moving sites, got $($rows.Count)"
            exit 1
        }
        foreach ($site in $sites) {
            $row = @($rows -cmatch "^CITY moving $site ")
            if ($row.Count -ne 1 -or
                $row[0] -cnotmatch '^CITY moving \S+ ok=true .* wall_hits=0/([1-9]\d*) road_drift=0/([1-9]\d*) fps/p95=' -or
                [long]$Matches[2] -gt [long]$Matches[1]) {
                Write-Output "FAIL [observe] missing, duplicate or invalid moving samples for $site"
                exit 1
            }
        }
    }
    exit 0
} finally {
    Remove-IsolatedGodotProfile $profile
}
