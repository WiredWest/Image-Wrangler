$ErrorActionPreference='Stop'
$appRoot=Split-Path -Parent $PSScriptRoot
& (Join-Path $appRoot 'installer\Installer-Actions.ps1') -Action UnregisterShell -AppRoot $appRoot
