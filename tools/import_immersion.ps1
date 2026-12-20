$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_env.ps1"
$exe = Resolve-GodotConsole $env:GODOT
if (-not $exe) { throw 'Godot console executable missing.' }
if (Get-Process -Name 'Godot*' -ErrorAction SilentlyContinue) { throw 'Close Godot before importing.' }
Set-Location -LiteralPath $script:RepoRoot
$items = Import-Csv "$PSScriptRoot\immersion_manifest.txt"
$sha = [Security.Cryptography.SHA256]::Create()
foreach ($item in $items) {
    $digest = $sha.ComputeHash([IO.File]::ReadAllBytes((Join-Path $script:RepoRoot $item.path)))
    if ([BitConverter]::ToString($digest).Replace("-", "") -ne $item.sha256) { throw "File differs from pack: $($item.path)" }
}
& $exe --headless --path $script:RepoRoot --import
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$env:DEMO_STAGE = "check"
& $exe --headless --path $script:RepoRoot --script res://tests/immersion_check.gd
exit $LASTEXITCODE
