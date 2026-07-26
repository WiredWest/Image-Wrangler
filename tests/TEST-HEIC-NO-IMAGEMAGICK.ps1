$ErrorActionPreference='Stop'

$appRoot=Join-Path $env:LOCALAPPDATA 'Wired West\Image Wrangler\App'
$core=Join-Path $appRoot 'src\ImageWrangler.Core.psm1'
$helper=Join-Path $appRoot 'native\ImageWranglerHeic.exe'
$testJpg=Join-Path $PSScriptRoot 'IMAGE-WRANGLER-TEST-IMAGE.jpg'
$temp=Join-Path $env:TEMP ('ImageWrangler-HEIC-NoMagick-'+[guid]::NewGuid().ToString('N')+'.heic')

Import-Module $core -Force

Write-Host 'Dependency status (ImageMagick is NOT executed by this check):' -ForegroundColor Cyan
$d=Get-IWDependencyStatus
Write-Host "  ImageMagick path: $($d.ImageMagick)"
Write-Host "  HEIC ready:       $($d.HeicSupported)"
Write-Host "  HEIC mode:        $($d.HeicMode)"
Write-Host "  HEIC helper:      $($d.HeicHelper)"
Write-Host "  Probe:            $($d.HeicHelperMessage)"

if(-not $d.HeicSupported){
    throw 'Windows HEIC helper is not ready.'
}

Write-Host ''
Write-Host 'Direct JPG -> HEIC through Windows helper only...' -ForegroundColor Cyan
$result=& $helper $testJpg $temp 90 0 0 1 2>&1 | Out-String
if($LASTEXITCODE -ne 0){
    Write-Host $result.Trim() -ForegroundColor Red
    exit 2
}

if(-not(Test-Path -LiteralPath $temp)){
    throw 'No HEIC output was created.'
}

Write-Host ("PASS: {0:N0} bytes" -f (Get-Item -LiteralPath $temp).Length) -ForegroundColor Green
Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
