$ErrorActionPreference='Stop'

$appRoot=Join-Path $env:LOCALAPPDATA 'Wired West\Image Wrangler\App'
$core=Join-Path $appRoot 'src\ImageWrangler.Core.psm1'
$testJpg=Join-Path $PSScriptRoot 'IMAGE-WRANGLER-TEST-IMAGE.jpg'

if(-not(Test-Path -LiteralPath $core)){throw "Core module missing: $core"}
if(-not(Test-Path -LiteralPath $testJpg)){throw "Test JPG missing: $testJpg"}

Import-Module $core -Force

$dep=Get-IWDependencyStatus
Write-Host "ImageMagick: $($dep.ImageMagick)" -ForegroundColor Cyan
Write-Host "HEIC write support: $($dep.HeicSupported)"
Write-Host "HEIC mode: $($dep.HeicMode)"
Write-Host "HEIC encoder: $($dep.HeicImageMagick)"
Write-Host ''

if(-not $dep.HeicSupported -or -not $dep.HeicImageMagick){
    Write-Host 'FAIL: no writable HEIC encoder was found.' -ForegroundColor Red
    Write-Host 'ImageMagick HEIC writing requires the libheif delegate.'
    exit 2
}

$tmp=Join-Path $env:TEMP ('ImageWrangler-HEIC-Test-'+[guid]::NewGuid().ToString('N')+'.heic')

try{
    Write-Host 'Testing a real JPG -> HEIC encode...' -ForegroundColor Cyan
    Invoke-IWMagickEncode $dep.HeicImageMagick $testJpg $tmp $null $null 90 $false $true

    if(-not(Test-Path -LiteralPath $tmp)){throw 'HEIC file was not created.'}
    $size=(Get-Item -LiteralPath $tmp).Length
    Write-Host ("PASS: HEIC encode succeeded ({0:N0} bytes)." -f $size) -ForegroundColor Green
}
catch{
    Write-Host 'FAIL: HEIC encode failed.' -ForegroundColor Red
    Write-Host $_.Exception.Message
    exit 3
}
finally{
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
}
