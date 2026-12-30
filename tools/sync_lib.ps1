<#
.SYNOPSIS
One-command deterministic sync from external 3D model library into assets/.
Copies new/updated GLBs, catalogs, and INDEX.tsv files without importing PNG contact sheets.
Usage:
  .\tools\sync_lib.cmd
#>
param(
    [string]$LibRoot = (Join-Path $env:USERPROFILE "Desktop\Raw Game 3D models")
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"

if (-not (Test-Path -LiteralPath $LibRoot)) {
    Write-Error "Library folder not found or blocked by sandbox: $LibRoot (run with BypassSandbox: true if inside agent sandbox)."
    exit 1
}

$AssetsDir = Join-Path $script:RepoRoot "assets"
$categories = @("vehicles", "weapons", "wildlife", "buildings", "props_env")

foreach ($cat in $categories) {
    $src = Join-Path $LibRoot $cat
    $dst = Join-Path $AssetsDir $cat
    if (-not (Test-Path -LiteralPath $src)) {
        Write-Output "SKIP (missing in Lib): $cat"
        continue
    }
    New-Item -ItemType Directory -Path $dst -Force | Out-Null
    # Robocopy: copy newer/missing GLBs, TSVs, and JSONs; skip thumbs/snapshots/blend backups
    $rcArgs = @(
        $src, $dst,
        "*.glb", "*.tsv", "*.json",
        "/E", "/XO", "/NFL", "/NDL", "/NJH", "/NJS", "/NP",
        "/XD", "inventory_snapshots", "thumbs", "__pycache__", ".staging*", "glb_lossless_webp", "lods", "unity"
    )
    & robocopy @rcArgs | Out-Null
    if ($LASTEXITCODE -ge 8) {
        Write-Error "robocopy failed for $cat (exit $LASTEXITCODE)"
        exit 1
    }
    $tsv = Join-Path $dst "INDEX.tsv"
    $count = if (Test-Path -LiteralPath $tsv) { (Get-Content -LiteralPath $tsv).Count - 1 } else { (Get-ChildItem -LiteralPath $dst -Recurse -Filter "*.glb" -File).Count }
    Write-Output "SYNCED $cat -> $count indexed items"
}

# Remove duplicate ARSENAL_128_MANIFEST copies if re-copied
Remove-Item (Join-Path $AssetsDir "weapons/extras/ARSENAL_128_MANIFEST.json") -Force -ErrorAction SilentlyContinue
Write-Output "DONE: Run .\tools\rebuild_indexes.cmd next."
