Set-StrictMode -Version 2.0

$script:IWClassicMenuClsid = '{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
$script:IWClassicMenuKey = "HKCU:\Software\Classes\CLSID\$script:IWClassicMenuClsid"
$script:IWClassicMenuInproc = Join-Path $script:IWClassicMenuKey 'InprocServer32'

function Test-IWWindows11 {
    try {
        return [Environment]::OSVersion.Version.Build -ge 22000
    } catch {
        return $false
    }
}

function Get-IWWindowsContextMenuStyle {
    if(-not (Test-IWWindows11)){
        return 'Classic'
    }

    if(Test-Path -LiteralPath $script:IWClassicMenuInproc){
        return 'Classic'
    }

    return 'Modern'
}

function Restart-IWExplorer {
    # Explorer will reopen automatically in most sessions, but explicitly starting
    # it avoids leaving the shell absent on unusual configurations.
    Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 700
    if(-not (Get-Process explorer -ErrorAction SilentlyContinue)){
        Start-Process explorer.exe
    }
}

function Set-IWWindowsContextMenuStyle {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Modern','Classic')]
        [string]$Style,

        [switch]$RestartExplorer
    )

    if(-not (Test-IWWindows11)){
        return [pscustomobject]@{
            Success=$true
            Style='Classic'
            Restarted=$false
            Message='This computer is not running Windows 11. The classic context menu is already the native behavior.'
        }
    }

    if($Style -eq 'Classic'){
        New-Item -Path $script:IWClassicMenuInproc -Force | Out-Null
        # Empty default value is intentional.
        Set-Item -Path $script:IWClassicMenuInproc -Value ''
    } else {
        Remove-Item -LiteralPath $script:IWClassicMenuKey -Recurse -Force -ErrorAction SilentlyContinue
    }

    if($RestartExplorer){
        Restart-IWExplorer
    }

    [pscustomobject]@{
        Success=$true
        Style=$Style
        Restarted=[bool]$RestartExplorer
        Message=if($Style -eq 'Classic'){
            'Classic Windows context menus are enabled.'
        } else {
            'Windows 11 modern context menus are enabled.'
        }
    }
}
