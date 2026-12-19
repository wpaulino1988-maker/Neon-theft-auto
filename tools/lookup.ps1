<#
.SYNOPSIS
Low-token single-record lookup helper for Neon-theft-auto.
Usage:
  .\tools\lookup.ps1 vehicle <id_or_pattern>   # Prints exact vehicle + wheel_sockets without reading 53KB JSON
  .\tools\lookup.ps1 weapon  <id_or_pattern>   # Prints merged gun + sockets + audio + muzzle flash profile
  .\tools\lookup.ps1 world   <id_or_pattern>   # Searches WORLD_INDEX.tsv (districts, hero POIs, landmarks)
  .\tools\lookup.ps1 code    <id_or_pattern>   # Searches CODE_INDEX.tsv (scripts, classes, signals, funcs:line)
  .\tools\lookup.ps1 audio   <id_or_pattern>   # Searches assets/audio/INDEX.tsv
#>
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet("vehicle", "weapon", "world", "code", "audio", "wheel", "wildlife", "building", "prop")]
    [string]$Domain,

    [Parameter(Mandatory = $true, Position = 1)]
    [string]$Query
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"

function Search-Tsv([string]$RelPath, [string]$Pattern, [int]$Limit = 20) {
    $p = Join-Path $script:RepoRoot $RelPath
    if (-not (Test-Path -LiteralPath $p)) { Write-Error "Missing index: $RelPath (run .\tools\sync_lib.cmd first if importing new models)"; exit 1 }
    $lines = @(Get-Content -LiteralPath $p -Encoding UTF8)
    Write-Output $lines[0]
    $matches = $lines | Select-Object -Skip 1 | Where-Object { $_ -match $Pattern } | Select-Object -First $Limit
    if (-not $matches) { Write-Output "(no matches for '$Pattern' in $RelPath)" }
    else { $matches | ForEach-Object { Write-Output $_ } }
}

switch ($Domain) {
    "code"     { Search-Tsv "CODE_INDEX.tsv" $Query 25 }
    "world"    { Search-Tsv "WORLD_INDEX.tsv" $Query 25 }
    "audio"    { Search-Tsv "assets/audio/INDEX.tsv" $Query 25 }
    "wheel"    { Search-Tsv "assets/vehicles/wheels/pack/INDEX.tsv" $Query 15 }
    "wildlife" { Search-Tsv "assets/wildlife/INDEX.tsv" $Query 25 }
    "building" { Search-Tsv "assets/buildings/INDEX.tsv" $Query 25 }
    "prop"     { Search-Tsv "assets/props_env/INDEX.tsv" $Query 25 }

    "vehicle" {
        $catPath = Join-Path $script:RepoRoot "assets/vehicles/vehicle_catalog.json"
        $cat = Get-Content -LiteralPath $catPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $hits = @($cat.vehicles | Where-Object { $_.id -eq $Query })
        if ($hits.Count -eq 0) {
            $hits = @($cat.vehicles | Where-Object { $_.id -match $Query -or $_.display_name -match $Query })
        }
        if ($hits.Count -eq 0) {
            Write-Output "(no vehicle matching '$Query')"
            exit 0
        }
        if ($hits.Count -gt 3) {
            Write-Output "Multiple matches ($($hits.Count)) — pass exact id for wheel_sockets:"
            $hits | ForEach-Object { Write-Output "  $($_.id) [$($_.category)/$($_.vehicle_class)] body=$($_.body_glb)" }
            exit 0
        }
        foreach ($v in $hits) {
            $sz = ($v.godot_size_m | ForEach-Object { [Math]::Round([double]$_, 3) }) -join "x"
            Write-Output "=== $($v.id) ($($v.display_name)) ==="
            Write-Output "class=$($v.vehicle_class) | cat=$($v.category) | size=${sz}m | tris=$($v.tri_count) | wheels_sep=$($v.wheels_separated)"
            Write-Output "body_glb: $($v.body_glb)"
            if ($v.wheel_sockets) {
                foreach ($prop in $v.wheel_sockets.PSObject.Properties) {
                    $s = $prop.Value
                    $pos = ($s.godot_pos | ForEach-Object { [Math]::Round([double]$_, 4) }) -join ","
                    Write-Output "  socket $($prop.Name): pos=($pos) radius=$($s.radius_m) width=$($s.width_m) stock=$($s.stock_glb)"
                }
            }
        }
    }

    "weapon" {
        $manPath = Join-Path $script:RepoRoot "assets/weapons/guns/ARSENAL_128_MANIFEST.json"
        $man = Get-Content -LiteralPath $manPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $hits = @($man.weapons | Where-Object { $_.id -eq $Query })
        if ($hits.Count -eq 0) {
            $hits = @($man.weapons | Where-Object { $_.id -match $Query -or $_.name -match $Query })
        }
        if ($hits.Count -eq 0) {
            Search-Tsv "assets/weapons/INDEX.tsv" $Query 20
            exit 0
        }
        if ($hits.Count -gt 3) {
            Write-Output "Multiple gun matches ($($hits.Count)) — pass exact id for full sockets/audio:"
            $hits | ForEach-Object { Write-Output "  $($_.id) ($($_.name)) class=$($_.class) cal=$($_.caliber_id)" }
            exit 0
        }
        $wepIdx = Get-Content -LiteralPath (Join-Path $script:RepoRoot "assets/weapons/INDEX.tsv") -Encoding UTF8

        foreach ($w in $hits) {
            $dims = ($w.dims_m | ForEach-Object { [Math]::Round([double]$_, 3) }) -join "x"
            $glbLine = $wepIdx | Where-Object { $_ -match "^$($w.id)`t" } | Select-Object -First 1
            $glbPath = if ($glbLine) { ($glbLine -split "`t")[-1] } else { "(check assets/weapons/INDEX.tsv)" }
            $socks = if ($w.sockets -is [System.Array]) { $w.sockets -join ", " } else { "-" }
            $parts = if ($w.articulated_parts -is [System.Array]) { $w.articulated_parts -join ", " } else { "-" }
            Write-Output "=== $($w.id) ($($w.name)) ==="
            Write-Output "class=$($w.class) | caliber=$($w.caliber_id) | feed=$($w.feed_style) | reload=$($w.reload_archetype) | dims=${dims}m"
            Write-Output "glb: $glbPath"
            Write-Output "muzzle_flash: $($w.muzzle_flash_profile) | sockets: [$socks] | parts: [$parts]"
            if ($w.audio_profile) {
                $ap = $w.audio_profile
                $foley = if ($ap.foley) { $ap.foley -join "," } else { "-" }
                Write-Output "audio: close=$($ap.fire_close) | mid=$($ap.fire_mid_tail) | burst=$($ap.burst) | supp=$($ap.suppressed) | foley=[$foley]"
            }
        }
    }
}
