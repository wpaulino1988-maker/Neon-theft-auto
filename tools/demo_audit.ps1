# Run through demo_audit.cmd. Each stage has a fresh Godot process and user://.
[CmdletBinding()]
param(
    [ValidateSet("All", "Boot", "Roads", "Vehicles", "Population", "Framing", "Profiles", "Legacy", "Gallery", "Handling", "Drive", "Camera", "Traffic", "Playtest")]
    [string]$Stage = "All",
    [ValidateRange(1, 2147483647)][int]$Seed = 41729,
    [ValidateRange(1, 3600)][int]$BootTimeoutSec = 90,
    [ValidateRange(1, 3600)][int]$TimeoutSec = 420,
    [string]$OutDir = "",
    [string]$GodotPath = $env:GODOT
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"
$utf8 = [Text.UTF8Encoding]::new($false)
$runId = (Get-Date -Format "yyyyMMdd-HHmmss") + "-" + [guid]::NewGuid().ToString("N").Substring(0, 8)
if (-not $OutDir) { $OutDir = Join-Path $RepoRoot "build\demo-audits" }
$runDir = [IO.Path]::GetFullPath((Join-Path $OutDir $runId))
[void][IO.Directory]::CreateDirectory($runDir)
[IO.File]::WriteAllText((Join-Path $runDir ".gdignore"), "", $utf8)
Write-Host "Demo audit  $runDir"

$run = [ordered]@{
    id = $runId; startedUtc = [DateTime]::UtcNow.ToString("o"); stage = $Stage; seed = $Seed
    status = "INCOMPLETE"; revision = ""; stages = @(); issues = @()
}

function Write-RunReport {
    $json = ConvertTo-Json -InputObject $run -Depth 10
    [IO.File]::WriteAllText((Join-Path $runDir "summary.json"), $json, $utf8)
    $template = [IO.File]::ReadAllText((Join-Path $PSScriptRoot "demo_report.html"))
    $page = $template.Replace("<!--RUN_DATA-->", $json.Replace("<", "\u003c"))
    [IO.File]::WriteAllText((Join-Path $runDir "index.html"), $page, $utf8)
}

function Read-RequiredJson([string]$Path) {
    $value = [IO.File]::ReadAllText($Path) | ConvertFrom-Json
    if (-not $value) { throw "Empty JSON in $Path" }
    return $value
}

function Confirm-Image([string]$Path, [string]$Size) {
    $image = $null
    try {
        $image = [Drawing.Image]::FromFile($Path)
        $actual = "$($image.Width)x$($image.Height)"
        if ($image.RawFormat.Guid -ne [Drawing.Imaging.ImageFormat]::Png.Guid -or $actual -ne $Size) {
            throw "Expected a $Size PNG, got $actual"
        }
        # Force decoding of the pixels, including the last row.
        [void]$image.GetPixel($image.Width - 1, $image.Height - 1)
    } finally {
        if ($image) { $image.Dispose() }
    }
}

function Confirm-StageEvidence($Result, [string]$Directory, [string]$Probe, [string]$Size) {
    $expected = @()
    if ($Probe -eq "gallery") {
        $Result.details = "qa_summary.json"
        $qa = Read-RequiredJson (Join-Path $Directory $Result.details)
        $shots = @(Get-Content -LiteralPath (Join-Path $PSScriptRoot "visual_shots.txt"))
        if ($shots.Count -lt 20 -or $qa.quick_mode -ne $false -or $null -eq $qa.failures -or
            $qa.failures.Count -gt 0 -or $qa.warnings.Count -gt 0 -or $qa.shots_captured.Count -ne $shots.Count) {
            $Result.errors += "Full visual QA required with all shots, zero warnings and zero failures. See qa_summary.json."
        }
        foreach ($shot in $shots) {
            if ([IO.Path]::GetFileNameWithoutExtension($shot) -notin $qa.shots_captured) {
                $Result.errors += "No capture record for $shot"
            }
        }
        if (-not (Test-Path -LiteralPath (Join-Path $Directory "report.txt") -PathType Leaf)) {
            $Result.errors += "Missing visual QA text report"
        }
        $expected = @("00_contact_sheet.png") + $shots
    } elseif ($Probe) {
        $Result.details = "result.json"
        $data = Read-RequiredJson (Join-Path $Directory $Result.details)
        $Result.checks = $data.checks
        if ($data.complete -ne $true -or $data.stage -ne $Probe -or $data.seed -ne "$Seed" -or
            $data.checks -le 0 -or $null -eq $data.failed -or $null -eq $data.rules) {
            $Result.errors += "Missing or inconsistent stage completion record"
        }
        if ($data.failed -gt 0) {
            foreach ($rule in $data.rules.PSObject.Properties) {
                if ($rule.Value.failed -gt 0) {
                    $Result.errors += "$($rule.Name) ($($rule.Value.failed)) $($rule.Value.examples[0].detail)"
                }
            }
            if (-not $Result.errors.Count) { $Result.errors += "$($data.failed) failed observations" }
        }
        if ($Probe -eq "framing") {
            $expected = @("on_foot.png", "car_chase.png", "scooter_chase.png", "scooter_side.png", "scooter_exit.png")
        } elseif ($Probe -eq "profiles") {
            $Size = "960x480"
            $models = Import-Csv -LiteralPath (Join-Path $RepoRoot "assets\vehicles\INDEX.tsv") -Delimiter ([char]9)
            $expected = @($models | Where-Object { $_.vehicle_class -in "car", "bike" } | ForEach-Object { "$($_.id).png" })
            if ($expected.Count -lt 22) { $Result.errors += "Incomplete vehicle index" }
        }
    }
    foreach ($file in $expected) {
        if ($file -notmatch '^[a-zA-Z0-9_-]+\.png$') { throw "Invalid image name $file" }
        $dimensions = if ($file -eq "00_contact_sheet.png") { "1576x1128" } else { $Size }
        try {
            Confirm-Image (Join-Path $Directory $file) $dimensions
            $Result.images += $file
        } catch {
            $Result.errors += "$file - $($_.Exception.Message)"
        }
    }
}

function Invoke-AuditStage {
    param(
        [string]$Name, [string]$Probe = "", [string]$Resolution = "",
        [string]$Scene = "", [int]$Limit = $TimeoutSec
    )
    $dir = Join-Path $runDir $Name
    $profileDir = Join-Path $dir "userdata"
    [void][IO.Directory]::CreateDirectory($profileDir)
    $result = [ordered]@{
        name = $Name; status = "INCOMPLETE"; seconds = 0; exitCode = $null; errors = @(); warnings = @()
        checks = $null; details = ""; images = @()
    }
    $run.stages += $result
    Write-RunReport
    Write-Host "Running $Name (limit $Limit seconds)"
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $process = [Diagnostics.Process]::new()
    $started = $false
    $launcherLock = $null
    $log = ""
    try {
        $start = $process.StartInfo
        $start.FileName = $script:GodotExe
        $start.WorkingDirectory = $RepoRoot
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $start.StandardOutputEncoding = $utf8
        $start.StandardErrorEncoding = $utf8
        $start.EnvironmentVariables["APPDATA"] = $profileDir
        $start.EnvironmentVariables["LOCALAPPDATA"] = $profileDir
        $start.EnvironmentVariables["DEMO_DIR"] = $dir
        $start.EnvironmentVariables["DEMO_STAGE"] = $Probe
        $start.EnvironmentVariables["DEMO_SEED"] = "$Seed"
        $start.EnvironmentVariables["SNAP_DIR"] = $dir
        $start.EnvironmentVariables["QUICK_QA"] = "0"
        $options = @("--path", $RepoRoot, "--log-file", (Join-Path $dir "engine.log"))
        if ($Resolution) {
            $options += @("--windowed", "--resolution", $Resolution, "--position", "16,16")
        } else {
            $options += "--headless"
        }
        $marker = ""
        if ($Name -eq "check") {
            $start.EnvironmentVariables["DEMO_STAGE"] = "check"
            # Compile project scripts and load scenes without starting a second game session.
            $options += "res://tests/compile_audit.tscn"
            $marker = "compile_audit"
        } elseif ($Scene) {
            $options += $Scene
            $marker = [IO.Path]::GetFileNameWithoutExtension($Scene)
        } else {
            $options += @("--fixed-fps", "60", "res://tests/demo/harness.tscn")
            $marker = "demo_$Probe"
        }
        $start.Arguments = ($options | ForEach-Object { '"' + $_ + '"' }) -join " "
        $launcherLock = Enter-GodotLauncher
        $started = $process.Start()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        # A frame limit can silently stop a scene before its assertions finish.
        # Wait for explicit completion, with a wall-clock watchdog outside Godot.
        if (-not $process.WaitForExit($Limit * 1000)) {
            $result.errors += "TIMEOUT after $Limit seconds. See engine.log for the last event."
        } else {
            $result.exitCode = $process.ExitCode
            if ($result.exitCode -ne 0) { $result.errors += "Godot exited with code $($result.exitCode)" }
            if (-not $stdout.Wait(5000) -or -not $stderr.Wait(5000)) { throw "Console streams did not close" }
            $log = $stdout.Result + [Environment]::NewLine + $stderr.Result
            $engineLog = Join-Path $dir "engine.log"
            if (Test-Path -LiteralPath $engineLog) {
                $log += [Environment]::NewLine + [IO.File]::ReadAllText($engineLog)
            }
            if ($marker -and $log -notmatch ("(?m)^PASS " + [regex]::Escape($marker) + "\b")) {
                $result.errors += "No completion marker for $marker"
            }
            $pattern = '(?i)(^\s*FAIL\b|(?:^|\s)(?:ERROR:|SCRIPT ERROR:|PARSE ERROR:|COMPILE ERROR:|FATAL:|Assertion failed|Failed to load|Failed loading resource|Invalid call|Invalid assignment|Invalid get index|Invalid set index|VkResult|ERR_FILE_CORRUPT|Embedded window only supports Windowed mode)|\[QA FAIL\]|VISUAL_TEST_FAIL|glTF: Couldn.t load image|Program crashed|CrashHandlerException)'
            # Godot's shutdown report of leftover resources is not a test failure: the
            # stage's own checks already passed or failed above. Keep it visible as a warning.
            $leakPattern = '(?i)(resources? still in use at exit|ObjectDB instances leaked at exit|instances of .* leaked at exit)'
            $lines = @($log -split '\r?\n')
            $result.warnings = @($lines | Where-Object { $_ -match $leakPattern } | Select-Object -Unique -First 4)
            $result.errors += @($lines | Where-Object { $_ -match $pattern -and $_ -notmatch $leakPattern } | Select-Object -Unique -First 12)
            Confirm-StageEvidence $result $dir $Probe $Resolution
        }
    } catch {
        $result.errors += $_.Exception.Message
    } finally {
        try {
            if ($started -and -not $process.HasExited) {
                # The Windows console launcher may own a child. Target this run only.
                Stop-GodotProcessTree $process
            }
        } finally {
            $process.Dispose()
            if ($launcherLock) { Exit-GodotLauncher $launcherLock }
        }
        $result.seconds = [math]::Round($timer.Elapsed.TotalSeconds, 2)
        [IO.File]::WriteAllText((Join-Path $dir "console.log"), $log, $utf8)
        $result.status = if ($result.errors.Count) { "FAIL" } else { "PASS" }
        Write-Host "$($result.status) $Name ($($result.seconds)s)"
        $result.errors | Select-Object -First 5 | ForEach-Object { Write-Host "  $_" }
        $result.warnings | ForEach-Object { Write-Host "  WARN (shutdown) $_" }
        Write-RunReport
    }
}

try {
    Write-RunReport
    $GodotExe = Resolve-GodotConsole $GodotPath
    if (-not $GodotExe) { throw "Godot console not found. Set GODOT to the 4.8 console executable." }
    if (@(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^Godot' -and $_.ProcessName -notmatch 'console' }).Count) {
        throw "Close the running Godot editor or game before collecting isolated results."
    }
    if (Get-Command git -ErrorAction SilentlyContinue) {
        $run.revision = [string](git -C $RepoRoot rev-parse --short HEAD 2>$null)
        if (git -C $RepoRoot status --porcelain 2>$null) { $run.revision += " (working copy)" }
    }
    if ($Stage -in "All", "Framing", "Profiles", "Gallery") { Add-Type -AssemblyName System.Drawing }

    Invoke-AuditStage -Name "check" -Limit $BootTimeoutSec
    if ($run.stages[-1].status -ne "PASS") { throw "Project compile check failed. Remaining stages blocked." }

    if ($Stage -in "All", "Boot") {
        Invoke-AuditStage -Name "boot" -Probe "boot" -Resolution "1280x720" -Limit $BootTimeoutSec
        if ($null -eq $run.stages[-1].exitCode) { throw "The game failed to launch or timed out during startup." }
    }
    if ($Stage -in "All", "Legacy") {
        $audits = @(Get-ChildItem -LiteralPath (Join-Path $RepoRoot "tests") -Filter "*_audit.tscn" -File | Sort-Object Name)
        foreach ($required in "movement", "natural_world", "perf", "road_graph", "systems", "visual", "world_collision") {
            if ("$($required)_audit" -notin $audits.BaseName) { $run.issues += "Missing $($required)_audit.tscn" }
        }
        foreach ($audit in $audits) {
            Invoke-AuditStage -Name $audit.BaseName -Scene "res://tests/$($audit.Name)"
        }
    }
    foreach ($probe in "roads", "vehicles", "population") {
        if ($Stage -in "All", $probe) { Invoke-AuditStage -Name $probe -Probe $probe }
    }
    # Handling is a measurement (Sprint 05 baseline), opt-in only: not part of All.
    if ($Stage -eq "Handling") { Invoke-AuditStage -Name "handling" -Probe "handling" }
    # P0.3 two-way drive of the repaired roads (car, dry and wet), opt-in: not part of All.
    if ($Stage -eq "Drive") { Invoke-AuditStage -Name "drive" -Probe "drive" -Limit ([Math]::Max($TimeoutSec, 1500)) }
    # Sprint 05 chase camera checks on downtown streets, opt-in: not part of All.
    if ($Stage -eq "Camera") { Invoke-AuditStage -Name "camera" -Probe "camera" -Limit ([Math]::Max($TimeoutSec, 900)) }
    # Sprint 07 traffic flow at five city stops (stuck cars, red-light waits, gridlock), opt-in: not part of All.
    if ($Stage -eq "Traffic") { Invoke-AuditStage -Name "traffic" -Probe "traffic" -Limit ([Math]::Max($TimeoutSec, 900)) }
    # Sprint 10 scripted playtest of the whole loop, day/clear and night/rain, opt-in: not part of All.
    if ($Stage -eq "Playtest") { Invoke-AuditStage -Name "playtest" -Probe "playtest" -Limit ([Math]::Max($TimeoutSec, 900)) }
    if ($Stage -in "All", "Framing") {
        foreach ($size in "1280x720", "1570x890", "1024x768") {
            Invoke-AuditStage -Name "framing_$size" -Probe "framing" -Resolution $size
        }
    }
    if ($Stage -in "All", "Profiles") {
        Invoke-AuditStage -Name "profiles" -Probe "profiles" -Resolution "1280x720"
    }
    if ($Stage -in "All", "Gallery") {
        Invoke-AuditStage -Name "gallery" -Probe "gallery" -Resolution "1280x720" -Scene "res://tests/visual_snapshot_test.tscn"
    }
} catch {
    $run.issues += $_.Exception.Message
    Write-Host "BLOCKED  $($_.Exception.Message)"
}
$unsuccessful = @($run.stages | Where-Object { $_.status -ne "PASS" })
if ($run.issues.Count -or $unsuccessful.Count) {
    $run.status = "BLOCKED"
} elseif ($Stage -ne "All") {
    $run.status = "DIAGNOSTIC_ONLY"
} else {
    $run.status = "REVIEW_REQUIRED"
}
Write-RunReport
Write-Host "$($run.status)  $runDir\index.html"
if ($run.status -eq "BLOCKED") { exit 1 }
exit 0
