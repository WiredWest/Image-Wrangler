[CmdletBinding()]
param([switch]$Refresh)

$ErrorActionPreference='Stop'
$appRoot=Split-Path -Parent $PSScriptRoot
$version=(Get-Content -LiteralPath (Join-Path $appRoot 'VERSION.txt') -Raw).Trim()
$safeVersion=$version -replace '[^A-Za-z0-9._-]','-'
$dll=Join-Path $appRoot "native\ImageWranglerShell-v$safeVersion.dll"
& (Join-Path $appRoot 'installer\Installer-Actions.ps1') -Action RegisterShell -AppRoot $appRoot -ShellDll $dll -Version $version
