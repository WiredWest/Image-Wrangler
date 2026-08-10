[CmdletBinding()]
param()

$ErrorActionPreference='Stop'
$repoRoot=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$version=((Get-Content -LiteralPath (Join-Path $repoRoot 'VERSION.txt') -Raw).Trim())
$safe=($version -replace '[^A-Za-z0-9._-]','-')
$m=[regex]::Match($version,'(?i)v?(\d+)\.(\d+)\.(\d+)')
if(-not $m.Success){throw "VERSION.txt is not a semantic version: $version"}
$numeric="$($m.Groups[1].Value).$($m.Groups[2].Value).$($m.Groups[3].Value).0"
$shell="ImageWranglerShell-v$safe.dll"
$template=Join-Path $repoRoot 'installer\ImageWrangler.iss.template'
$output=Join-Path $repoRoot 'installer\ImageWrangler.generated.iss'
$text=Get-Content -LiteralPath $template -Raw
$text=$text.Replace('@@VERSION@@',$version).Replace('@@NUMERICVERSION@@',$numeric).Replace('@@SHELLDLL@@',$shell)
Set-Content -LiteralPath $output -Value $text -Encoding UTF8
Write-Output $output
