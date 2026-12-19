param(
    [string]$OutDir = "",
    [int]$TimeoutSec = 240,
    [switch]$Quick
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"

$GodotExe = Resolve-GodotConsole $env:GODOT
if (-not $GodotExe) {
    Write-Error "Godot console executable not found."
    exit 1
}

if (-not $OutDir) {
    $OutDir = Join-Path ([System.IO.Path]::GetTempPath()) "neon_visual_snaps"
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$AllShots = @(
    "01_downtown_day.png",
    "02_downtown_night.png",
    "19_sandbox_grounding.png",
    "03a_car_chase_cam.png",
    "03_car_driving.png",
    "04_carjack_traffic.png",
    "05_bike_riding.png",
    "06_hero_buildings.png",
    "07_job_and_pursuit.png",
    "08_river_bridge_aerial.png",
    "09_motorsport_aerial.png",
    "10_highlands_aerial.png",
    "11_marina_roads.png",
    "12_helicopter_uh60.png",
    "13_jetpack_character.png",
    "14_ped_impact.png",
    "15_road_graph_downtown.png",
    "16_road_graph_island.png",
    "17_junction_downtown.png",
    "18_junction_ring.png"
)
$QuickShots = @(
    "01_downtown_day.png",
    "02_downtown_night.png",
    "19_sandbox_grounding.png",
    "03a_car_chase_cam.png",
    "03_car_driving.png",
    "17_junction_downtown.png"
)
$ExpectedShots = if ($Quick) { $QuickShots } else { $AllShots }
$ExpectedMeta = @("00_contact_sheet.png", "qa_summary.json", "report.txt")

# Remove stale outputs so every artifact is proven freshly generated this run
foreach ($f in ($AllShots + $ExpectedMeta)) {
    $p = Join-Path $OutDir $f
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
}

$quitAfter = if ($Quick) { 900 } else { 1800 }
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $GodotExe
$psi.Arguments = "--windowed --resolution 1280x720 --position 40,40 --quit-after $quitAfter --path `"$script:RepoRoot`" res://tests/visual_snapshot_test.tscn"
$psi.WorkingDirectory = $script:RepoRoot
$psi.UseShellExecute = $false
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$psi.EnvironmentVariables["SNAP_DIR"] = $OutDir
if ($Quick) {
    $psi.EnvironmentVariables["QUICK_QA"] = "1"
}

$tmpAppData = Join-Path ([System.IO.Path]::GetTempPath()) "neon_godot_vis_appdata"
if (Test-Path -LiteralPath $tmpAppData) {
    Remove-Item -LiteralPath $tmpAppData -Recurse -Force -ErrorAction SilentlyContinue
}
New-Item -ItemType Directory -Force -Path $tmpAppData | Out-Null
$psi.EnvironmentVariables["APPDATA"] = $tmpAppData

$sw = [System.Diagnostics.Stopwatch]::StartNew()
$proc = New-Object System.Diagnostics.Process
$proc.StartInfo = $psi
[void]$proc.Start()
$outTask = $proc.StandardOutput.ReadToEndAsync()
$errTask = $proc.StandardError.ReadToEndAsync()

if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
    try { $proc.Kill() } catch {}
    Write-Host "FAIL [visual_test]: TIMEOUT after ${TimeoutSec}s"
    exit 1
}
$sw.Stop()
$code = $proc.ExitCode
$proc.Dispose()
Remove-Item -LiteralPath $tmpAppData -Recurse -Force -ErrorAction SilentlyContinue

$stdout = $outTask.GetAwaiter().GetResult()
$stderr = $errTask.GetAwaiter().GetResult()
Write-Host $stdout

$errPattern = "(^|\s)(ERROR:|SCRIPT ERROR:|Parse Error:|Assertion failed|\[QA FAIL\]|VISUAL_TEST_FAIL|VkResult|glTF: Couldn't load image|ERR_PARSE_ERROR|ERR_FILE_CORRUPT|Embedded window only supports Windowed mode)"
$errLines = @()
if ($stderr) {
    $errLines = @($stderr -split "\r?\n" | Where-Object { $_ -match $errPattern })
}
if ($stdout) {
    $stdErrMatches = @($stdout -split "\r?\n" | Where-Object { $_ -match "(\[QA FAIL\]|VISUAL_TEST_FAIL|Embedded window only supports Windowed mode)" })
    if ($stdErrMatches.Count -gt 0) {
        $errLines += $stdErrMatches
    }
}
if ($errLines.Count -gt 0) {
    Write-Host "--- RUNTIME ERRORS ($($errLines.Count) total, top 20 unique) ---"
    $errLines | Group-Object | Sort-Object Count -Descending | Select-Object -First 20 | ForEach-Object {
        Write-Host ("  {0,4}x {1}" -f $_.Count, $_.Name)
    }
}

$missingShots = @()
foreach ($shot in $ExpectedShots) {
    $p = Join-Path $OutDir $shot
    if (-not (Test-Path -LiteralPath $p)) {
        $missingShots += "$shot (missing)"
    } else {
        $len = (Get-Item -LiteralPath $p).Length
        if ($len -lt 20480) {
            $missingShots += "$shot (too small: $len bytes)"
        }
    }
}
foreach ($mf in $ExpectedMeta) {
    $p = Join-Path $OutDir $mf
    if (-not (Test-Path -LiteralPath $p)) {
        $missingShots += "$mf (missing)"
    } elseif ($mf.EndsWith(".png") -and (Get-Item -LiteralPath $p).Length -lt 10240) {
        $missingShots += "$mf (too small)"
    }
}
if ($missingShots.Count -gt 0) {
    Write-Host "--- ARTIFACT VALIDATION FAILED ---"
    $missingShots | ForEach-Object { Write-Host "MISSING/BAD: $_" }
}

$perfLine = ($stdout -split "\r?\n" | Where-Object { $_ -match "^\[PERF\]" } | Select-Object -Last 1)
if ($perfLine) { Write-Host "SUMMARY $perfLine" }
$summaryPath = Join-Path $OutDir "qa_summary.json"
$contactPath = Join-Path $OutDir "00_contact_sheet.png"

$modeLabel = if ($Quick) { "QUICK" } else { "FULL" }
$elapsed = [math]::Round($sw.Elapsed.TotalSeconds, 1)
if ($code -ne 0 -or $errLines.Count -gt 0 -or $missingShots.Count -gt 0) {
    Write-Host "FAIL [visual_test:$modeLabel]: exit=$code runtime_errors=$($errLines.Count) bad_artifacts=$($missingShots.Count) (${elapsed}s)"
    Write-Host "  summary=$summaryPath contact=$contactPath"
    exit 1
}
Write-Host "OK [visual_test:$modeLabel]: $($ExpectedShots.Count)/$($ExpectedShots.Count) valid PNGs + contact sheet + qa_summary.json, 0 runtime errors (${elapsed}s)"
Write-Host "  summary=$summaryPath contact=$contactPath"
exit 0
