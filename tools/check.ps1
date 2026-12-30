<#
.SYNOPSIS
Headless Godot 4.8 verification helper for Neon-theft-auto.
Usage:
  .\tools\check.ps1                          # Fast compile + boot check
  .\tools\check.ps1 -Fast                    # compile_audit + all lightweight audits (skips full-world boots)
  .\tools\check.ps1 -Area cars,traffic       # The two "always" audits plus those of the areas you changed (tests\audits.tsv)
  .\tools\check.ps1 -Audit                   # Every audit: once before a batch goes on main, not after every change
  .\tools\check.ps1 -Scene res://tests/world_collision_audit.tscn
Optional switches:
  -SkipImport                                # Skip Godot --import rescan when no new class_name was added
  -ShowDiagnostics                           # Include engine output for private compatibility review
  -VerboseEngine                             # Also ask Godot to identify leaked resources
  -Jobs 1 -HeavyJobs 1                       # Compatibility options. Runs use one worker.
#>
param(
    [string]$GodotPath = $env:GODOT,
    [switch]$Audit,
    [switch]$Fast,
    [switch]$SkipImport,
    [string[]]$Area = @(),
    [string]$Scene = "",
    [int]$TimeoutSec = 60,
    [int]$Jobs = 1,
    [int]$HeavyJobs = 1,
    [switch]$ShowDiagnostics,
    [switch]$VerboseEngine
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"
$runProfileRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("neon-check-" + [guid]::NewGuid().ToString("N"))
if ($Jobs -ne 1 -or $HeavyJobs -ne 1) {
    Write-Warning "Godot checks use one worker. -Jobs and -HeavyJobs are retained for compatibility."
}

$GodotExe = Resolve-GodotConsole $GodotPath
if (-not $GodotExe) {
    Write-Error "Godot console executable not found. Set `$env:GODOT to Godot_*_console.exe (never the GUI .exe)."
    exit 1
}

function Get-AuditTable {
    $tsvPath = Join-Path $script:RepoRoot "tests\audits.tsv"
    $rows = @()
    foreach ($line in (Get-Content -LiteralPath $tsvPath -Encoding UTF8)) {
        if (-not $line -or $line.StartsWith("#")) { continue }
        $p = $line -split "`t"
        $rows += [PSCustomObject]@{
            Name  = $p[0]
            When  = $p[1]
            Areas = @($p[2] -split " " | Where-Object { $_ })
            Desc  = if ($p.Count -ge 4) { $p[3] } else { "" }
            Mode  = if ($p.Count -ge 5 -and $p[4]) { $p[4] } else { "light" }
        }
    }
    return $rows
}

function Invoke-GodotHeadless([string[]]$ArgsList, [string]$Label, [int]$LimitOverride = 0) {
    return (Wait-GodotHeadless (Start-GodotHeadless $ArgsList $Label $LimitOverride))
}

function Start-GodotHeadless([string[]]$ArgsList, [string]$Label, [int]$LimitOverride = 0, [string[]]$BatchExpected = @()) {
    $graphAudit = ($ArgsList.Count -gt 0 -and $ArgsList[-1] -eq "res://tests/road_graph_audit.tscn")
    $limitSec = if ($LimitOverride -gt 0) { $LimitOverride } else { $TimeoutSec }
    $markerName = ""
    # Every audit ends with a "PASS <name>" line. Without it --quit-after cut the test off, with exit code 0.
    if ($BatchExpected.Count -eq 0 -and $ArgsList[-1] -match '^res://tests/(\w+_audit)\.tscn$') {
        $markerName = $Matches[1]
    }
    if ($BatchExpected.Count -gt 0) {
        $limitSec = [math]::Max($limitSec, 360)
    } elseif ($graphAudit) {
        $ArgsList = @("--headless", "--fixed-fps", "60", "--quit-after", "900", "--path", $script:RepoRoot, $ArgsList[-1])
    } elseif ($markerName) {
        $speed = if ($markerName -eq "npc_perf_audit") { @() } else { @("--fixed-fps", "60") }
        $ArgsList = @("--headless") + $speed + @("--path", $script:RepoRoot, $ArgsList[-1])
        $limitSec = [math]::Max($limitSec, 240)
    }
    if ($ArgsList[-1] -eq "res://tests/road_surface_audit.tscn") {
        $ArgsList += @("--", "--list")
    } elseif ("road_surface_audit" -in $BatchExpected) {
        $ArgsList += "--list"
    }
    if ($VerboseEngine) { $ArgsList = @("--verbose") + $ArgsList }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $GodotExe
    $psi.Arguments = (($ArgsList | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) -join ' ')
    $psi.WorkingDirectory = $script:RepoRoot
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $tmpAppData = Join-Path $runProfileRoot ([guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force -Path $tmpAppData | Out-Null
    $psi.EnvironmentVariables["APPDATA"] = $tmpAppData
    $psi.EnvironmentVariables["LOCALAPPDATA"] = $tmpAppData

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    return @{
        proc = $proc; sw = $sw; outTask = $outTask; errTask = $errTask; label = $Label
        limitSec = $limitSec; graphAudit = $graphAudit; markerName = $markerName
        batchExpected = $BatchExpected; engine = $null; peakBytes = [long]0
    }
}

function Sample-RunMemory($Run) {
    try {
        if (-not $Run.engine) {
            $child = Get-CimInstance Win32_Process -Filter "ParentProcessId=$($Run.proc.Id) AND Name LIKE 'Godot%'" -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($child) { $Run.engine = Get-Process -Id $child.ProcessId -ErrorAction SilentlyContinue }
        }
        $probe = if ($Run.engine) { $Run.engine } else { $Run.proc }
        $probe.Refresh()
        if ($probe.PeakWorkingSet64 -gt $Run.peakBytes) { $Run.peakBytes = $probe.PeakWorkingSet64 }
    } catch {}
}

function Complete-GodotHeadless($Run, [bool]$TimedOut = $false) {
    $proc = $Run.proc; $sw = $Run.sw; $outTask = $Run.outTask; $errTask = $Run.errTask
    $Label = $Run.label; $limitSec = $Run.limitSec; $graphAudit = $Run.graphAudit
    $markerName = $Run.markerName; $batchExpected = $Run.batchExpected
    if ($TimedOut) {
        Stop-GodotProcessTree $proc
        $sw.Stop()
        $elapsed = [math]::Round($sw.Elapsed.TotalSeconds, 2)
        $peakMb = [math]::Round($Run.peakBytes / 1MB, 1)
        try { $proc.Dispose() } catch {}
        Write-Host "FAIL [$Label]: TIMEOUT after ${limitSec}s (${elapsed}s, peak ${peakMb}MB)"
        try {
            if ([System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($outTask, $errTask), 5000)) {
                $lines = @(($outTask.Result + "`n" + $errTask.Result) -split "\r?\n" | Where-Object { $_ })
                @($lines | Select-String "^FAIL\b|SCRIPT ERROR|Assertion failed|Parse Error" | Select-Object -First 10) + @($lines | Select-Object -Last 10) | ForEach-Object { Write-Host "  $_" }
            }
        } catch {}
        return [PSCustomObject]@{ Ok = $false; Passed = @(); Failed = @($Label) }
    }

    $proc.WaitForExit()
    $sw.Stop()
    $elapsed = [math]::Round(($proc.ExitTime - $proc.StartTime).TotalSeconds, 2)
    Sample-RunMemory $Run
    $peakMb = [math]::Round($Run.peakBytes / 1MB, 1)
    $exitCode = $proc.ExitCode
    $proc.Dispose()

    $combined = ($outTask.GetAwaiter().GetResult() + "`n" + $errTask.GetAwaiter().GetResult())
    if ($ShowDiagnostics -or $VerboseEngine) {
        Write-Host "[$Label] exit=$exitCode"
        Write-Host $combined
    }
    $allLines = @($combined -split "\r?\n" | Where-Object { $_ -ne "" })
    $allLines | Where-Object { $_ -match '^\[(SURFACE|FEEL|TURN|ROLL)\]' } | ForEach-Object { Write-Host $_ }
    $errors = @($allLines | Select-String -Pattern "SCRIPT ERROR:|PARSE ERROR:|Parse Error:|Compile Error:|Assertion failed|Failed to load script|Failed loading resource|Resource file not found|Invalid get index|Invalid set index|Invalid call|Invalid assignment" | Select-Object -First 25)
    $passLines = @($allLines | Select-String -Pattern "^PASS\b")
    if ($errors -match "Could not find type|not declared in the current scope") {
        Write-Host "note [$Label]: a class_name added since Godot last scanned the project fails like this too (-Audit rescans first)"
    }

    if ($batchExpected.Count -gt 0) {
        $passed = @()
        $failed = @()
        $itemStatus = @{}
        foreach ($line in $allLines) {
            if ($line -match '^BATCH_ITEM\s+(\S+)\s+(PASS|FAIL)\s+(\d+)\s+(\S+)$') {
                $itemStatus[$Matches[1]] = [PSCustomObject]@{ Status = $Matches[2]; Code = [int]$Matches[3]; Time = $Matches[4] }
            }
        }
        $worldLine = $allLines | Where-Object { $_ -match '^BATCH_WORLD_READY\b' } | Select-Object -First 1
        foreach ($name in $batchExpected) {
            $st = $itemStatus[$name]
            $hasSkip = @($allLines | Where-Object { $_ -match "^SKIP $name\b" }).Count -gt 0
            if ($st -and $st.Status -eq "PASS" -and -not $hasSkip) {
                $passed += $name
            } else {
                $failed += $name
            }
        }
        $batchOk = ($failed.Count -eq 0 -and $errors.Count -eq 0 -and $exitCode -eq 0)
        if ($batchOk) {
            $extra = if ($worldLine) { ", $worldLine" } else { "" }
            Write-Host "PASS [$Label]: $($passed.Count)/$($batchExpected.Count) audits (${elapsed}s, peak ${peakMb}MB$extra)"
        } else {
            if ($failed.Count -eq 0) { $failed = @($Label) }
            Write-Host "FAIL [$Label]: $($passed.Count)/$($batchExpected.Count) passed, failed: $($failed -join ', ') (exit $exitCode, ${elapsed}s, peak ${peakMb}MB)"
            if ($errors.Count -gt 0) {
                $errors | ForEach-Object { Write-Host ("  " + $_.Line) }
            } else {
                $allLines | Select-String -Pattern "^FAIL\b|^SKIP\b|^BATCH_ITEM .* FAIL" | Select-Object -First 15 | ForEach-Object { Write-Host "  $($_.Line)" }
            }
        }
        return [PSCustomObject]@{ Ok = $batchOk; Passed = $passed; Failed = $failed }
    }

    if ($graphAudit -and -not ($allLines -match '^PASS road_graph_audit:')) {
        Write-Host "FAIL [$Label] missing road_graph_audit completion marker"
        $allLines | Select-Object -Last 10 | ForEach-Object { Write-Host "  $_" }
        return [PSCustomObject]@{ Ok = $false; Passed = @(); Failed = @($Label) }
    }
    if ($markerName -and -not ($allLines -match "^PASS $markerName\b")) {
        Write-Host "FAIL [$Label] no 'PASS $markerName' line (it failed, or stopped before its end)"
        $allLines | Select-String -Pattern "^FAIL\b|^COMPILE FAIL|Parse Error|Assertion failed" | Select-Object -First 10 | ForEach-Object { Write-Host "  $($_.Line)" }
        $allLines | Select-Object -Last 10 | ForEach-Object { Write-Host "  $_" }
        return [PSCustomObject]@{ Ok = $false; Passed = @(); Failed = @($Label) }
    }
    if ($markerName -and ($allLines -match "^SKIP $markerName\b")) {
        Write-Host "FAIL [$Label] an art file is missing, so part of it was not checked"
        $allLines | Select-String -Pattern "^SKIP\b" | Select-Object -First 10 | ForEach-Object { Write-Host "  $($_.Line)" }
        return [PSCustomObject]@{ Ok = $false; Passed = @(); Failed = @($Label) }
    }
    if ($errors.Count -gt 0 -or $exitCode -ne 0) {
        Write-Host "FAIL [$Label] (exit $exitCode, ${elapsed}s, peak ${peakMb}MB):"
        if ($errors.Count -gt 0) {
            $errors | ForEach-Object { Write-Host ("  " + $_.Line) }
        } else {
            $allLines | Select-Object -Last 15 | ForEach-Object { Write-Host "  $_" }
        }
        return [PSCustomObject]@{ Ok = $false; Passed = @(); Failed = @($Label) }
    }

    if ($passLines.Count -gt 0) {
        $passLines | ForEach-Object { Write-Host ("$($_.Line) (${elapsed}s, peak ${peakMb}MB)") }
    } else {
        Write-Host "PASS [$Label] (${elapsed}s, peak ${peakMb}MB)"
    }
    return [PSCustomObject]@{ Ok = $true; Passed = @($Label); Failed = @() }
}

function Wait-GodotHeadless($Run) {
    while (-not $Run.proc.WaitForExit(100)) {
        Sample-RunMemory $Run
        if ($Run.sw.Elapsed.TotalSeconds -ge $Run.limitSec) {
            return (Complete-GodotHeadless $Run $true).Ok
        }
    }
    return (Complete-GodotHeadless $Run $false).Ok
}

function Cleanup-TempAppData {
    if (Test-SafePath $runProfileRoot) {
        $profile = Get-Item -LiteralPath $runProfileRoot
        $tempRoot = (Get-Item -LiteralPath ([System.IO.Path]::GetTempPath())).FullName.TrimEnd('\', '/')
        if ($profile.Parent.FullName -eq $tempRoot -and
            $profile.Name -match '^neon-check-[0-9a-f]{32}$' -and
            -not ($profile.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            Remove-Item -LiteralPath $profile.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

$suiteSw = [System.Diagnostics.Stopwatch]::StartNew()
$launcherLock = Enter-GodotLauncher
try {
    if ($Scene) {
        if (-not (Invoke-GodotHeadless @("--headless", "--quit-after", "300", "--path", $script:RepoRoot, $Scene) $Scene)) { exit 1 }
        exit 0
    }

    if ($Audit -or $Fast -or $Area.Count -gt 0) {
        if (-not $SkipImport) {
            $imp = Invoke-GodotImport $GodotExe $script:RepoRoot 600 -ShowDiagnostics:$ShowDiagnostics
            foreach ($line in @($imp.bad)) { Write-Host "import: $line" }
            if ($imp.bad.Count) { exit 1 }
        }

        $table = Get-AuditTable
        $byName = @{}
        foreach ($r in $table) { $byName[$r.Name] = $r }
        $diskNames = @(Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot "tests") -Filter "*_audit.tscn" -File | Sort-Object Name | ForEach-Object BaseName)

        if ($Audit) {
            $missingFromTsv = @($diskNames | Where-Object { -not $byName.ContainsKey($_) })
            $missingFromDisk = @($table.Name | Where-Object { $_ -notin $diskNames })
            if ($missingFromTsv.Count -gt 0 -or $missingFromDisk.Count -gt 0) {
                Write-Host "FAIL [audits.tsv sync]: missing from tsv=[$($missingFromTsv -join ', ')] missing from disk=[$($missingFromDisk -join ', ')]"
                exit 1
            }
            $selected = @($diskNames)
        } elseif ($Fast) {
            $selected = @($table | Where-Object { $_.Mode -in @("batch_light", "light") } | ForEach-Object { $_.Name })
        } else {
            $areas = @($Area | ForEach-Object { $_ -split "[, ]+" } | Where-Object { $_ })
            $known = @($table | ForEach-Object { $_.Areas } | Sort-Object -Unique)
            foreach ($a in $areas) { if ($a -notin $known) { Write-Host "FAIL: no area '$a'. Areas: $($known -join ' ')"; exit 1 } }
            $selected = @($table | Where-Object { $_.When -eq "always" -or ($_.When -eq "area" -and @($_.Areas | Where-Object { $_ -in $areas }).Count -gt 0) } | ForEach-Object { $_.Name })
        }

        # Only run --check-only if compile_audit is not already in the run (compile_audit loads all scripts & scenes).
        if ("compile_audit" -notin $selected) {
            if (-not (Invoke-GodotHeadless @("--headless", "--quit", "--check-only", "--path", $script:RepoRoot) "check-only")) {
                exit 1
            }
        }

        # Build work queue: shared batches + standalone heavy + standalone light (solo runs last and alone).
        $batchLightList = @($selected | Where-Object { $byName[$_] -and $byName[$_].Mode -eq "batch_light" })
        $sharedIslandList = @($selected | Where-Object { $byName[$_] -and $byName[$_].Mode -eq "shared_island" })
        $heavyList = @($selected | Where-Object { $byName[$_] -and $byName[$_].Mode -eq "heavy" })
        $lightList = @($selected | Where-Object { (-not $byName[$_]) -or $byName[$_].Mode -eq "light" })
        $soloList = @($selected | Where-Object { $byName[$_] -and $byName[$_].Mode -eq "solo" })

        # Put slower heavy demo/traffic/world jobs first (LPT scheduling) so tail latency stays tiny.
        $slowHeavyOrder = @("demo_chase_audit", "traffic_parked_audit", "pedestrian_crossing_audit", "demo_escape_audit", "routine_audit", "demo_wanted_audit", "street_furniture_audit", "people_cast_audit")
        $heavyOrdered = @($slowHeavyOrder | Where-Object { $_ -in $heavyList }) + @($heavyList | Where-Object { $_ -notin $slowHeavyOrder })

        $heavyQueue = New-Object System.Collections.Generic.List[object]
        $lightQueue = New-Object System.Collections.Generic.List[object]

        if ($sharedIslandList.Count -ge 2) {
            # Put road_graph_audit last inside the shared island batch (it runs a temporary traffic soak).
            $orderedIsland = @($sharedIslandList | Where-Object { $_ -ne "road_graph_audit" }) + @($sharedIslandList | Where-Object { $_ -eq "road_graph_audit" })
            $argBatch = "--batch=" + ($orderedIsland -join ",")
            $heavyQueue.Add([PSCustomObject]@{
                Label = "shared_island ($($orderedIsland.Count))"
                Args  = @("--headless", "--fixed-fps", "60", "--path", $script:RepoRoot, "res://tests/batch_runner.tscn", "--", "--shared-world", $argBatch)
                Heavy = $true
                Limit = 480
                Batch = $orderedIsland
            })
        } else {
            foreach ($n in $sharedIslandList) {
                $heavyQueue.Add([PSCustomObject]@{
                    Label = $n
                    Args  = @("--headless", "--quit-after", "300", "--path", $script:RepoRoot, "res://tests/$n.tscn")
                    Heavy = $true; Limit = 0; Batch = @()
                })
            }
        }

        foreach ($n in $heavyOrdered) {
            $heavyQueue.Add([PSCustomObject]@{
                Label = $n
                Args  = @("--headless", "--quit-after", "300", "--path", $script:RepoRoot, "res://tests/$n.tscn")
                Heavy = $true; Limit = 0; Batch = @()
            })
        }

        if ($batchLightList.Count -ge 2) {
            # Split into 2 balanced halves when >= 20 so both run concurrently in ~20s wall clock.
            $chunks = if ($batchLightList.Count -ge 20) {
                $mid = [int][math]::Ceiling($batchLightList.Count / 2.0)
                @(@($batchLightList[0..($mid - 1)]), @($batchLightList[$mid..($batchLightList.Count - 1)]))
            } else {
                @(,$batchLightList)
            }
            $idx = 0
            foreach ($ch in $chunks) {
                $idx++
                $argBatch = "--batch=" + ($ch -join ",")
                $lightQueue.Add([PSCustomObject]@{
                    Label = "batch_light_$idx ($($ch.Count))"
                    Args  = @("--headless", "--fixed-fps", "60", "--path", $script:RepoRoot, "res://tests/batch_runner.tscn", "--", $argBatch)
                    Heavy = $false; Limit = 360; Batch = $ch
                })
            }
        } else {
            foreach ($n in $batchLightList) {
                $lightQueue.Add([PSCustomObject]@{
                    Label = $n
                    Args  = @("--headless", "--quit-after", "300", "--path", $script:RepoRoot, "res://tests/$n.tscn")
                    Heavy = $false; Limit = 0; Batch = @()
                })
            }
        }

        foreach ($n in $lightList) {
            $lightQueue.Add([PSCustomObject]@{
                Label = $n
                Args  = @("--headless", "--quit-after", "300", "--path", $script:RepoRoot, "res://tests/$n.tscn")
                Heavy = $false; Limit = 0; Batch = @()
            })
        }

        # Rolling worker pool: at most $Jobs total and at most $HeavyJobs heavy concurrently.
        $maxTotal = 1
        $maxHeavy = 1
        $active = New-Object System.Collections.Generic.List[object]
        $allPassed = New-Object System.Collections.Generic.List[string]
        $allFailed = New-Object System.Collections.Generic.List[string]

        while ($heavyQueue.Count -gt 0 -or $lightQueue.Count -gt 0 -or $active.Count -gt 0) {
            while ($active.Count -lt $maxTotal) {
                $curHeavy = @($active | Where-Object { $_.Heavy }).Count
                $nextJob = $null
                if ($heavyQueue.Count -gt 0 -and $curHeavy -lt $maxHeavy) {
                    $nextJob = $heavyQueue[0]; $heavyQueue.RemoveAt(0)
                } elseif ($lightQueue.Count -gt 0) {
                    $nextJob = $lightQueue[0]; $lightQueue.RemoveAt(0)
                } else {
                    break
                }
                $run = Start-GodotHeadless $nextJob.Args $nextJob.Label $nextJob.Limit $nextJob.Batch
                $active.Add([PSCustomObject]@{ Run = $run; Heavy = $nextJob.Heavy })
            }

            Start-Sleep -Milliseconds 100
            for ($i = $active.Count - 1; $i -ge 0; $i--) {
                $entry = $active[$i]
                $r = $entry.Run
                if ($r.proc.HasExited) {
                    $res = Complete-GodotHeadless $r $false
                    foreach ($p in $res.Passed) { $allPassed.Add($p) }
                    foreach ($f in $res.Failed) { $allFailed.Add($f) }
                    $active.RemoveAt($i)
                } else {
                    Sample-RunMemory $r
                    if ($r.sw.Elapsed.TotalSeconds -ge $r.limitSec) {
                        $res = Complete-GodotHeadless $r $true
                        foreach ($p in $res.Passed) { $allPassed.Add($p) }
                        foreach ($f in $res.Failed) { $allFailed.Add($f) }
                        $active.RemoveAt($i)
                    }
                }
            }
        }

        foreach ($n in $soloList) {
            $run = Start-GodotHeadless @("--headless", "--path", $script:RepoRoot, "res://tests/$n.tscn") $n 240
            while (-not $run.proc.WaitForExit(100)) {
                Sample-RunMemory $run
                if ($run.sw.Elapsed.TotalSeconds -ge $run.limitSec) {
                    $res = Complete-GodotHeadless $run $true
                    foreach ($f in $res.Failed) { $allFailed.Add($f) }
                    $run = $null; break
                }
            }
            if ($run) {
                $res = Complete-GodotHeadless $run $false
                foreach ($p in $res.Passed) { $allPassed.Add($p) }
                foreach ($f in $res.Failed) { $allFailed.Add($f) }
            }
        }

        $suiteSw.Stop()
        $totSec = [math]::Round($suiteSw.Elapsed.TotalSeconds, 1)
        Write-Host "SUMMARY: $($allPassed.Count) passed, $($allFailed.Count) failed (selected $($selected.Count), ${totSec}s)"
        if ($allFailed.Count -gt 0) {
            Write-Host "FAILED AUDITS: $($allFailed -join ', ')"
            exit 1
        }
        exit 0
    }

    # Default (no flags): fast boot + compile_audit.
    $bootOk = Invoke-GodotHeadless @("--headless", "--quit", "--check-only", "--path", $script:RepoRoot) "check-only"
    $compile = Start-GodotHeadless @("--headless", "--quit-after", "5", "--path", $script:RepoRoot, "res://tests/compile_audit.tscn") "compile_audit"
    $compile.markerName = "compile_audit"
    $compile.limitSec = [math]::Max($TimeoutSec, 240)
    $compileOk = Wait-GodotHeadless $compile
    if (-not ($bootOk -and $compileOk)) { exit 1 }
} finally {
    try { Cleanup-TempAppData } finally { Exit-GodotLauncher $launcherLock }
}
