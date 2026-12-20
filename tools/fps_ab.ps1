<#
.SYNOPSIS
Old vs new frame-rate comparison with the same FPS gate and the same settings.
Runs tests/fps_gate.tscn on two commits, alternating (old, new, new, old by default),
and prints the exact commit before each run. Defaults: old = 14da67c (main before the
2026-12-19 overhaul), new = origin/main. The gate files are copied from origin/main,
and used for both commits (even where a commit has its own older gate), so both are
measured with the same tool. -Police calm|chase|live (default calm) as in fps_gate.
Needs a clean working tree. Returns to the branch you started on when done.
  .\tools\fps_ab.cmd                         # Low, 1600x900 (the P1.2 benchmark)
  .\tools\fps_ab.cmd -Quality own            # your own saved settings
  .\tools\fps_ab.cmd -Old abc1234 -New def5678
Output is also saved to build\fps_ab.log.
#>
param(
    [string]$GodotPath = $env:GODOT,
    [string]$Quality = "low",
    [string]$Res = "1600x900",
    [string]$Old = "14da67c",
    [string]$New = "origin/main",
    [int]$Rounds = 2,
    [ValidateSet("calm", "chase", "live")][string]$Police = "calm"
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"
$GodotExe = Resolve-GodotConsole $GodotPath
if (-not $GodotExe) { Write-Error "Godot console executable not found. Set `$env:GODOT."; exit 1 }
$root = $script:RepoRoot
Push-Location $root
$log = New-Object System.Collections.Generic.List[string]
function Say([string]$s) { Write-Host $s; $log.Add($s) }
$start = (git rev-parse --abbrev-ref HEAD).Trim()
try {
    if (git status --porcelain --untracked-files=no) {
        Say "FPS_AB stop: the working tree has changes. Run 'git checkout -- .' and try again."
        exit 1
    }
    git fetch --quiet origin main
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "nta_fps_ab"
    [void][IO.Directory]::CreateDirectory($tmp)
    foreach ($f in @("fps_gate.gd", "fps_gate.tscn")) {
        $text = (git show "origin/main:tests/$f") -join "`n"
        [IO.File]::WriteAllText((Join-Path $tmp $f), $text + "`n", (New-Object System.Text.UTF8Encoding($false)))
    }
    $order = @()
    for ($i = 1; $i -le $Rounds; $i++) {
        if ($i % 2 -eq 1) { $order += @("old", "new") } else { $order += @("new", "old") }
    }
    $n = 0
    foreach ($which in $order) {
        $n++
        $ref = if ($which -eq "old") { $Old } else { $New }
        git checkout --quiet --detach $ref
        $created = @()
        $replaced = @()
        foreach ($f in @("fps_gate.gd", "fps_gate.tscn")) {
            $dst = Join-Path $root "tests\$f"
            if (git ls-files "tests/$f") { $replaced += "tests/$f" } else { $created += $dst }
            Copy-Item -LiteralPath (Join-Path $tmp $f) -Destination $dst -Force
        }
        $commit = (git rev-parse --short HEAD).Trim()
        Say ""
        Say "FPS_AB run $n of $($order.Count): $which commit=$commit quality=$Quality res=$Res police=$Police"
        # Each checkout has its own script classes; without a rescan Godot keeps the other
        # checkout's class cache and main.gd fails to load (no player, traffic or police).
        $imp = Invoke-GodotImport $GodotExe $root 600
        if ($imp.bad.Count) { $imp.bad | ForEach-Object { Say "  [$which $commit] import: $_" } }
        $r = Invoke-FpsGate $GodotExe $root $Quality $Res 300 $Police
        $r.lines | ForEach-Object { Say "  [$which $commit] $_" }
        if ($r.invalid) { Say "  [$which $commit] FPS_AB INVALID: a script failed to load, so this run did not measure the real game" }
        foreach ($c in $created) { Remove-Item -LiteralPath $c -Force -ErrorAction SilentlyContinue }
        if ($replaced.Count) { git checkout --quiet -- $replaced }
    }
} finally {
    git checkout --quiet $start
    [void](Invoke-GodotImport $GodotExe $root 600)
    $buildDir = Join-Path $root "build"
    [void][IO.Directory]::CreateDirectory($buildDir)
    [IO.File]::WriteAllLines((Join-Path $buildDir "fps_ab.log"), $log)
    Say ""
    Say "FPS_AB done, back on $start. Log: build\fps_ab.log"
    Pop-Location
}
