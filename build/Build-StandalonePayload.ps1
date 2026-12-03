[CmdletBinding()]
param(
    [string]$OutputRoot
)

$ErrorActionPreference='Stop'
$repoRoot=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if(-not $OutputRoot){$OutputRoot=Join-Path $repoRoot 'dist'}
$version=((Get-Content -LiteralPath (Join-Path $repoRoot 'VERSION.txt') -Raw).Trim())
$safeVersion=($version -replace '[^A-Za-z0-9._-]','-')
$payload=Join-Path $OutputRoot 'payload'
$objDir=Join-Path $OutputRoot 'obj'

Remove-Item -LiteralPath $payload,$objDir -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path $payload,$objDir -Force|Out-Null

function Copy-Tree([string]$Source,[string]$Destination){
    if(-not(Test-Path -LiteralPath $Source)){return}
    New-Item -ItemType Directory -Path $Destination -Force|Out-Null
    Copy-Item -Path (Join-Path $Source '*') -Destination $Destination -Recurse -Force
}

function Invoke-Native([string]$File,[object[]]$Arguments){
    $old=$ErrorActionPreference
    try{
        $ErrorActionPreference='Continue'
        $output=(& $File @Arguments 2>&1 | Out-String)
        $code=$LASTEXITCODE
    }finally{$ErrorActionPreference=$old}
    if($code -ne 0){throw "$File failed with exit code $code.`r`n$output"}
    return $output
}

Write-Host "Building Image Wrangler $version standalone payload..." -ForegroundColor Cyan

# Application source/data.
Copy-Tree (Join-Path $repoRoot 'src') (Join-Path $payload 'src')
Copy-Tree (Join-Path $repoRoot 'assets') (Join-Path $payload 'assets')
Copy-Tree (Join-Path $repoRoot 'config') (Join-Path $payload 'config')
Copy-Tree (Join-Path $repoRoot 'licenses') (Join-Path $payload 'licenses')
New-Item -ItemType Directory -Path (Join-Path $payload 'tools'),(Join-Path $payload 'native'),(Join-Path $payload 'Test'),(Join-Path $payload 'installer') -Force|Out-Null
Set-Content -LiteralPath (Join-Path $payload 'VERSION.txt') -Value $version -Encoding ASCII
Set-Content -LiteralPath (Join-Path $payload 'INSTALLER-MANAGED.txt') -Value "Image Wrangler $version - Inno Setup managed" -Encoding ASCII

$testJpg=Join-Path $repoRoot 'tests\IMAGE-WRANGLER-TEST-IMAGE.jpg'
if(-not(Test-Path -LiteralPath $testJpg)){throw 'Standard Image Wrangler test JPG is missing from tests.'}
Copy-Item -LiteralPath $testJpg -Destination (Join-Path $payload 'Test\IMAGE-WRANGLER-TEST-IMAGE.jpg') -Force

# Installer-aware compatibility files used by the existing Settings UI.
Copy-Item -LiteralPath (Join-Path $repoRoot 'installer\Register-ExplorerIntegration.ps1') -Destination (Join-Path $payload 'src\Register-ClassicContextMenu.ps1') -Force
Copy-Item -LiteralPath (Join-Path $repoRoot 'installer\Unregister-ExplorerIntegration.ps1') -Destination (Join-Path $payload 'src\Unregister-ClassicContextMenu.ps1') -Force
Copy-Item -LiteralPath (Join-Path $repoRoot 'installer\Register-Application-Installer.ps1') -Destination (Join-Path $payload 'src\Register-Application.ps1') -Force
Copy-Item -LiteralPath (Join-Path $repoRoot 'installer\Uninstall-ImageWrangler.vbs') -Destination (Join-Path $payload 'src\Uninstall-ImageWrangler.vbs') -Force
Copy-Item -LiteralPath (Join-Path $repoRoot 'installer\Installer-Actions.ps1') -Destination (Join-Path $payload 'installer\Installer-Actions.ps1') -Force
Copy-Item -LiteralPath (Join-Path $repoRoot 'installer\THIRD-PARTY-NOTICES.txt') -Destination (Join-Path $payload 'licenses\THIRD-PARTY-NOTICES.txt') -Force

# Locate MSVC x64 toolchain.
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if(-not(Test-Path -LiteralPath $vswhere)){throw 'vswhere.exe was not found.'}
$vs=& $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if(-not $vs){throw 'MSVC x64 build tools are not available.'}
$vcvars=Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
if(-not(Test-Path -LiteralPath $vcvars)){throw "vcvars64.bat missing: $vcvars"}

