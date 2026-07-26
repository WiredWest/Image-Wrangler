[CmdletBinding()]
param()

$ErrorActionPreference='Stop'

$appRoot=Join-Path $env:LOCALAPPDATA 'Wired West\Image Wrangler\App'
$source=Join-Path $appRoot 'native-src\ImageWranglerHeic.cpp'
$sourceText=Get-Content -LiteralPath $source -Raw
if($sourceText -notmatch '#define\s+NOMINMAX'){
    throw 'HEIC helper source preflight failed: NOMINMAX is missing.'
}
if($sourceText -match 'std::(min|max)\s*\('){
    throw 'HEIC helper source preflight failed: unprotected std::min/std::max remains.'
}
Write-Host 'HEIC helper source preflight passed.' -ForegroundColor Green

$outDir=Join-Path $appRoot 'native'
$exe=Join-Path $outDir 'ImageWranglerHeic.exe'
$obj=Join-Path $outDir 'ImageWranglerHeic.obj'

if(-not(Test-Path -LiteralPath $source)){
    throw "HEIC helper source not found: $source"
}

New-Item -ItemType Directory -Path $outDir -Force|Out-Null
Remove-Item -LiteralPath $exe,$obj -Force -ErrorAction SilentlyContinue

$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if(-not(Test-Path -LiteralPath $vswhere)){
    throw 'Visual Studio C++ Build Tools were not found.'
}

$installPath=& $vswhere -latest -products * `
    -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
    -property installationPath

if(-not $installPath){
    throw 'Visual C++ x64 build tools are not installed.'
}

$vcvars=Join-Path $installPath 'VC\Auxiliary\Build\vcvars64.bat'
if(-not(Test-Path -LiteralPath $vcvars)){
    throw "vcvars64.bat not found: $vcvars"
}

$cmd='call "'+$vcvars+'" >nul && cl.exe /nologo /std:c++17 /EHsc /MD /O2 /DNOMINMAX /DUNICODE /D_UNICODE /Fo"'+$obj+'" /Fe"'+$exe+'" "'+$source+'" /link windowscodecs.lib ole32.lib oleaut32.lib propsys.lib uuid.lib'

Write-Host 'Building Windows HEIC encoder helper...' -ForegroundColor Cyan
& cmd.exe /d /s /c $cmd

if($LASTEXITCODE -ne 0 -or -not(Test-Path -LiteralPath $exe)){
    throw "Windows HEIC helper build failed (exit $LASTEXITCODE)."
}

Write-Host "Built: $exe" -ForegroundColor Green
Write-Host 'Probing Windows HEIF encoder...' -ForegroundColor Cyan

$probe=& $exe --probe 2>&1 | Out-String
if($LASTEXITCODE -ne 0){
    Write-Host $probe.Trim() -ForegroundColor Red

    Write-Host ''
    Write-Host 'Windows image codec packages detected:' -ForegroundColor Yellow
    Get-AppxPackage -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Name -match 'HEIF|HEVC' -or
            $_.PackageFamilyName -match 'HEIF|HEVC'
        } |
        Select-Object Name,Version,PackageFamilyName |
        Format-Table -AutoSize

    throw 'Windows HEIF encoder probe failed. See the message above.'
}

Write-Host $probe.Trim() -ForegroundColor Green
