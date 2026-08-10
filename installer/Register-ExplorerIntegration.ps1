[CmdletBinding()]
param([switch]$Refresh)

$ErrorActionPreference='Stop'
$appRoot=Split-Path -Parent $PSScriptRoot
$native=Join-Path $appRoot 'native'
$dll=Get-ChildItem -LiteralPath $native -Filter 'ImageWranglerShell-*.dll' -File -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

if(-not $dll){throw 'Image Wrangler native Explorer shell extension is missing. Repair or reinstall Image Wrangler.'}

$marker='HKCU:\Software\Wired West\Image Wrangler\NativeShell'
try{
    $old=(Get-ItemProperty -LiteralPath $marker -Name DllPath -ErrorAction Stop).DllPath
    if($old -and (Test-Path -LiteralPath $old) -and -not([string]::Equals($old,$dll.FullName,[StringComparison]::OrdinalIgnoreCase))){
        Start-Process "$env:WINDIR\System32\regsvr32.exe" -ArgumentList @('/u','/s',$old) -Wait -WindowStyle Hidden
    }
}catch{}

$p=Start-Process "$env:WINDIR\System32\regsvr32.exe" -ArgumentList @('/s',$dll.FullName) -Wait -PassThru -WindowStyle Hidden
if($p.ExitCode -ne 0){throw "Explorer shell-extension registration failed with exit code $($p.ExitCode)."}

New-Item -Path $marker -Force|Out-Null
New-ItemProperty $marker -Name Enabled -Value 1 -PropertyType DWord -Force|Out-Null
New-ItemProperty $marker -Name DllPath -Value $dll.FullName -PropertyType String -Force|Out-Null
New-ItemProperty $marker -Name CLSID -Value '{D2E1A5CC-84C2-47C0-93D1-6E9C8A418F22}' -PropertyType String -Force|Out-Null
$versionFile=Join-Path $appRoot 'VERSION.txt'
if(Test-Path -LiteralPath $versionFile){
    New-ItemProperty $marker -Name Version -Value ((Get-Content $versionFile -Raw).Trim()) -PropertyType String -Force|Out-Null
}

$sync=Join-Path $PSScriptRoot 'Sync-NativeShellPresets.ps1'
if(Test-Path -LiteralPath $sync){& $sync | Out-Null}
