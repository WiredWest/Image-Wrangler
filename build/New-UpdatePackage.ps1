[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$InstallerPath,
    [Parameter(Mandatory)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$version = (Get-Content -LiteralPath (Join-Path $repoRoot 'VERSION.txt') -Raw).Trim()
$installer = Get-Item -LiteralPath $InstallerPath
if ($installer.Name -cne "Image-Wrangler-Setup-v$version-x64.exe") {
    throw "The installer filename does not match VERSION.txt ($version)."
}

$signature = Get-AuthenticodeSignature -LiteralPath $installer.FullName
if ($signature.Status -ne 'Valid' -or
    $signature.SignerCertificate.Subject -notmatch '^CN=Wired West Computing LLC(,|$)' -or
    -not $signature.TimeStamperCertificate) {
    throw 'Use a release installer with a valid, timestamped Wired West signature.'
}

$output = New-Item -ItemType Directory -Path $OutputDirectory -Force
$archivePath = Join-Path $output.FullName "Image-Wrangler-Update-v$version-x64.zip"
$applyScript = Join-Path $repoRoot 'installer\Apply-Hotfix.ps1'
$hash = (Get-FileHash -LiteralPath $installer.FullName -Algorithm SHA256).Hash.ToLowerInvariant()

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$pendingPath = "$archivePath.$([Guid]::NewGuid().ToString('N')).pending"
try {
    $file = [IO.File]::Open($pendingPath, [IO.FileMode]::CreateNew)
    try {
        $archive = [IO.Compression.ZipArchive]::new($file, [IO.Compression.ZipArchiveMode]::Create, $true)
        try {
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $installer.FullName, $installer.Name, 'NoCompression')
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $applyScript, 'Apply-Hotfix.ps1', 'Optimal')
            $digestFile = $archive.CreateEntry('SHA256.txt')
            $writer = [IO.StreamWriter]::new($digestFile.Open())
            try { $writer.WriteLine($hash) } finally { $writer.Dispose() }
        } finally {
            $archive.Dispose()
        }
    } finally {
        $file.Dispose()
    }
    [IO.File]::Move($pendingPath, $archivePath)
} finally {
    [IO.File]::Delete($pendingPath)
}

Get-Item -LiteralPath $archivePath
