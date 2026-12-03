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
$clsid='{D2E1A5CC-84C2-47C0-93D1-6E9C8A418F22}'

function Invoke-RegSvr32([string]$Dll,[switch]$Unregister){
    if([string]::IsNullOrWhiteSpace($Dll) -or -not(Test-Path -LiteralPath $Dll)){return}
    # Start-Process joins ArgumentList values into a single command line.
    $arguments=if($Unregister){'/u /s "{0}"' -f $Dll}else{'/s "{0}"' -f $Dll}
    $p=Start-Process -FilePath "$env:WINDIR\System32\regsvr32.exe" -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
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
        if([string]::IsNullOrWhiteSpace($ShellDll) -or -not(Test-Path -LiteralPath $ShellDll -PathType Leaf)){
            throw 'Image Wrangler native Explorer shell extension is missing. Repair or reinstall Image Wrangler.'
        }
        # The DLL replaces the existing registration for the shared CLSID.
        Invoke-RegSvr32 -Dll $ShellDll
        Remove-StaticMenus

        New-Item -Path $marker -Force|Out-Null
        New-ItemProperty $marker -Name Enabled -Value 1 -PropertyType DWord -Force|Out-Null
        New-ItemProperty $marker -Name DllPath -Value $ShellDll -PropertyType String -Force|Out-Null
        New-ItemProperty $marker -Name CLSID -Value $clsid -PropertyType String -Force|Out-Null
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

        Invoke-RegSvr32 -Dll $dll -Unregister
        # Remove stale per-user entries even when the DLL is already missing.
        Remove-Item -LiteralPath (Join-Path $classes "CLSID\$clsid") -Recurse -Force -ErrorAction SilentlyContinue
        foreach($ext in @('.jpg','.jpeg','.png','.webp','.heic','.heif','.tif','.tiff','.bmp','.gif','.pdf')){
            Remove-Item -LiteralPath (Join-Path $classes "SystemFileAssociations\$ext\shellex\ContextMenuHandlers\ImageWrangler") -Recurse -Force -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath (Join-Path $classes 'Directory\shellex\ContextMenuHandlers\ImageWrangler') -Recurse -Force -ErrorAction SilentlyContinue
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
