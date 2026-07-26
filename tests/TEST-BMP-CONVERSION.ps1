$ErrorActionPreference='Stop'

$appRoot=Join-Path $env:LOCALAPPDATA 'Wired West\Image Wrangler\App'
$core=Join-Path $appRoot 'src\ImageWrangler.Core.psm1'
$testJpg=Join-Path $PSScriptRoot 'IMAGE-WRANGLER-TEST-IMAGE.jpg'
$temp=Join-Path $env:TEMP ('ImageWrangler-BMP-Test-'+[guid]::NewGuid().ToString('N')+'.bmp')

if(-not(Test-Path -LiteralPath $core)){throw "Core module missing: $core"}
if(-not(Test-Path -LiteralPath $testJpg)){throw "Test JPG missing: $testJpg"}

Import-Module $core -Force
$d=Get-IWDependencyStatus

if(-not $d.ImageMagick){
    throw 'ImageMagick was not found.'
}

Write-Host "ImageMagick: $($d.ImageMagick)" -ForegroundColor Cyan
Write-Host 'Testing direct JPG -> BMP conversion...' -ForegroundColor Cyan

try{
    Invoke-IWMagickEncode `
        -Magick $d.ImageMagick `
        -InputPath $testJpg `
        -OutputPath $temp `
        -Quality 90 `
        -StripMetadata $false `
        -NeverUpscale $true

    if(-not(Test-Path -LiteralPath $temp)){
        throw 'BMP output was not created.'
    }

    $dims=Get-IWImageDimensions -Path $temp -Magick $d.ImageMagick

    Write-Host ("PASS: BMP created ({0:N0} bytes, {1}x{2})." -f `
        (Get-Item -LiteralPath $temp).Length,$dims.Width,$dims.Height) -ForegroundColor Green
}
finally{
    Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
}
