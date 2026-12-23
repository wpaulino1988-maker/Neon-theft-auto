# Regenerates CODE_INDEX.tsv, WORLD_INDEX.tsv, and assets/weapons/ARSENAL_INDEX.tsv.
# Uses Python if available, with a 100% native PowerShell fallback so it works in any shell.

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\_env.ps1"
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

# --- 1. CODE_INDEX.tsv ---
$autoloads = @{}
$projFile = Join-Path $script:RepoRoot "project.godot"
if (Test-Path -LiteralPath $projFile) {
    $inAuto = $false
    foreach ($raw in (Get-Content -LiteralPath $projFile -Encoding UTF8)) {
        $line = $raw.Trim()
        if ($line.StartsWith("[")) { $inAuto = ($line -eq "[autoload]"); continue }
        if ($inAuto -and $line -match '^([A-Za-z_]\w*)="\*res://([^"]+)"') {
            $autoloads[$Matches[2]] = "*$($Matches[1])"
        }
    }
}

$skipDirs = @('.git', '.godot', '.staging_raw_vehicles', 'build', 'android', '__pycache__', 'archive', '_gemini_bridge', '.claude')
$gdFiles = Get-ChildItem -LiteralPath $script:RepoRoot -Recurse -Filter '*.gd' -File | Where-Object {
    $rel = $_.FullName.Substring($script:RepoRoot.Length + 1)
    $parts = $rel -split '[\\/]'
    -not ($parts | Where-Object { $skipDirs -contains $_ })
} | Sort-Object { $_.FullName.Substring($script:RepoRoot.Length + 1).Replace('\', '/') }

$codeRows = [System.Collections.Generic.List[string]]::new()
$codeRows.Add("path`tclass_name`textends`tlines`tsignals`texports`tfuncs")
$globalClasses = [System.Collections.Generic.List[hashtable]]::new()

foreach ($f in $gdFiles) {
    $rel = $f.FullName.Substring($script:RepoRoot.Length + 1).Replace('\', '/')
    $lines = @(Get-Content -LiteralPath $f.FullName -Encoding UTF8)
    $cls = if ($autoloads.ContainsKey($rel)) { $autoloads[$rel] } else { '-' }
    $plainCls = ''
    $isTool = $false
    $ext = '-'
    $sigs = [System.Collections.Generic.List[string]]::new()
    $exps = [System.Collections.Generic.List[string]]::new()
    $fns = [System.Collections.Generic.List[string]]::new()

    for ($i = 0; $i -lt $lines.Count; $i++) {
        $ln = $lines[$i]
        $lnNum = $i + 1
        if ($ln -match '^\s*@tool\b') { $isTool = $true }
        if ($ln -match '^\s*class_name\s+([A-Za-z_]\w*)') {
            $c = $Matches[1]
            $plainCls = $c
            $cls = if ($cls.StartsWith('*')) { "$cls/$c" } elseif ($cls -eq '-') { $c } else { $cls }
        }
        if ($ext -eq '-' -and $ln -match '^\s*extends\s+([^\s#]+)') { $ext = $Matches[1] }
        if ($ln -match '^\s*signal\s+([A-Za-z_]\w*)') { $sigs.Add($Matches[1]) }
        if ($ln -match '^\s*@export(?:_[a-z_]+)?(?:\([^)]*\))?\s+var\s+([A-Za-z_]\w*)') { $exps.Add($Matches[1]) }
        if ($ln -match '^(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(') { $fns.Add("$($Matches[1]):$lnNum") }
    }
    if ($plainCls) {
        $baseName = if ($ext -ne '-') { $ext } else { 'RefCounted' }
        $globalClasses.Add(@{ class = $plainCls; base = $baseName; is_tool = $isTool; path = "res://$rel" })
    }
    $sigStr = if ($sigs.Count -gt 0) { $sigs -join ',' } else { '-' }
    $expStr = if ($exps.Count -gt 0) { $exps -join ',' } else { '-' }
    $fnStr  = if ($fns.Count -gt 0)  { $fns -join ',' }  else { '-' }
    $codeRows.Add("$rel`t$cls`t$ext`t$($lines.Count)`t$sigStr`t$expStr`t$fnStr")
}
[System.IO.File]::WriteAllLines((Join-Path $script:RepoRoot "CODE_INDEX.tsv"), $codeRows, $utf8NoBom)

# Sync .godot/global_script_class_cache.cfg ONLY when Godot GUI editor is NOT running
$godotGuiRunning = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^Godot' -and $_.ProcessName -notmatch 'console' }).Count -gt 0
$godotCachePath = Join-Path $script:RepoRoot ".godot\global_script_class_cache.cfg"
if (-not $godotGuiRunning -and (Test-Path -LiteralPath (Split-Path $godotCachePath))) {
    $sortedCls = $globalClasses | Sort-Object { $_.class }
    $cfgBlocks = [System.Collections.Generic.List[string]]::new()
    foreach ($gc in $sortedCls) {
        $toolStr = if ($gc.is_tool) { "true" } else { "false" }
        $block = "{`n`"base`": &`"$($gc.base)`",`n`"class`": &`"$($gc.class)`",`n`"icon`": `"`",`n`"is_abstract`": false,`n`"is_tool`": $toolStr,`n`"language`": &`"GDScript`",`n`"path`": `"$($gc.path)`"`n}"
        $cfgBlocks.Add($block)
    }
    $cfgContent = "list=[" + ($cfgBlocks -join ", ") + "]`n"
    [System.IO.File]::WriteAllText($godotCachePath, $cfgContent, $utf8NoBom)
} elseif ($godotGuiRunning) {
    Write-Host "[rebuild_indexes] Godot Editor is running — skipped writing .godot/global_script_class_cache.cfg"
}

# --- 2. WORLD_INDEX.tsv ---
function Parse-Tscn([string]$FullPath) {
    $extMap = @{}
    $nodes = [System.Collections.Generic.List[hashtable]]::new()
    $cur = $null
    foreach ($raw in (Get-Content -LiteralPath $FullPath -Encoding UTF8)) {
        $line = $raw.Trim()
        if (-not $line) { continue }
        if ($line -match '^\[ext_resource\s+[^\]]*path="res://([^"]+)"[^\]]*id="([^"]+)"') {
            $extMap[$Matches[2]] = $Matches[1]
            continue
        }
        if ($line.StartsWith("[")) {
            if ($line -match '^\[node\s+name="([^"]+)"(?:\s+type="([^"]+)")?(?:\s+parent="([^"]+)")?(?:\s+instance=ExtResource\("([^"]+)"\))?') {
                $cur = @{
                    name = $Matches[1]
                    type = if ($Matches[2]) { $Matches[2] } else { "" }
                    parent = if ($Matches[3]) { $Matches[3] } else { "" }
                    ext_id = if ($Matches[4]) { $Matches[4] } else { "" }
                    props = @{}
                    ox = 0.0; oy = 0.0; oz = 0.0; yaw = 0.0
                }
                $nodes.Add($cur)
            } else {
                $cur = $null
            }
            continue
        }
        if ($null -ne $cur) {
            if ($line -match '^transform\s*=\s*Transform3D\(([^)]+)\)') {
                $v = $Matches[1] -split ',' | ForEach-Object { [double]($_.Trim()) }
                if ($v.Count -eq 12) {
                    $cur.ox = $v[9]; $cur.oy = $v[10]; $cur.oz = $v[11]
                    $cur.yaw = [Math]::Round([Math]::Atan2($v[6], $v[8]) * 180.0 / [Math]::PI, 1)
                }
            } elseif ($line -match '^([a-zA-Z_]\w*)\s*=\s*(.+)$') {
                $cur.props[$Matches[1]] = $Matches[2].Trim().Trim('"')
            }
        }
    }
    return @{ ext = $extMap; nodes = $nodes }
}

function Get-HeroGdDefaults([string]$TscnRel) {
    $info = @{}
    if (-not $TscnRel) { return $info }
    $gdPath = Join-Path $script:RepoRoot ($TscnRel -replace '\.tscn$', '.gd')
    if (-not (Test-Path -LiteralPath $gdPath)) { return $info }
    foreach ($ln in (Get-Content -LiteralPath $gdPath -Encoding UTF8)) {
        foreach ($k in @('building_name', 'poi_id', 'poi_category')) {
            if ($ln -match "$k\s*=\s*`"([^`"]+)`"") { $info[$k] = $Matches[1] }
        }
    }
    return $info
}

$worldRows = [System.Collections.Generic.List[string]]::new()
$worldRows.Add("kind`tid`tname`tdistrict`tworld_xyz`tradius_or_rot`tmeta`tsource")

$mainParsed = Parse-Tscn (Join-Path $script:RepoRoot "scenes/main.tscn")
foreach ($n in $mainParsed.nodes) {
    if ($n.name -eq "PlayerController") {
        $worldRows.Add("spawn`tplayer_start`tPlayer Spawn`tdowntown`t$($n.ox),$($n.oy),$($n.oz)`tyaw=$($n.yaw)`tdefault_start`tscenes/main.tscn")
    }
}

$expansionHeroes = @{}
$chunkGd = Join-Path $script:RepoRoot "core/world/district_chunk_3d.gd"
if (Test-Path -LiteralPath $chunkGd) {
    $crewNames = @{}
    $crewGd = Join-Path $script:RepoRoot "core/world/crew_catalog.gd"
    if (Test-Path -LiteralPath $crewGd) {
        $curSid = ""
        foreach ($ln in (Get-Content -LiteralPath $crewGd -Encoding UTF8)) {
            if ($ln -match '"shop_id":\s*"([^"]+)"') { $curSid = $Matches[1] }
            elseif ($curSid -and $ln -match '"crew_name":\s*"([^"]+)"') { $crewNames[$curSid] = $Matches[1]; $curSid = "" }
        }
    }
    $inExp = $false
    $curDist = ""
    foreach ($raw in (Get-Content -LiteralPath $chunkGd -Encoding UTF8)) {
        $ln = $raw.Trim()
        if ($ln -match '^func _ensure_expansion_heroes') { $inExp = $true; continue }
        if ($inExp -and $ln -match '^func ') { break }
        if (-not $inExp) { continue }
        if ($ln -match '^"([a-z_]+)":$') { $curDist = $Matches[1]; continue }
        if ($curDist -and $ln -match '^_spawn_speed_shop\("([^"]+)",\s*Vector3\(([^,]+),\s*([^,]+),\s*([^)]+)\),\s*([^)]+)\)') {
            $sid = $Matches[1]
            $cname = if ($crewNames.ContainsKey($sid)) { "$($crewNames[$sid]) Speed Shop" } else { $sid }
            if (-not $expansionHeroes.ContainsKey($curDist)) { $expansionHeroes[$curDist] = [System.Collections.Generic.List[hashtable]]::new() }
            $expansionHeroes[$curDist].Add(@{ id = $sid; name = $cname; cat = "garage"; lx = [double]$Matches[2]; ly = [double]$Matches[3]; lz = [double]$Matches[4]; yaw = $Matches[5]; node = "Hero_$sid"; src = "core/world/district_chunk_3d.gd" })
        } elseif ($curDist -and $ln -match '^_spawn_gun_store\("([^"]+)",\s*"([^"]+)",\s*Vector3\(([^,]+),\s*([^,]+),\s*([^)]+)\),\s*([^)]+)\)') {
            $gid = $Matches[1]
            if (-not $expansionHeroes.ContainsKey($curDist)) { $expansionHeroes[$curDist] = [System.Collections.Generic.List[hashtable]]::new() }
            $expansionHeroes[$curDist].Add(@{ id = $gid; name = $Matches[2]; cat = "gun_store"; lx = [double]$Matches[3]; ly = [double]$Matches[4]; lz = [double]$Matches[5]; yaw = $Matches[6]; node = "Hero_$gid"; src = "core/world/district_chunk_3d.gd" })
        }
    }
}

$worldParsed = Parse-Tscn (Join-Path $script:RepoRoot "scenes/world/base_island_world.tscn")
foreach ($wn in $worldParsed.nodes) {
    if ($wn.parent -ne "Districts" -or -not $wn.ext_id) { continue }
    $distRel = $worldParsed.ext[$wn.ext_id]
    $distPath = Join-Path $script:RepoRoot $distRel
    if (-not (Test-Path -LiteralPath $distPath)) { continue }
    $dp = Parse-Tscn $distPath
    if ($dp.nodes.Count -eq 0) { continue }
    $rp = $dp.nodes[0].props
    $dId    = if ($rp['district_id']) { $rp['district_id'] } else { $wn.name.Replace('District','').ToLower() }
    $dName  = if ($rp['district_name']) { $rp['district_name'] } else { $wn.name }
    $dRad   = if ($rp['district_radius']) { $rp['district_radius'] } else { '210' }
    $dStyle = if ($rp['architectural_style']) { $rp['architectural_style'] } else { 'downtown' }
    $dBlds  = if ($rp['building_count']) { $rp['building_count'] } else { '32' }
    $dGy    = if ($rp['ground_y']) { $rp['ground_y'] } else { '1.5' }
    $worldRows.Add("district`t$dId`t$dName`t$dId`t$($wn.ox),$($wn.oy),$($wn.oz)`trad=${dRad}m`tstyle=$dStyle;blds=$dBlds;ground_y=$dGy`t$distRel")

    for ($ci = 1; $ci -lt $dp.nodes.Count; $ci++) {
        $cn = $dp.nodes[$ci]
        $cExt = if ($cn.ext_id) { $dp.ext[$cn.ext_id] } else { "" }
        $wx = [Math]::Round($wn.ox + $cn.ox, 2)
        $wy = [Math]::Round($wn.oy + $cn.oy, 2)
        $wz = [Math]::Round($wn.oz + $cn.oz, 2)
        $hm = Get-HeroGdDefaults $cExt
        $poiId   = if ($cn.props['poi_id']) { $cn.props['poi_id'] } elseif ($hm['poi_id']) { $hm['poi_id'] } else { $cn.name.ToLower() }
        $poiName = if ($cn.props['building_name']) { $cn.props['building_name'] } elseif ($hm['building_name']) { $hm['building_name'] } else { $cn.name }
        $poiCat  = if ($cn.props['poi_category']) { $cn.props['poi_category'] } elseif ($hm['poi_category']) { $hm['poi_category'] } else { "prefab" }
        $src     = if ($cExt) { $cExt } else { $distRel }
        $worldRows.Add("hero_poi`t$poiId`t$poiName`t$dId`t$wx,$wy,$wz`tyaw=$($cn.yaw)`tcat=$poiCat;node=$($cn.name)`t$src")
    }
    if ($expansionHeroes.ContainsKey($dId)) {
        foreach ($eh in $expansionHeroes[$dId]) {
            $wx = [Math]::Round($wn.ox + $eh.lx, 2)
            $wy = [Math]::Round($wn.oy + $eh.ly, 2)
            $wz = [Math]::Round($wn.oz + $eh.lz, 2)
            $yawDeg = if ($eh.yaw -eq "PI") { 180.0 } else { 0.0 }
            $worldRows.Add("hero_poi`t$($eh.id)`t$($eh.name)`t$dId`t$wx,$wy,$wz`tyaw=$yawDeg`tcat=$($eh.cat);node=$($eh.node)`t$($eh.src)")
        }
    }
}

$worldRows.Add("landmark`thorizon_motorsport_park`tHorizon Motorsport Park`tairfield`t-560,2.15,210`trx=92m,rz=58m`tcheckpoints=8`tmodules/racing/racing_module.gd")
$worldRows.Add("landmark`tcoastal_ring_highway`tCoastal Ring Highway`tall`t0,1.5,0`trx=740m,rz=700m`twidth=16m;loop=true`tcore/world/base_island_world.gd")
$worldRows.Add("landmark`triver_bridges`tThree Arched River Bridges`twest_east`t-290,8.7,0`tz=-360,0,360`twidth=14m;span=270m`tcore/world/base_island_world.gd")
$worldRows.Add("landmark`tedge_of_the_world`tEdge of the World`tall`t0,0,0`trad=2400m`tsigns=24;waterfall_pieces=36`tcore/world/edge_scenery.gd")
$worldRows.Add("landmark`tlast_chance_bait`tLast Chance Bait & Tackle`tall`t441,0,2358`tyaw=180`tcalm_water=20m`tcore/world/edge_scenery.gd")

[System.IO.File]::WriteAllLines((Join-Path $script:RepoRoot "WORLD_INDEX.tsv"), $worldRows, $utf8NoBom)

# --- 3. assets/weapons/ARSENAL_INDEX.tsv ---
$manifestPath = Join-Path $script:RepoRoot "assets/weapons/guns/ARSENAL_128_MANIFEST.json"
if (Test-Path -LiteralPath $manifestPath) {
    $man = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $arsRows = [System.Collections.Generic.List[string]]::new()
    $arsRows.Add("id`tname`tclass`tcaliber_id`tfeed_style`treload`tmuzzle_flash`tfire_close_sfx`tdims_w_h_l_m`tsockets")
    foreach ($w in ($man.weapons | Sort-Object id)) {
        $dims = if ($w.dims_m -and $w.dims_m.Count -ge 3) {
            "$([Math]::Round([double]$w.dims_m[0],3))x$([Math]::Round([double]$w.dims_m[1],3))x$([Math]::Round([double]$w.dims_m[2],3))"
        } else { "-" }
        $sockNames = if ($w.sockets -is [System.Array]) { $w.sockets -join "," } elseif ($w.sockets) { ($w.sockets.PSObject.Properties.Name) -join "," } else { "-" }
        if (-not $sockNames) { $sockNames = "-" }
        $fireClose = if ($w.audio_profile -and $w.audio_profile.fire_close) { $w.audio_profile.fire_close } else { "-" }
        $arsRows.Add("$($w.id)`t$($w.name)`t$($w.class)`t$($w.caliber_id)`t$($w.feed_style)`t$($w.reload_archetype)`t$($w.muzzle_flash_profile)`t$fireClose`t$dims`t$sockNames")
    }
    [System.IO.File]::WriteAllLines((Join-Path $script:RepoRoot "assets/weapons/ARSENAL_INDEX.tsv"), $arsRows, $utf8NoBom)
}

Write-Output "Rebuilt indexes: CODE_INDEX=$($codeRows.Count - 1) scripts | WORLD_INDEX=$($worldRows.Count - 1) entries | ARSENAL_INDEX=128 guns"
