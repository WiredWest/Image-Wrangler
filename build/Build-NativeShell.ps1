[CmdletBinding()]
param([switch]$Install)

$ErrorActionPreference='Stop'

$sourceRoot=Join-Path $PSScriptRoot 'files\native-src'
$appRoot=Join-Path $env:LOCALAPPDATA 'Wired West\Image Wrangler\App'
$outDir=Join-Path $appRoot 'native'
New-Item -ItemType Directory -Path $outDir -Force|Out-Null

$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if(-not(Test-Path $vswhere)){
    Write-Host 'Visual Studio C++ Build Tools were not found.' -ForegroundColor Yellow
    exit 20
}

$installPath=& $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if(-not $installPath){
    Write-Host 'Visual C++ x64 build tools are not installed.' -ForegroundColor Yellow
    exit 20
}

$vcvars=Join-Path $installPath 'VC\Auxiliary\Build\vcvars64.bat'
if(-not(Test-Path $vcvars)){throw "vcvars64.bat not found: $vcvars"}

$cpp=Join-Path $sourceRoot 'ImageWranglerShell.cpp'
$preflight=Join-Path $PSScriptRoot 'Test-NativeSource.ps1'
& $preflight -Source $cpp

$def=Join-Path $sourceRoot 'ImageWranglerShell.def'
$dll=Join-Path $outDir 'ImageWranglerShell-v24.dll'
$obj=Join-Path $outDir 'ImageWranglerShell-v24.obj'

Remove-Item -LiteralPath $dll -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $obj -Force -ErrorAction SilentlyContinue

$cmd='call "'+$vcvars+'" >nul && cl.exe /nologo /std:c++17 /EHsc /MD /O2 /LD /DUNICODE /D_UNICODE /Fo"'+$obj+'" "'+$cpp+'" /link /DEF:"'+$def+'" /OUT:"'+$dll+'" ole32.lib shell32.lib user32.lib gdi32.lib advapi32.lib'
Write-Host 'Building native Image Wrangler shell extension...' -ForegroundColor Cyan
& cmd.exe /d /s /c $cmd
if($LASTEXITCODE -ne 0 -or -not(Test-Path $dll)){
    throw "Native shell extension build failed (exit $LASTEXITCODE)."
}

Write-Host "Built: $dll" -ForegroundColor Green

# Verify required COM exports before registration.
$verifyCmd='call "'+$vcvars+'" >nul && dumpbin.exe /nologo /exports "'+$dll+'"'
$exports=(& cmd.exe /d /s /c $verifyCmd | Out-String)
foreach($required in @('DllCanUnloadNow','DllGetClassObject','DllRegisterServer','DllUnregisterServer')){
    if($exports -notmatch [regex]::Escape($required)){
        throw "Built DLL is missing required COM export: $required"
    }
}
Write-Host 'Verified COM DLL exports.' -ForegroundColor Green

if($Install){
    foreach($requiredScript in @(
        (Join-Path $appRoot 'src\ImageWrangler.ps1'),
        (Join-Path $appRoot 'src\Invoke-ImageWranglerShell.ps1'),
        (Join-Path $appRoot 'src\ImageWrangler.Settings.ps1')
    )){
        if(-not(Test-Path -LiteralPath $requiredScript)){
            throw "Required Image Wrangler script is missing: $requiredScript"
        }
    }
    Write-Host 'Verified native launcher target scripts.' -ForegroundColor Green

    & (Join-Path $appRoot 'src\Sync-NativeShellPresets.ps1')

    # Remove only the static Image Wrangler menu associations.
    $classes='HKCU:\Software\Classes'
    foreach($ext in @('.jpg','.jpeg','.png','.webp','.heic','.heif','.tif','.tiff','.bmp','.gif','.pdf')){
        Remove-Item -LiteralPath (Join-Path $classes ("SystemFileAssociations\$ext\shell\ImageWrangler")) -Recurse -Force -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath (Join-Path $classes 'Directory\shell\ImageWrangler') -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $classes 'ImageWrangler.Fallback.v20') -Recurse -Force -ErrorAction SilentlyContinue

    & "$env:WINDIR\System32\regsvr32.exe" /s $dll
    if($LASTEXITCODE -ne 0){throw "regsvr32 failed with exit code $LASTEXITCODE"}

    $marker='HKCU:\Software\Wired West\Image Wrangler\NativeShell'
    New-Item -Path $marker -Force|Out-Null
    New-ItemProperty $marker -Name Enabled -Value 1 -PropertyType DWord -Force|Out-Null
    New-ItemProperty $marker -Name DllPath -Value $dll -PropertyType String -Force|Out-Null
    New-ItemProperty $marker -Name CLSID -Value '{D2E1A5CC-84C2-47C0-93D1-6E9C8A418F22}' -PropertyType String -Force|Out-Null
    New-ItemProperty $marker -Name Version -Value '0.1.24-preview' -PropertyType String -Force|Out-Null

    Write-Host 'Native Image Wrangler context menu registered.' -ForegroundColor Green
}
