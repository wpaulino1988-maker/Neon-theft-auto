param(
    [Parameter(Mandatory, Position=0)][ValidateSet('Push','Pull')][string]$Direction,
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$local = Join-Path $repo 'assets'
$mount = 'G:\My Drive'
$remote = Join-Path $mount 'Neon-theft-auto-assets'
if (!(Test-Path -LiteralPath $mount -PathType Container)) { throw "Drive unavailable: $mount" }
$src, $dst = $local, $remote
if ($Direction -eq 'Pull') { $src, $dst = $remote, $local }
if (!(Test-Path -LiteralPath $src -PathType Container)) { throw "Missing source: $src" }

# Reject filesystem links on either side before traversing or copying.
function Assert-PlainPath([string]$Path) {
    while ($Path) {
        if (Test-Path -LiteralPath $Path) {
            $attrs = [IO.File]::GetAttributes($Path)
            if ($attrs -band [IO.FileAttributes]::ReparsePoint) { throw "Linked path: $Path" }
        }
        $parent = [IO.Directory]::GetParent($Path)
        if (!$parent) { break }
        $Path = $parent.FullName
    }
}
Assert-PlainPath $src
Assert-PlainPath $dst
$git = (Get-Command git.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (!$git) {
    $git = Get-ChildItem "$env:LOCALAPPDATA\GitHubDesktop\app-*\resources\app\git\cmd\git.exe" |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (!$git) { throw 'Git is required to protect tracked files.' }
$tracked = @{}
& $git -C $repo -c core.quotepath=false ls-files -- assets | ForEach-Object { $tracked[$_] = $true }
if ($LASTEXITCODE -ne 0) { throw 'Cannot read Git index.' }
$extensions = 'glb bin fbx blend usdz usdc png jpg jpeg webp tga dds ktx ktx2 exr hdr bmp tif tiff gif ico psd basis wav ogg mp3 flac m4a aac opus zip 7z rar tar gz pck mp4 webm res'.Split(' ')
$dirs = [Collections.Generic.Stack[string]]::new()
$dirs.Push($src)
$count = 0
$conflicts = 0
[long]$bytes = 0
while ($dirs.Count) {
    foreach ($item in Get-ChildItem -LiteralPath $dirs.Pop() -Force) {
        if ($item.Name.StartsWith('.') -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        if ($item.PSIsContainer) { $dirs.Push($item.FullName); continue }
        if ($item.Extension.TrimStart('.') -notin $extensions) { continue }
        $rel = $item.FullName.Substring($src.Length + 1)
        if ($tracked.ContainsKey('assets/' + $rel.Replace('\','/'))) { continue }
        $target = Join-Path $dst $rel
        Assert-PlainPath $target
        if (Test-Path -LiteralPath $target) {
            if ((Get-Item -LiteralPath $target).Length -ne $item.Length -or
                (Get-FileHash -LiteralPath $target).Hash -ne (Get-FileHash -LiteralPath $item.FullName).Hash) {
                Write-Warning "Conflict left intact: $rel"
                $conflicts++
            }
            continue
        }
        Write-Output "$Direction $rel"
        if (!$DryRun) {
            $parent = Split-Path -Parent $target
            [void][IO.Directory]::CreateDirectory($parent)
            $temp = Join-Path $parent ('.sync-' + [guid]::NewGuid())
            try {
                [IO.File]::Copy($item.FullName, $temp, $false)
                [IO.File]::Move($temp, $target)
            } finally {
                if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
            }
        }
        $count++
        $bytes += $item.Length
    }
}
Write-Output "$Direction dryRun=$DryRun files=$count bytes=$bytes conflicts=$conflicts destination=$dst"
if ($conflicts) { exit 2 }
