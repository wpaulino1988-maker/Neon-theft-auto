<#
.SYNOPSIS
Headless Godot 4.7 verification helper for Neon-theft-auto.
Usage:
  .\tools\check.ps1                          # Fast --check-only GDScript parse check
  .\tools\check.ps1 -Audit                   # Run all headless world/physics/movement audit scenes
  .\tools\check.ps1 -Scene res://tests/world_collision_audit.tscn
#>
param(
    [string]$GodotPath = $env:GODOT,
    [switch]$Audit,
    [string]$Scene = "",
    [int]$TimeoutSec = 60
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"

$GodotExe = Resolve-GodotConsole $GodotPath
if (-not $GodotExe) {
    Write-Error "Godot console executable not found. Set `$env:GODOT to Godot_*_console.exe (never the GUI .exe)."
    exit 1
}

function Invoke-GodotHeadless([string[]]$ArgsList, [string]$Label) {
    # Let the 600-physics-frame traffic soak finish before the frame cap.
    $graphAudit = $ArgsList[-1] -eq "res://tests/road_graph_audit.tscn"
    $limitSec = $TimeoutSec
    # Audits that print their own "PASS <name>" line run to their end (no 300-frame cap, which
    # cut police_pursuit_audit and staff_npc_audit off while still reporting a pass) and must
    # print that line. Audits without one keep the old frame cap.
    $markerName = ""
    if ($ArgsList[-1] -match '^res://tests/(\w+_audit)\.tscn$') {
        $auditName = $Matches[1]
        $auditGd = Join-Path $script:RepoRoot "tests\$auditName.gd"
        if ((Test-Path -LiteralPath $auditGd) -and (Select-String -LiteralPath $auditGd -SimpleMatch -Pattern "PASS $auditName" -Quiet)) {
            $markerName = $auditName
        }
    }
    if ($graphAudit) {
        $ArgsList = @("--headless", "--fixed-fps", "60", "--quit-after", "900", "--path", $script:RepoRoot, $ArgsList[-1])
    } elseif ($markerName) {
        $ArgsList = @("--headless", "--path", $script:RepoRoot, $ArgsList[-1])
        $limitSec = [math]::Max($TimeoutSec, 240)
    }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $GodotExe
    $psi.Arguments = (($ArgsList | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) -join ' ')
    $psi.WorkingDirectory = $script:RepoRoot
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $tmpAppData = Join-Path ([System.IO.Path]::GetTempPath()) "neon_godot_appdata"
    if (-not (Test-SafePath $tmpAppData)) {
        New-Item -ItemType Directory -Force -Path $tmpAppData | Out-Null
    }
    $psi.EnvironmentVariables["APPDATA"] = $tmpAppData

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()

    $peakBytes = [long]0
    $engine = $null  # *_console.exe is only a launcher: measure the engine it starts
    while (-not $proc.WaitForExit(100)) {
        try {
            if (-not $engine) {
                $child = Get-CimInstance Win32_Process -Filter "ParentProcessId=$($proc.Id) AND Name LIKE 'Godot%'" | Select-Object -First 1
                if ($child) { $engine = Get-Process -Id $child.ProcessId -ErrorAction SilentlyContinue }
            }
            $probe = if ($engine) { $engine } else { $proc }
            $probe.Refresh()
            if ($probe.PeakWorkingSet64 -gt $peakBytes) { $peakBytes = $probe.PeakWorkingSet64 }
        } catch {}
        if ($sw.Elapsed.TotalSeconds -ge $limitSec) {
            try { $proc.Kill(); [void]$proc.WaitForExit(5000) } catch {}
            $sw.Stop()
            $elapsed = [math]::Round($sw.Elapsed.TotalSeconds, 2)
            $peakMb = [math]::Round($peakBytes / 1MB, 1)
            try { $proc.Dispose() } catch {}
            Write-Host "FAIL [$Label]: TIMEOUT after ${limitSec}s (${elapsed}s, peak ${peakMb}MB)"
            try {
                if ([System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($outTask, $errTask), 5000)) {
                    $lines = @(($outTask.Result + "`n" + $errTask.Result) -split "\r?\n" | Where-Object { $_ })
                    @($lines | Select-String "^FAIL\b|SCRIPT ERROR|Assertion failed|Parse Error" | Select-Object -First 10) + @($lines | Select-Object -Last 10) | ForEach-Object { Write-Host "  $_" }
                }
            } catch {}
            return $false
        }
    }
    $proc.WaitForExit()
    $sw.Stop()
    $elapsed = [math]::Round($sw.Elapsed.TotalSeconds, 2)
    try {
        $proc.Refresh()
        if ($proc.PeakWorkingSet64 -gt $peakBytes) { $peakBytes = $proc.PeakWorkingSet64 }
    } catch {}
    $peakMb = [math]::Round($peakBytes / 1MB, 1)
    $exitCode = $proc.ExitCode
    $proc.Dispose()

    $combined = ($outTask.GetAwaiter().GetResult() + "`n" + $errTask.GetAwaiter().GetResult())
    $allLines = @($combined -split "\r?\n" | Where-Object { $_ -ne "" })
    $errors = @($allLines | Select-String -Pattern "SCRIPT ERROR:|PARSE ERROR:|Parse Error:|Compile Error:|Assertion failed|Failed to load script|Invalid get index|Invalid set index|Invalid call|Invalid assignment" | Select-Object -First 25)
    $passLines = @($allLines | Select-String -Pattern "^PASS\b")

    if ($graphAudit -and -not ($allLines -match '^PASS road_graph_audit:')) {
        Write-Host "FAIL [$Label] missing road_graph_audit completion marker"
        $allLines | Select-Object -Last 10 | ForEach-Object { Write-Host "  $_" }
        return $false
    }
    if ($markerName -and -not ($allLines -match "^PASS $markerName\b")) {
        Write-Host "FAIL [$Label] no 'PASS $markerName' line (it failed, or stopped before its end)"
        # Its own FAIL line is on stdout, which the last lines (stderr) would hide.
        $allLines | Select-String -Pattern "^FAIL\b|Assertion failed" | Select-Object -First 5 | ForEach-Object { Write-Host "  $($_.Line)" }
        $allLines | Select-Object -Last 10 | ForEach-Object { Write-Host "  $_" }
        return $false
    }
    if ($errors.Count -gt 0 -or $exitCode -ne 0) {
        Write-Host "FAIL [$Label] (exit $exitCode, ${elapsed}s, peak ${peakMb}MB):"
        if ($errors.Count -gt 0) {
            $errors | ForEach-Object { Write-Host ("  " + $_.Line) }
        } else {
            $allLines | Select-Object -Last 15 | ForEach-Object { Write-Host "  $_" }
        }
        return $false
    }

    if ($passLines.Count -gt 0) {
        $passLines | ForEach-Object { Write-Host ("$($_.Line) (${elapsed}s, peak ${peakMb}MB)") }
    } else {
        Write-Host "PASS [$Label] (${elapsed}s, peak ${peakMb}MB)"
    }
    return $true
}

function Cleanup-TempAppData {
    $tmpAppData = Join-Path ([System.IO.Path]::GetTempPath()) "neon_godot_appdata"
    if (Test-SafePath $tmpAppData) {
        Remove-Item -LiteralPath $tmpAppData -Recurse -Force -ErrorAction SilentlyContinue
    }
}

try {
    if ($Scene) {
        if (-not (Invoke-GodotHeadless @("--headless", "--quit-after", "300", "--path", $script:RepoRoot, $Scene) $Scene)) { exit 1 }
        exit 0
    }

    if ($Audit) {
        # Rescan first: after a pull, a new class_name script (e.g. RoadblockPlanner) is missing
        # from .godot's class cache until Godot rescans, and every script that uses it then
        # fails with "not declared in the current scope". Same rescan fps_ab.ps1 does.
        $imp = Invoke-GodotImport $GodotExe $script:RepoRoot 600
        foreach ($line in @($imp.bad)) { Write-Host "import: $line" }
        if (-not (Invoke-GodotHeadless @("--headless", "--quit", "--check-only", "--path", $script:RepoRoot) "check-only")) {
            exit 1
        }
        $auditScenes = Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot "tests") -Filter "*_audit.tscn" -File | Sort-Object Name
        $allOk = $true
        foreach ($scn in $auditScenes) {
            $resPath = "res://tests/$($scn.Name)"
            if (-not (Invoke-GodotHeadless @("--headless", "--quit-after", "300", "--path", $script:RepoRoot, $resPath) $scn.BaseName)) {
                $allOk = $false
            }
        }
        if (-not $allOk) { exit 1 }
        exit 0
    }

    if (-not (Invoke-GodotHeadless @("--headless", "--quit", "--check-only", "--path", $script:RepoRoot) "check-only")) {
        exit 1
    }
} finally {
    Cleanup-TempAppData
}
