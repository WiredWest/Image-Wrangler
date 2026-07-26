$ErrorActionPreference='Stop'

$appRoot=Join-Path $env:LOCALAPPDATA 'Wired West\Image Wrangler\App'
$helper=Join-Path $appRoot 'native\ImageWranglerHeic.exe'
$testJpg=Join-Path $PSScriptRoot 'IMAGE-WRANGLER-TEST-IMAGE.jpg'
$temp=Join-Path $env:TEMP ('ImageWrangler-WIC-Test-'+[guid]::NewGuid().ToString('N')+'.heic')

if(-not(Test-Path -LiteralPath $helper)){throw "HEIC helper missing: $helper"}
if(-not(Test-Path -LiteralPath $testJpg)){throw "Test JPG missing: $testJpg"}

Write-Host 'Probing Windows HEIF encoder...' -ForegroundColor Cyan
$probe=& $helper --probe 2>&1 | Out-String
if($LASTEXITCODE -ne 0){
    Write-Host $probe.Trim() -ForegroundColor Red
    exit 2
}
Write-Host $probe.Trim() -ForegroundColor Green

try{
    Write-Host 'Direct JPG -> HEIC through Windows WIC (no ImageMagick)...' -ForegroundColor Cyan
    $result=& $helper $testJpg $temp 90 1200 0 1 2>&1 | Out-String
    if($LASTEXITCODE -ne 0){
        Write-Host $result.Trim() -ForegroundColor Red
        exit 3
    }

    if(-not(Test-Path -LiteralPath $temp)){
        throw 'Helper returned success but no HEIC file exists.'
    }

    Write-Host ("Encoder result: {0}" -f $result.Trim()) -ForegroundColor Green

    $sizeResult=& $helper --size $temp 2>&1 | Out-String
    if($LASTEXITCODE -ne 0){
        Write-Host $sizeResult.Trim() -ForegroundColor Red
        exit 4
    }

    Write-Host ("Decoded HEIC size: {0}" -f $sizeResult.Trim()) -ForegroundColor Green
    Write-Host ("PASS: {0:N0} bytes" -f (Get-Item -LiteralPath $temp).Length) -ForegroundColor Green
}
finally{
    Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
}