function Invoke-Msvc([string]$Command){
    & cmd.exe /d /s /c ('call "'+$vcvars+'" >nul && '+$Command)
    if($LASTEXITCODE -ne 0){throw "MSVC command failed with exit code $LASTEXITCODE.`r`n$Command"}
}

# Native Explorer shell extension. Static CRT keeps target systems independent
# of a separately installed VC++ runtime.
$shellCpp=Join-Path $repoRoot 'native-src\ImageWranglerShell.cpp'
$shellDef=Join-Path $repoRoot 'native-src\ImageWranglerShell.def'
$shellDll=Join-Path $payload ("native\ImageWranglerShell-v$safeVersion.dll")
$shellObj=Join-Path $objDir 'ImageWranglerShell.obj'
Invoke-Msvc ('cl.exe /nologo /std:c++17 /EHsc /MT /O2 /LD /DUNICODE /D_UNICODE /Fo"'+$shellObj+'" "'+$shellCpp+'" /link /DEF:"'+$shellDef+'" /OUT:"'+$shellDll+'" ole32.lib shell32.lib user32.lib gdi32.lib advapi32.lib')

$exports=& cmd.exe /d /s /c ('call "'+$vcvars+'" >nul && dumpbin.exe /nologo /exports "'+$shellDll+'"') | Out-String
foreach($required in @('DllCanUnloadNow','DllGetClassObject','DllRegisterServer','DllUnregisterServer')){
    if($exports -notmatch [regex]::Escape($required)){throw "Shell DLL missing required export: $required"}
}

# Windows WIC HEIC helper.
$heicCpp=Join-Path $repoRoot 'native-src\ImageWranglerHeic.cpp'
$heicExe=Join-Path $payload 'native\ImageWranglerHeic.exe'
$heicObj=Join-Path $objDir 'ImageWranglerHeic.obj'
Invoke-Msvc ('cl.exe /nologo /std:c++17 /EHsc /MT /O2 /DNOMINMAX /DUNICODE /D_UNICODE /Fo"'+$heicObj+'" /Fe"'+$heicExe+'" "'+$heicCpp+'" /link windowscodecs.lib ole32.lib oleaut32.lib propsys.lib uuid.lib')

# GUI settings launcher.
$launcherCpp=Join-Path $repoRoot 'native-src\ImageWranglerLauncher.cpp'
$launcherExe=Join-Path $payload 'ImageWrangler.exe'
$launcherObj=Join-Path $objDir 'ImageWranglerLauncher.obj'
Invoke-Msvc ('cl.exe /nologo /std:c++17 /EHsc /MT /O2 /DNOMINMAX /DUNICODE /D_UNICODE /Fo"'+$launcherObj+'" /Fe"'+$launcherExe+'" "'+$launcherCpp+'" /link /SUBSYSTEM:WINDOWS shell32.lib user32.lib')

# -------------------------------------------------------------------
# Vendor tested third-party runtime dependencies into the installer.
# -------------------------------------------------------------------
$deps=Join-Path $OutputRoot 'dependency-downloads'
Remove-Item -LiteralPath $deps -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path $deps -Force|Out-Null

$imVersion='7.1.2-27'
$imAsset="ImageMagick-$imVersion-portable-Q16-HDRI-x64.7z"
$imUrl="https://github.com/ImageMagick/ImageMagick/releases/download/$imVersion/$imAsset"
$imArchive=Join-Path $deps $imAsset
Write-Host 'Downloading pinned ImageMagick runtime...' -ForegroundColor Cyan
Invoke-WebRequest -UseBasicParsing -Uri $imUrl -OutFile $imArchive

$imExtract=Join-Path $deps 'ImageMagick'
New-Item -ItemType Directory -Path $imExtract -Force|Out-Null
& tar.exe -xf $imArchive -C $imExtract
if($LASTEXITCODE -ne 0){throw 'ImageMagick portable archive extraction failed.'}
$imMagick=Get-ChildItem -LiteralPath $imExtract -Filter magick.exe -File -Recurse | Select-Object -First 1
if(-not $imMagick){throw 'magick.exe was not found in the ImageMagick package.'}
$imRoot=$imMagick.Directory.FullName
$imPayload = Join-Path $payload 'tools\ImageMagick-Portable'
Copy-Tree $imRoot $imPayload

