[CmdletBinding()]
param()

$ErrorActionPreference='Stop'
$appRoot=Split-Path -Parent $PSScriptRoot
$launcher=Join-Path $appRoot 'ImageWrangler.exe'
$icon=Join-Path $appRoot 'assets\ImageWrangler-App.ico'

if(-not(Test-Path -LiteralPath $launcher)){throw "Image Wrangler launcher missing: $launcher"}

$ws=New-Object -ComObject WScript.Shell

$desktop=[Environment]::GetFolderPath('Desktop')
$lnk=$ws.CreateShortcut((Join-Path $desktop 'Image Wrangler.lnk'))
$lnk.TargetPath=$launcher
$lnk.WorkingDirectory=$appRoot
$lnk.IconLocation="$icon,0"
$lnk.Description='Image Wrangler by Wired West'
$lnk.Save()

$start=[Environment]::GetFolderPath('Programs')
$folder=Join-Path $start 'Wired West\Image Wrangler'
New-Item -ItemType Directory -Path $folder -Force|Out-Null
$lnk=$ws.CreateShortcut((Join-Path $folder 'Image Wrangler.lnk'))
$lnk.TargetPath=$launcher
$lnk.WorkingDirectory=$appRoot
$lnk.IconLocation="$icon,0"
$lnk.Description='Image Wrangler by Wired West'
$lnk.Save()
