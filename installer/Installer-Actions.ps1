[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('RegisterShell','UnregisterShell','SetClassicMenu','CleanupLegacyRegistration')]
    [string]$Action,
    [string]$AppRoot,
    [string]$ShellDll,
    [string]$Version='0.0.0'
)

$ErrorActionPreference='Stop'

if([string]::IsNullOrWhiteSpace($AppRoot)){
    $AppRoot=Join-Path $env:LOCALAPPDATA 'Wired West\Image Wrangler\App'
}

$marker='HKCU:\Software\Wired West\Image Wrangler\NativeShell'
$classes='HKCU:\Software\Classes'

function Invoke-RegSvr32([string]$Dll,[switch]$Unregister){
    if([string]::IsNullOrWhiteSpace($Dll) -or -not(Test-Path -LiteralPath $Dll)){return}
    $args=if($Unregister){@('/u','/s',$Dll)}else{@('/s',$Dll)}
    $p=Start-Process -FilePath "$env:WINDIR\System32\regsvr32.exe" -ArgumentList $args -Wait -PassThru -WindowStyle Hidden
    if($p.ExitCode -ne 0){throw "regsvr32 failed for '$Dll' with exit code $($p.ExitCode)."}
}

function Remove-StaticMenus {
    foreach($ext in @('.jpg','.jpeg','.png','.webp','.heic','.heif','.tif','.tiff','.bmp','.gif','.pdf')){
        Remove-Item -LiteralPath (Join-Path $classes ("SystemFileAssociations\$ext\shell\ImageWrangler")) -Recurse -Force -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath (Join-Path $classes 'Directory\shell\ImageWrangler') -Recurse -Force -ErrorAction SilentlyContinue
    Get-ChildItem -LiteralPath $classes -ErrorAction SilentlyContinue |
        Where-Object {$_.PSChildName -like 'ImageWrangler.*'} |
        ForEach-Object { Remove-Item -LiteralPath $_.PSPath -Recurse -Force -ErrorAction SilentlyContinue }
}

switch($Action){
    'CleanupLegacyRegistration' {
        # Remove the pre-Inno Installed Apps entry and shortcuts. Inno Setup
        # will create and own these from now on.
        Remove-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ImageWrangler' -Recurse -Force -ErrorAction SilentlyContinue
    }

    'RegisterShell' {
        # Unregister the previously installed version if Image Wrangler knows
        # where it is. Versioned DLL filenames let upgrades proceed without
        # overwriting a DLL that Explorer may still have loaded.
        try{
            $old=(Get-ItemProperty -LiteralPath $marker -Name DllPath -ErrorAction Stop).DllPath
            if($old -and -not([string]::Equals($old,$ShellDll,[StringComparison]::OrdinalIgnoreCase))){
                Invoke-RegSvr32 -Dll ([string]$old) -Unregister
            }
        }catch{}

        Remove-StaticMenus
        Invoke-RegSvr32 -Dll $ShellDll

        New-Item -Path $marker -Force|Out-Null
        New-ItemProperty $marker -Name Enabled -Value 1 -PropertyType DWord -Force|Out-Null
        New-ItemProperty $marker -Name DllPath -Value $ShellDll -PropertyType String -Force|Out-Null
        New-ItemProperty $marker -Name CLSID -Value '{D2E1A5CC-84C2-47C0-93D1-6E9C8A418F22}' -PropertyType String -Force|Out-Null
        New-ItemProperty $marker -Name Version -Value $Version -PropertyType String -Force|Out-Null

        $sync=Join-Path $AppRoot 'src\Sync-NativeShellPresets.ps1'
        if(Test-Path -LiteralPath $sync){& $sync | Out-Null}
    }

    'UnregisterShell' {
        $dll=$ShellDll
        try{
            $known=(Get-ItemProperty -LiteralPath $marker -Name DllPath -ErrorAction Stop).DllPath
            if($known){$dll=[string]$known}
        }catch{}

        try{Invoke-RegSvr32 -Dll $dll -Unregister}catch{}
        Remove-StaticMenus
        Remove-Item -LiteralPath $marker -Recurse -Force -ErrorAction SilentlyContinue
    }

    'SetClassicMenu' {
        $script=Join-Path $AppRoot 'src\ImageWrangler.ContextMenuStyle.ps1'
        if(Test-Path -LiteralPath $script){
            . $script
            Set-IWWindowsContextMenuStyle -Style Classic | Out-Null
        }
    }
}
