[CmdletBinding()]
param([switch]$Refresh)

$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot 'ImageWrangler.Core.psm1') -Force

$appRoot=Get-IWAppRoot
$icon=Join-Path $appRoot 'assets\ImageWrangler-ContextMenu.ico'
$vbs=Join-Path $PSScriptRoot 'Invoke-ImageWranglerShell.vbs'
$resizeVbs=Join-Path $PSScriptRoot 'Launch-ResizeQuick.vbs'
$settingsVbs=Join-Path $PSScriptRoot 'Launch-ImageWrangler.vbs'
$classes='HKCU:\Software\Classes'

function New-Key([string]$Path){
    if(-not(Test-Path -LiteralPath $Path)){New-Item -Path $Path -Force|Out-Null}
    return $Path
}
function Set-Default([string]$Path,[string]$Value=''){
    New-Key $Path|Out-Null
    Set-Item -LiteralPath $Path -Value $Value
}
function Add-Verb($ShellRoot,$Key,$Title,$Verb,[int]$Flags=0){
    $p=New-Key (Join-Path $ShellRoot $Key)
    New-ItemProperty $p -Name MUIVerb -Value $Title -PropertyType String -Force|Out-Null
    if($Flags){New-ItemProperty $p -Name CommandFlags -Value $Flags -PropertyType DWord -Force|Out-Null}
    $cmd=New-Key (Join-Path $p 'command')
    Set-Default $cmd ('wscript.exe //B //NoLogo "{0}" "{1}" "%1"' -f $vbs,$Verb)
}
function Add-Resize($ShellRoot,$Key,$Title,$Mode,[int]$Flags=0){
    $p=New-Key (Join-Path $ShellRoot $Key)
    New-ItemProperty $p -Name MUIVerb -Value $Title -PropertyType String -Force|Out-Null
    if($Flags){New-ItemProperty $p -Name CommandFlags -Value $Flags -PropertyType DWord -Force|Out-Null}
    $cmd=New-Key (Join-Path $p 'command')
    Set-Default $cmd ('wscript.exe //B //NoLogo "{0}" "{1}" "%1"' -f $resizeVbs,$Mode)
}
function Add-Settings($ShellRoot){
    $p=New-Key (Join-Path $ShellRoot '99Settings')
    New-ItemProperty $p -Name MUIVerb -Value 'Image Wrangler Settings...' -PropertyType String -Force|Out-Null
    New-ItemProperty $p -Name Position -Value 'Bottom' -PropertyType String -Force|Out-Null
    $cmd=New-Key (Join-Path $p 'command')
    Set-Default $cmd ('wscript.exe //B //NoLogo "{0}"' -f $settingsVbs)
}

$main='ImageWrangler.Fallback.v20'
Remove-Item -LiteralPath (Join-Path $classes $main) -Recurse -Force -ErrorAction SilentlyContinue
$mainShell=New-Key (Join-Path (Join-Path $classes $main) 'shell')

Add-Verb $mainShell '10Jpeg' 'Convert to JPEG' 'format:jpg'
Add-Verb $mainShell '11Png' 'Convert to PNG' 'format:png'
Add-Verb $mainShell '12Heic' 'Convert to HEIC' 'format:heic'
Add-Verb $mainShell '13Tiff' 'Convert to TIFF' 'format:tiff'
Add-Verb $mainShell '14Bmp' 'Convert to BMP' 'format:bmp'
Add-Verb $mainShell '15Gif' 'Convert to GIF' 'format:gif'
Add-Verb $mainShell '16Webp' 'Convert to WEBP' 'format:webp'

Add-Verb $mainShell '30Pdf' 'Convert to PDF' 'format:pdf' 0x20
Add-Verb $mainShell '31OptPdf' 'Convert to Optimized PDF' 'imagepdf:Optimized'

Add-Resize $mainShell '50Width' 'Resize by Width...' 'Width' 0x20
Add-Resize $mainShell '51Height' 'Resize by Height...' 'Height'
Add-Resize $mainShell '52FileSize' 'Resize to File Size...' 'FileSize'

Add-Settings $mainShell

$imageExt=@('.jpg','.jpeg','.png','.webp','.heic','.heif','.tif','.tiff','.bmp','.gif')
foreach($ext in $imageExt){
    $root=Join-Path $classes ("SystemFileAssociations\$ext\shell\ImageWrangler")
    Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue
    New-Key $root|Out-Null
    New-ItemProperty $root -Name MUIVerb -Value 'Image Wrangler' -PropertyType String -Force|Out-Null
    New-ItemProperty $root -Name Icon -Value $icon -PropertyType String -Force|Out-Null
    New-ItemProperty $root -Name ExtendedSubCommandsKey -Value $main -PropertyType String -Force|Out-Null
}

# PDF fallback remains small and direct.
$pdfRoot=Join-Path $classes 'SystemFileAssociations\.pdf\shell\ImageWrangler'
Remove-Item $pdfRoot -Recurse -Force -ErrorAction SilentlyContinue
New-Key $pdfRoot|Out-Null
New-ItemProperty $pdfRoot -Name MUIVerb -Value 'Image Wrangler' -PropertyType String -Force|Out-Null
New-ItemProperty $pdfRoot -Name Icon -Value $icon -PropertyType String -Force|Out-Null
$pdfExt=New-Key (Join-Path $pdfRoot 'ExtendedSubCommandsKey\shell')
Add-Verb $pdfExt '10Balanced' 'Optimize PDF' 'pdf:Balanced'
Add-Verb $pdfExt '11Quality' 'Maximum Quality' 'pdf:MaximumQuality'
Add-Verb $pdfExt '12Smallest' 'Smallest File' 'pdf:Smallest'
Add-Settings $pdfExt

Write-Host 'Safe fallback Image Wrangler menu registered.' -ForegroundColor Green