# The portable ImageMagick binary still imports the Microsoft OpenMP runtime.
# Use the x64 distributable from the same Visual Studio toolchain, app-locally.
$redistRoot = Join-Path $vs 'VC\Redist\MSVC'
$openMpRuntime = Get-ChildItem -Path (Join-Path $redistRoot '*\x64\Microsoft.VC*.OpenMP\vcomp140.dll') -File |
    Sort-Object { [version]$_.Directory.Parent.Parent.Name } -Descending |
    Select-Object -First 1
if(-not $openMpRuntime){throw 'The x64 Visual C++ OpenMP redistributable vcomp140.dll was not found.'}
Copy-Item -LiteralPath $openMpRuntime.FullName -Destination $imPayload -Force

# Validate key formats from the copied, relocatable runtime.
$payloadMagick=Join-Path $payload 'tools\ImageMagick-Portable\magick.exe'
foreach($ext in @('jpg','png','bmp','tiff','gif','webp')){
    $dest=Join-Path $deps ("im-test.$ext")
    Invoke-Native $payloadMagick @($testJpg,'-auto-orient',$dest) | Out-Null
    if(-not(Test-Path -LiteralPath $dest) -or (Get-Item $dest).Length -le 0){throw "ImageMagick $ext validation failed."}
}
@(
    "Verified=$(Get-Date -Format o)"
    "ImageMagick=$imVersion"
    'InstallerBuild=PASS'
) | Set-Content -LiteralPath (Join-Path $payload 'tools\ImageMagick-Portable\IMAGE-WRANGLER-PORTABLE-VERIFIED.txt') -Encoding ASCII

$qVersion='12.3.2'
$qAsset="qpdf-$qVersion-msvc64.zip"
$qUrl="https://github.com/qpdf/qpdf/releases/download/v$qVersion/$qAsset"
$qArchive=Join-Path $deps $qAsset
Write-Host 'Downloading pinned qpdf runtime...' -ForegroundColor Cyan
Invoke-WebRequest -UseBasicParsing -Uri $qUrl -OutFile $qArchive
$expectedQpdfHash='8941870a604e7c87ed24566b038d46c24ce76616254d2383c578f60c0677f202'
$actualQpdfHash=(Get-FileHash -Algorithm SHA256 -LiteralPath $qArchive).Hash.ToLowerInvariant()
if($actualQpdfHash -ne $expectedQpdfHash){throw "qpdf SHA-256 mismatch. Expected $expectedQpdfHash; got $actualQpdfHash"}

$qExtract=Join-Path $deps 'qpdf'
Expand-Archive -LiteralPath $qArchive -DestinationPath $qExtract -Force
$qExe=Get-ChildItem -LiteralPath $qExtract -Filter qpdf.exe -File -Recurse | Select-Object -First 1
if(-not $qExe){throw 'qpdf.exe was not found in the qpdf package.'}
$qRoot=Split-Path -Parent (Split-Path -Parent $qExe.FullName)
Copy-Tree $qRoot (Join-Path $payload 'tools\qpdf')
$payloadQpdf=Join-Path $payload 'tools\qpdf\bin\qpdf.exe'
Invoke-Native $payloadQpdf @('--version') | Out-Null

# Copy dependency-provided licenses/notices where available.
$thirdParty=Join-Path $payload 'licenses\third-party'
New-Item -ItemType Directory -Path $thirdParty -Force|Out-Null
Get-ChildItem -LiteralPath $imRoot -File -Recurse -ErrorAction SilentlyContinue |
    Where-Object {$_.Name -match '^(LICENSE|NOTICE|COPYING|AUTHORS)(\.|$)'} |
    ForEach-Object {Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $thirdParty ('ImageMagick-'+$_.Name)) -Force}
Get-ChildItem -LiteralPath $qRoot -File -Recurse -ErrorAction SilentlyContinue |
    Where-Object {$_.Name -match '^(LICENSE|NOTICE|COPYING|README)(\.|$)'} |
    ForEach-Object {Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $thirdParty ('qpdf-'+$_.Name)) -Force}

$manifest=[ordered]@{
    Product='Image Wrangler'
    Version=$version
    Built=(Get-Date -Format o)
    Architecture='x64'
    ImageMagick=$imVersion
    OpenMpRuntime=$openMpRuntime.VersionInfo.FileVersion
    qpdf=$qVersion
    qpdfSha256=$actualQpdfHash
    ShellDll=[IO.Path]::GetFileName($shellDll)
}
$manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $payload 'BUILD-MANIFEST.json') -Encoding UTF8

Write-Host "Standalone payload ready: $payload" -ForegroundColor Green
Write-Output $payload
