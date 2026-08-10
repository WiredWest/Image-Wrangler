$ErrorActionPreference='SilentlyContinue'
$marker='HKCU:\Software\Wired West\Image Wrangler\NativeShell'
$dll=$null
try{$dll=(Get-ItemProperty -LiteralPath $marker -Name DllPath -ErrorAction Stop).DllPath}catch{}
if($dll -and (Test-Path -LiteralPath $dll)){
    Start-Process "$env:WINDIR\System32\regsvr32.exe" -ArgumentList @('/u','/s',$dll) -Wait -WindowStyle Hidden
}

$classes='HKCU:\Software\Classes'
foreach($ext in @('.jpg','.jpeg','.png','.webp','.heic','.heif','.tif','.tiff','.bmp','.gif','.pdf')){
    Remove-Item -LiteralPath (Join-Path $classes ("SystemFileAssociations\$ext\shell\ImageWrangler")) -Recurse -Force
    Remove-Item -LiteralPath (Join-Path $classes ("SystemFileAssociations\$ext\shellex\ContextMenuHandlers\ImageWrangler")) -Recurse -Force
}
Remove-Item -LiteralPath (Join-Path $classes 'Directory\shell\ImageWrangler') -Recurse -Force
Remove-Item -LiteralPath (Join-Path $classes 'Directory\shellex\ContextMenuHandlers\ImageWrangler') -Recurse -Force
Remove-Item -LiteralPath $marker -Recurse -Force
