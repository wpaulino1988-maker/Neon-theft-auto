# Shared binary resolver for Neon-theft-auto Windows PowerShell tools.
# Dot-source from tools/*.ps1: . "$PSScriptRoot\_env.ps1"

$script:RepoRoot = Split-Path -Parent $PSScriptRoot

function Test-SafePath([string]$p) {
    if (-not $p) { return $false }
    try { return (Test-Path -LiteralPath $p -ErrorAction SilentlyContinue) } catch { return $false }
}

function Resolve-GodotConsole([string]$Explicit = $env:GODOT) {
    if (Test-SafePath $Explicit) { return $Explicit }
    $pinned = Join-Path $script:RepoRoot ".godot\bin\Godot_v4.8-stable_win64_console.exe"
    if (Test-SafePath $pinned) { return $pinned }
    $cmd = Get-Command "Godot*_console.exe", "godot*_console.exe", "godot4", "godot" -ErrorAction SilentlyContinue |
        Where-Object { $_.Source -and (Test-SafePath $_.Source) } |
        Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    $searchDirs = @(
        "$script:RepoRoot\.godot\bin",
        "C:\Godot",
        "C:\Tools\Godot",
        "$env:LOCALAPPDATA\Programs\Godot",
        "$env:USERPROFILE\scoop\apps\godot\current"
    )
    foreach ($d in $searchDirs) {
        if (Test-SafePath $d) {
            try {
                $found = Get-ChildItem -LiteralPath $d -Filter "Godot*_console.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($found) { return $found.FullName }
            } catch {}
        }
    }
    $dlDir = "$env:USERPROFILE\Downloads"
    if (Test-SafePath $dlDir) {
        try {
            $found = Get-ChildItem -LiteralPath $dlDir -Filter "Godot*_console.exe" -File -Recurse -Depth 2 -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) { return $found.FullName }
        } catch {}
    }
    return $null
}

function Resolve-RealPython {
    $candidates = Get-Command "python", "py", "python3" -All -ErrorAction SilentlyContinue |
        Where-Object { $_.Source -and ($_.Source -notmatch "WindowsApps") -and (Test-SafePath $_.Source) }
    if ($candidates) { return ($candidates | Select-Object -First 1).Source }
    $fallbacks = @(
        "$env:LOCALAPPDATA\Programs\Python\Python313\python.exe",
        "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe",
        "$env:LOCALAPPDATA\Programs\Python\Python311\python.exe",
        "C:\Python313\python.exe",
        "C:\Python312\python.exe"
    )
    foreach ($p in $fallbacks) {
        if (Test-SafePath $p) { return $p }
    }
    return $null
}

# Runs tests/fps_gate.tscn once and returns @{ code; lines } (FPS_GATE and error lines).
function New-IsolatedGodotProfile([System.Diagnostics.ProcessStartInfo]$StartInfo) {
    $path = Join-Path ([IO.Path]::GetTempPath()) ("neon-launch-" + [guid]::NewGuid().ToString("N"))
    [void][IO.Directory]::CreateDirectory($path)
    $StartInfo.EnvironmentVariables["APPDATA"] = $path
    $StartInfo.EnvironmentVariables["LOCALAPPDATA"] = $path
    return $path
}

