[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$AppRoot,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'

$QpdfVersion = '12.3.2'
$QpdfUrl = "https://github.com/qpdf/qpdf/releases/download/v$QpdfVersion/qpdf-$QpdfVersion-msvc64.zip"
$QpdfSha256 = '8941870a604e7c87ed24566b038d46c24ce76616254d2383c578f60c0677f202'

function Status([string]$Text) {
    if (-not $Quiet) { Write-Host $Text -ForegroundColor DarkGray }
}

function Find-SystemMagick {
    $cmd = Get-Command magick.exe -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source) { return $cmd.Source }

    $items = @(Get-ChildItem 'C:\Program Files\ImageMagick-*\magick.exe' -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending)
    if ($items.Count -gt 0) { return $items[0].FullName }
    return $null
}

function Find-SystemQpdf {
    $cmd = Get-Command qpdf.exe -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source) { return $cmd.Source }

    $items = @(Get-ChildItem 'C:\Program Files\qpdf*\bin\qpdf.exe' -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending)
    if ($items.Count -gt 0) { return $items[0].FullName }
    return $null
}

$tools = Join-Path $AppRoot 'tools'
$imDest = Join-Path $tools 'ImageMagick'
$qDest = Join-Path $tools 'qpdf'
New-Item -ItemType Directory -Path $imDest,$qDest -Force | Out-Null

# -------- ImageMagick --------
$bundledMagick = Join-Path $imDest 'magick.exe'

if (-not (Test-Path $bundledMagick)) {
    $systemMagick = Find-SystemMagick
    if ($systemMagick) {
        Status 'Preparing private ImageMagick copy...'
        $sourceDir = Split-Path -Parent $systemMagick
        Copy-Item -Path (Join-Path $sourceDir '*') -Destination $imDest -Recurse -Force
    }
}

# Fallback for a development/source package that has not yet been vendored.
# Final distribution builds produced after 5-VENDOR-DEPENDENCIES.bat do not use this.
if (-not (Test-Path $bundledMagick)) {
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($winget) {
        Status 'ImageMagick is not bundled; silently acquiring it...'
        & $winget.Source install --id ImageMagick.Q16-HDRI --exact --silent `
            --disable-interactivity --accept-source-agreements --accept-package-agreements | Out-Null

        $systemMagick = Find-SystemMagick
        if ($systemMagick) {
            $sourceDir = Split-Path -Parent $systemMagick
            Copy-Item -Path (Join-Path $sourceDir '*') -Destination $imDest -Recurse -Force
        }
    }
}

if (-not (Test-Path $bundledMagick)) {
    throw 'ImageMagick could not be prepared.'
}

$formats = & $bundledMagick identify -list format 2>$null | Out-String
if (($formats -notmatch '(?im)^\s*HEIC\*?\s') -and ($formats -notmatch '(?im)^\s*HEIF\*?\s')) {
    throw 'The ImageMagick copy does not report HEIC/HEIF support.'
}

# -------- qpdf --------
$bundledQpdf = Join-Path $qDest 'bin\qpdf.exe'

if (-not (Test-Path $bundledQpdf)) {
    $systemQpdf = Find-SystemQpdf
    if ($systemQpdf) {
        Status 'Preparing private qpdf copy...'
        $binDir = Split-Path -Parent $systemQpdf
        $qRoot = Split-Path -Parent $binDir
        Copy-Item -Path (Join-Path $qRoot '*') -Destination $qDest -Recurse -Force
    }
}

if (-not (Test-Path $bundledQpdf)) {
    Status 'qpdf is not bundled; silently acquiring the official Windows package...'

    $tmp = Join-Path $env:TEMP ("ImageWrangler-qpdf-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null

    try {
        $zip = Join-Path $tmp 'qpdf.zip'
        Invoke-WebRequest -UseBasicParsing -Uri $QpdfUrl -OutFile $zip

        $actual = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actual -ne $QpdfSha256) {
            throw "qpdf SHA-256 mismatch. Expected $QpdfSha256; got $actual."
        }

        $expanded = Join-Path $tmp 'expanded'
        Expand-Archive -LiteralPath $zip -DestinationPath $expanded -Force

        $exe = Get-ChildItem -LiteralPath $expanded -Filter qpdf.exe -File -Recurse |
            Where-Object { $_.Directory.Name -ieq 'bin' } |
            Select-Object -First 1

        if (-not $exe) { throw 'qpdf.exe was not found in the official archive.' }

        $qRoot = Split-Path -Parent (Split-Path -Parent $exe.FullName)
        Copy-Item -Path (Join-Path $qRoot '*') -Destination $qDest -Recurse -Force
    }
    finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if (-not (Test-Path $bundledQpdf)) {
    throw 'qpdf could not be prepared.'
}

Status 'Private conversion engines ready.'
