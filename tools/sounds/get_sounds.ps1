# Downloads the free recordings listed in sound_sources.tsv. Plain PowerShell: no Python, ffmpeg or account needed.
#   powershell -NoProfile -ExecutionPolicy Bypass -File get_sounds.ps1 [-DryRun] [-Only S001,S002]
# Each recording goes to <Out>\<ID>\ with a source.txt (page, author, licence). Copies go to Drive as small zips.
# Nothing is written to the game folder. Run it again after a break: it skips what it already has.
param(
    [string]$List = (Join-Path $PSScriptRoot 'sound_sources.tsv'),
    [string]$Out = ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..\nta-look\Inputs\Audio'))),
    [string]$DriveOut = 'G:\My Drive\Neon-theft-auto-reviews\audio',
    [string[]]$Only = @(),
    [int]$MaxMB = 4,
    [int]$ZipMB = 8,
    [int]$PauseMs = 600,
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$licenceMark = @{ cc0 = 'creativecommons.org/publicdomain/zero'; by = 'creativecommons.org/licenses/by/' }
$licenceName = @{ cc0 = 'CC0 (public domain dedication)'; by = 'Creative Commons Attribution (credit the author)'; pd = 'Public domain (US National Park Service)' }
$refused = @{} # site -> times it refused; after three the script leaves that site alone

# Reads an address. Returns @{ code; bytes }, code 0 when nothing answered. Stops after $limit bytes.
function Read-Web([string]$url, [long]$limit) {
    $site = ([uri]$url).Host
    if ($refused[$site] -ge 3) { return @{ code = -1; bytes = $null } }
    $code = 0; $resp = $null
    $mem = New-Object IO.MemoryStream
    try {
        $req = [Net.HttpWebRequest]::Create([uri]$url)
        $req.UserAgent = 'nta-get-sounds/1.0'
        $req.Timeout = 30000; $req.ReadWriteTimeout = 30000
        $resp = $req.GetResponse()
        $code = [int]$resp.StatusCode
        $stream = $resp.GetResponseStream()
        $buf = New-Object byte[] 65536
        while ($mem.Length -lt $limit -and ($n = $stream.Read($buf, 0, $buf.Length)) -gt 0) { $mem.Write($buf, 0, $n) }
        $req.Abort()
    } catch {
        $e = $_.Exception
        while ($e -and -not ($e -is [Net.WebException])) { $e = $e.InnerException }
        if ($e -and $e.Response) { $code = [int]$e.Response.StatusCode }
        elseif ($code -eq 200) { $code = 0 }
    } finally { if ($resp) { $resp.Close() } }
    if ($PauseMs) { Start-Sleep -Milliseconds $PauseMs }
    return @{ code = $code; bytes = $mem.ToArray() }
}

function Add-Refusal([string]$url, [int]$code) {
    if ($code -eq 403 -or $code -eq 429) { $refused[([uri]$url).Host] = 1 + [int]$refused[([uri]$url).Host] }
}

# The file type by its first bytes, so a sign-in page is never saved as a sound.
function Get-SoundType($bytes) {
    if ($null -eq $bytes -or $bytes.Length -lt 4000) { return '' }
    $head = [Text.Encoding]::ASCII.GetString($bytes, 0, 4)
    if ($head -eq 'OggS') { return 'ogg' }
    if ($head -eq 'RIFF') { return 'wav' }
    if ($head -eq 'fLaC') { return 'flac' }
    if ($head.StartsWith('ID3') -or ($bytes[0] -eq 255 -and ($bytes[1] -band 224) -eq 224)) { return 'mp3' }
    return ''
}

$rows = @(Import-Csv -LiteralPath $List -Delimiter "`t" -Encoding UTF8)
if ($Only.Count) { $ids = @($Only -join ',' -split ','); $rows = @($rows | Where-Object { $ids -contains $_.id }) }
$problems = New-Object Collections.Generic.List[string]
$here = 0
foreach ($row in $rows) {
    $dir = Join-Path $Out $row.id
    if (Test-Path -LiteralPath (Join-Path $dir 'source.txt')) { $here++; continue }
    if ($DryRun) { Write-Output "$($row.id) $($row.title) | $($row.page)"; continue }
    if (-not $row.url) { $problems.Add("$($row.id) no free copy on the page: $($row.title) | $($row.page)"); continue }

    $seen = 'not seen by the script; read by hand on 2026-12-23'
    if ($licenceMark[$row.licence]) {
        $page = Read-Web $row.page 3MB
        Add-Refusal $row.page $page.code
        if ($page.code -eq 200) {
            $text = [Text.Encoding]::UTF8.GetString($page.bytes)
            if ($text.Contains($licenceMark[$row.licence])) { $seen = 'seen on the page today' }
            elseif ($text -match 'creativecommons\.org/(licenses|publicdomain)/') {
                $problems.Add("$($row.id) skipped, the licence on its page has changed: $($row.title) | $($row.page)"); continue
            }
        }
    }

    # Freesound keeps better listening copies beside the one its page names.
    $tries = @()
    if ($row.url -match '^(.*/previews/.*)-lq\.mp3$') { $tries += ($Matches[1] + '-hq.ogg'); $tries += ($Matches[1] + '-hq.mp3') }
    $tries += $row.url
    $type = ''; $code = 0
    foreach ($url in $tries) {
        $got = Read-Web $url ([long]$MaxMB * 1000000)
        $code = $got.code
        if ($code -eq 200) { $type = Get-SoundType $got.bytes }
        if ($type -or $code -lt 0) { break }
    }
    if (-not $type) {
        Add-Refusal $row.url $code
        $why = if ($code -lt 0) { 'not asked, the site refused three times' } elseif ($code -eq 200) { 'the site sent something that is not a sound' } else { "the site answered $code" }
        $problems.Add("$($row.id) not fetched, ${why}: $($row.title) | $($row.page)"); continue
    }
    [void][IO.Directory]::CreateDirectory($dir)
    [IO.File]::WriteAllBytes((Join-Path $dir "$($row.id).$type"), $got.bytes)
    $note = @("Title: $($row.title)", "Author: $($row.author)", "Page: $($row.page)", "File: $url",
        "Licence: $($licenceName[$row.licence]), $seen", "For: $($row.for)", "Fetched: $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
    [IO.File]::WriteAllLines((Join-Path $dir 'source.txt'), [string[]]$note)
    $here++
    Write-Output "$($row.id) $([math]::Round($got.bytes.Length / 1MB, 1)) MB $($row.title)"
}
if ($DryRun) { Write-Output "$($rows.Count) recordings, $here already here"; exit 0 }

$summary = "SOUNDS: $here here, $($problems.Count) missing"
$drive = [IO.Path]::GetDirectoryName([IO.Path]::GetDirectoryName($DriveOut))
if (Test-Path -LiteralPath $drive) {
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    [void][IO.Directory]::CreateDirectory($DriveOut)
    $part = 0; $size = 0; $zip = $null
    foreach ($row in $rows) {
        foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $Out $row.id) -File -ErrorAction SilentlyContinue)) {
            if ($null -eq $zip -or $size + $f.Length -gt $ZipMB * 1000000) {
                if ($zip) { $zip.Dispose() }
                $part++; $size = 0
                $target = Join-Path $DriveOut ('sounds_{0:00}.zip' -f $part)
                if (Test-Path -LiteralPath $target) { [IO.File]::Delete($target) }
                $zip = [IO.Compression.ZipFile]::Open($target, [IO.Compression.ZipArchiveMode]::Create)
            }
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, "$($row.id)/$($f.Name)", [IO.Compression.CompressionLevel]::NoCompression)
            $size += $f.Length
        }
    }
    if ($zip) { $zip.Dispose() }
    [IO.File]::WriteAllLines((Join-Path $DriveOut 'report.txt'), [string[]](@($summary) + $problems))
    Write-Output "Copied to Drive as $part zips: $DriveOut"
} else { Write-Output "Drive folder not there, nothing copied: $DriveOut" }
$problems | ForEach-Object { Write-Output $_ }
Write-Output $summary
if ($problems.Count) { exit 1 }
exit 0