function Remove-IsolatedGodotProfile([string]$Path) {
    $profile = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    $temp = (Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\', '/')
    if ($profile -and $profile.Parent.FullName -eq $temp -and
        $profile.Name -match '^neon-launch-[0-9a-f]{32}$' -and
        -not ($profile.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Remove-Item -LiteralPath $profile.FullName -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Enter-GodotLauncher {
    # Windows PowerShell needs pwsh for tree termination. Check before starting Godot.
    if ($PSVersionTable.PSVersion.Major -lt 7) {
        $script:TreeShell = (Get-Command pwsh.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
        if (-not $script:TreeShell) { throw "Godot launch requires PowerShell 7 (pwsh.exe) on PATH for timeout cleanup." }
    }
    $lock = [Threading.Mutex]::new($false, "Local\NeonTheftAutoGodotLauncher")
    $locked = $false
    try {
        try { $locked = $lock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked = $true }
        if (-not $locked -or (Get-Process -Name 'Godot*' -ErrorAction SilentlyContinue)) {
            throw "Another Godot run is active. Close it before launching."
        }
        return $lock
    } catch {
        if ($locked) { $lock.ReleaseMutex() }
        $lock.Dispose()
        throw
    }
}

function Exit-GodotLauncher([Threading.Mutex]$Lock) {
    $Lock.ReleaseMutex()
    $Lock.Dispose()
}

function Stop-GodotProcessTree([Diagnostics.Process]$Process) {
    if ($Process.HasExited) { return }
    if ($PSVersionTable.PSVersion.Major -ge 7) {
        $Process.Kill($true)
    } else {
        # Verify the PID still belongs to this launch.
        $started = $Process.StartTime.ToUniversalTime().Ticks
        & $script:TreeShell -NoProfile -NonInteractive -Command {
            param($targetId, $ticks)
            $ErrorActionPreference = 'Stop'
            $target = [Diagnostics.Process]::GetProcessById([int]$targetId)
            if ($target.StartTime.ToUniversalTime().Ticks -ne [long]$ticks) { throw 'Process identity changed' }
            $target.Kill($true)
        } -Args $Process.Id, $started
        if ($LASTEXITCODE -ne 0 -and -not $Process.HasExited) {
            throw "Could not terminate Godot process tree for PID $($Process.Id)"
        }
    }
    if (-not $Process.WaitForExit(5000)) { throw "Godot PID $($Process.Id) did not exit" }
}

function Invoke-IsolatedGodotProcess([System.Diagnostics.ProcessStartInfo]$StartInfo, [int]$Timeout) {
    $lock = Enter-GodotLauncher
    $proc = $null
    try {
        $proc = [System.Diagnostics.Process]::Start($StartInfo)
        $outTask = $proc.StandardOutput.ReadToEndAsync()
        $errTask = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit($Timeout * 1000)) {
            # The console host launches the engine as a child. Wait for both
            # redirected streams to close before releasing the temporary profile.
            Stop-GodotProcessTree $proc
            if (-not [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($outTask, $errTask), 5000)) {
                throw "Godot timeout cleanup incomplete for PID $($proc.Id)"
            }
            return @{ code = 1; timedOut = $true; stdout = ""; stderr = "" }
        }
        return @{ code = $proc.ExitCode; timedOut = $false; stdout = $outTask.Result; stderr = $errTask.Result }
    } finally {
        if ($proc) { $proc.Dispose() }
        Exit-GodotLauncher $lock
    }
}

function Invoke-FpsGate([string]$Exe, [string]$Root, [string]$Q, [string]$R, [int]$Timeout, [string]$Police = "calm", [int]$Seed = 41729, [bool]$Flight = $false) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = "--path `"$Root`" res://tests/fps_gate.tscn -- --gate-quality=$Q --gate-res=$R --gate-police=$Police --gate-seed=$Seed"
    if ($Flight) {
        $psi.Arguments = "--windowed --resolution $R " + $psi.Arguments + " --gate-flight"
        if ($env:NEON_FLIGHT_TRACE) { $psi.Arguments = "--verbose --log-file `"$env:NEON_FLIGHT_TRACE`" " + $psi.Arguments }
    }
    $psi.WorkingDirectory = $Root
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $profile = New-IsolatedGodotProfile $psi
    try {
        if ($Q -eq "own") {
            $relativeSettings = "Godot\app_userdata\FreeRoam Base World\settings.json"
            $settings = Join-Path ([Environment]::GetFolderPath("ApplicationData")) $relativeSettings
            if (Test-SafePath $settings) {
                $target = Join-Path $profile $relativeSettings
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
                [IO.File]::Copy($settings, $target)
            }
        }
        $result = Invoke-IsolatedGodotProcess $psi $Timeout
    } finally {
        Remove-IsolatedGodotProfile $profile
    }
    if ($result.timedOut) {
        return @{ code = 1; lines = @("FPS_GATE FAIL: timeout after ${Timeout}s") }
    }
    $all = ($result.stdout + "`n" + $result.stderr) -split "\r?\n"
    $bad = "Could not find type|Failed to load script|Parse Error|Compile Error"
    $keep = @($all | Where-Object { $_ -match "^FPS_GATE|ERROR:|SCRIPT ERROR|resources? still in use|$bad" } | Select-Object -First 60)
    $invalid = @($all | Where-Object { $_ -match ("^ERROR:|SCRIPT ERROR|" + $bad) }).Count -gt 0
    # The graphics driver refused memory: models lose meshes or materials and every frame logs errors.
    $gpu = @($all | Where-Object { $_ -match "VkResult error|Can't create buffer of size|CreateResource failed with error" }).Count
    return @{ code = $result.code; lines = $keep; invalid = $invalid; gpuErrors = $gpu }
}

# Rescans scripts and imports for the checkout in $Root (headless editor, then quits).
function Invoke-GodotImport([string]$Exe, [string]$Root, [int]$Timeout, [switch]$ShowDiagnostics) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = "--headless --path `"$Root`" --import"
    $psi.WorkingDirectory = $Root
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $profile = New-IsolatedGodotProfile $psi
    try {
        $result = Invoke-IsolatedGodotProcess $psi $Timeout
    } finally {
        Remove-IsolatedGodotProfile $profile
    }
    if ($ShowDiagnostics) {
        Write-Host "[import] exit=$($result.code) timedOut=$($result.timedOut)"
        Write-Host $result.stdout
        Write-Host $result.stderr
    }
    if ($result.timedOut) {
        return @{ bad = @("import timed out after ${Timeout}s") }
    }
    $all = ($result.stdout + "`n" + $result.stderr) -split "\r?\n"
    if ($result.code -ne 0) {
        return @{ bad = @("import exited with code $($result.code)") + @($all | Where-Object { $_ -match 'ERROR' } | Select-Object -First 5) }
    }
    return @{ bad = @($all | Where-Object { $_ -match "Parse Error|Failed to load script|Could not find type" } | Select-Object -Unique -First 5) }
}
