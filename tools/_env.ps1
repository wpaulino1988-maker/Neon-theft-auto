# Shared binary resolver for Neon-theft-auto Windows PowerShell tools.
# Dot-source from tools/*.ps1: . "$PSScriptRoot\_env.ps1"

$script:RepoRoot = Split-Path -Parent $PSScriptRoot

function Test-SafePath([string]$p) {
    if (-not $p) { return $false }
    try { return (Test-Path -LiteralPath $p -ErrorAction SilentlyContinue) } catch { return $false }
}

function Resolve-GodotConsole([string]$Explicit = $env:GODOT) {
    if (Test-SafePath $Explicit) { return $Explicit }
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
function Invoke-FpsGate([string]$Exe, [string]$Root, [string]$Q, [string]$R, [int]$Timeout, [string]$Police = "calm", [int]$Seed = 41729) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = "--path `"$Root`" res://tests/fps_gate.tscn -- --gate-quality=$Q --gate-res=$R --gate-police=$Police --gate-seed=$Seed"
    $psi.WorkingDirectory = $Root
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit($Timeout * 1000)) {
        try { $proc.Kill() } catch {}
        return @{ code = 1; lines = @("FPS_GATE FAIL: timeout after ${Timeout}s") }
    }
    $all = ($outTask.GetAwaiter().GetResult() + "`n" + $errTask.GetAwaiter().GetResult()) -split "\r?\n"
    $bad = "Could not find type|Failed to load script|Parse Error|Compile Error"
    $keep = @($all | Where-Object { $_ -match "^FPS_GATE|SCRIPT ERROR|resources? still in use|$bad" } | Select-Object -First 60)
    $invalid = @($all | Where-Object { $_ -match $bad }).Count -gt 0
    # The graphics driver refused memory: models lose meshes or materials and every frame logs errors.
    $gpu = @($all | Where-Object { $_ -match "VkResult error|Can't create buffer of size|CreateResource failed with error" }).Count
    return @{ code = $proc.ExitCode; lines = $keep; invalid = $invalid; gpuErrors = $gpu }
}

# Rescans scripts and imports for the checkout in $Root (headless editor, then quits).
function Invoke-GodotImport([string]$Exe, [string]$Root, [int]$Timeout) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = "--headless --path `"$Root`" --import"
    $psi.WorkingDirectory = $Root
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit($Timeout * 1000)) {
        try { $proc.Kill() } catch {}
        return @{ bad = @("import timed out after ${Timeout}s") }
    }
    $all = ($outTask.GetAwaiter().GetResult() + "`n" + $errTask.GetAwaiter().GetResult()) -split "\r?\n"
    return @{ bad = @($all | Where-Object { $_ -match "Parse Error|Failed to load script|Could not find type" } | Select-Object -Unique -First 5) }
}
