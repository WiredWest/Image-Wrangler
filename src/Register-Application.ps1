[CmdletBinding()]
param()

$ErrorActionPreference='Stop'
$appRoot=Split-Path -Parent $PSScriptRoot
$icon=Join-Path $appRoot 'assets\ImageWrangler-App.ico'
$launcher=Join-Path $PSScriptRoot 'Launch-ImageWrangler.vbs'
$uninstallLauncher=Join-Path $PSScriptRoot 'Uninstall-ImageWrangler.vbs'

$ws=New-Object -ComObject WScript.Shell

# Desktop shortcut
$desktop=[Environment]::GetFolderPath('Desktop')
$lnk=$ws.CreateShortcut((Join-Path $desktop 'Image Wrangler.lnk'))
$lnk.TargetPath="$env:WINDIR\System32\wscript.exe"
$lnk.Arguments='//B //NoLogo "'+$launcher+'"'
$lnk.WorkingDirectory=$appRoot
$lnk.IconLocation="$icon,0"
$lnk.Description='Image Wrangler by Wired West'
$lnk.Save()

# Start Menu shortcut
$start=[Environment]::GetFolderPath('Programs')
$folder=Join-Path $start 'Wired West'
New-Item -ItemType Directory -Path $folder -Force|Out-Null
$lnk=$ws.CreateShortcut((Join-Path $folder 'Image Wrangler.lnk'))
$lnk.TargetPath="$env:WINDIR\System32\wscript.exe"
$lnk.Arguments='//B //NoLogo "'+$launcher+'"'
$lnk.WorkingDirectory=$appRoot
$lnk.IconLocation="$icon,0"
$lnk.Description='Image Wrangler by Wired West'
$lnk.Save()

# Installed Apps entry
$key='HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ImageWrangler'
New-Item -Path $key -Force|Out-Null
New-ItemProperty $key -Name DisplayName -Value 'Image Wrangler' -PropertyType String -Force|Out-Null
New-ItemProperty $key -Name DisplayVersion -Value '0.1.3' -PropertyType String -Force|Out-Null
New-ItemProperty $key -Name Publisher -Value 'Wired West' -PropertyType String -Force|Out-Null
New-ItemProperty $key -Name DisplayIcon -Value $icon -PropertyType String -Force|Out-Null
New-ItemProperty $key -Name InstallLocation -Value $appRoot -PropertyType String -Force|Out-Null
New-ItemProperty $key -Name UninstallString -Value ('wscript.exe //B //NoLogo "'+$uninstallLauncher+'"') -PropertyType String -Force|Out-Null
New-ItemProperty $key -Name NoModify -Value 1 -PropertyType DWord -Force|Out-Null
New-ItemProperty $key -Name NoRepair -Value 0 -PropertyType DWord -Force|Out-Null
