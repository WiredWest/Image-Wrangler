$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms

$r=[Windows.Forms.MessageBox]::Show(
    "Remove Image Wrangler from this computer?`r`n`r`nYour settings and logs can be retained for a future reinstall.",
    'Uninstall Image Wrangler',
    [Windows.Forms.MessageBoxButtons]::YesNo,
    [Windows.Forms.MessageBoxIcon]::Warning
)
if($r -ne [Windows.Forms.DialogResult]::Yes){exit 0}

$appRoot=Split-Path -Parent $PSScriptRoot
$dataRoot=Split-Path -Parent $appRoot

try{
    if(Test-Path (Join-Path $PSScriptRoot 'Unregister-ClassicContextMenu.ps1')){
        & (Join-Path $PSScriptRoot 'Unregister-ClassicContextMenu.ps1') | Out-Null
    }
}catch{}

# Remove shortcuts and Installed Apps entry.
Remove-Item (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Image Wrangler.lnk') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path ([Environment]::GetFolderPath('Programs')) 'Wired West\Image Wrangler.lnk') -Force -ErrorAction SilentlyContinue
Remove-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ImageWrangler' -Recurse -Force -ErrorAction SilentlyContinue

$keep=[Windows.Forms.MessageBox]::Show(
    "Keep Image Wrangler settings and logs?`r`n`r`nChoose Yes to keep them, or No to remove all Image Wrangler user data.",
    'Image Wrangler',
    [Windows.Forms.MessageBoxButtons]::YesNo,
    [Windows.Forms.MessageBoxIcon]::Question
)

# Delete application after spawning a delayed cleanup process because this script lives inside it.
$cleanup = Join-Path $env:TEMP ('ImageWrangler-Uninstall-'+[guid]::NewGuid().ToString('N')+'.ps1')
$removeData = ($keep -eq [Windows.Forms.DialogResult]::No)
$script = @"
Start-Sleep -Milliseconds 900
Remove-Item -LiteralPath '$appRoot' -Recurse -Force -ErrorAction SilentlyContinue
if(`$$removeData){
    Remove-Item -LiteralPath '$dataRoot' -Recurse -Force -ErrorAction SilentlyContinue
}
Remove-Item -LiteralPath `$MyInvocation.MyCommand.Path -Force -ErrorAction SilentlyContinue
"@
Set-Content -LiteralPath $cleanup -Value $script -Encoding UTF8

Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @(
    '-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+$cleanup+'"')
)

[Windows.Forms.MessageBox]::Show('Image Wrangler has been removed.','Image Wrangler',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Information)|Out-Null
