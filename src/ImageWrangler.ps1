[CmdletBinding()]
param(
    [ValidateSet('ShellVerb','Settings','DrainQueue','Test')][string]$Action='Settings',
    [string]$Verb='',
    [string[]]$InputPaths=@(),
    [string]$SelectionFile='',
    [string]$QueueFile=''
)

$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot 'ImageWrangler.Core.psm1') -Force

function Show-IWError([string]$Message){
    Write-IWLog $Message 'ERROR'
    try{Add-Type -AssemblyName System.Windows.Forms;[Windows.Forms.MessageBox]::Show($Message,'Image Wrangler',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Error)|Out-Null}catch{}
}

function Invoke-IWVerb([string]$Verb,[string[]]$Paths){
    $settings=Get-IWSettings
    if($Verb -eq 'settings'){& (Join-Path $PSScriptRoot 'ImageWrangler.Settings.ps1');return}
    if(-not $Paths -or $Paths.Count -eq 0){return}

    $overwrite=($settings.Output.Mode -eq 'Overwrite')
    if($overwrite -and -not $settings.DangerZone.AllowOverwriteOriginals){
        throw 'Overwrite output mode is selected, but DANGER ZONE permission is disabled in Settings.'
    }

    $kind=if($Verb -like 'pdf:*'){'PDF'}else{'Image'}
    $records=@(Expand-IWInputPaths -InputPaths $Paths -Kind $kind)
    if($records.Count -eq 0){return}

    if($overwrite -and $settings.DangerZone.ConfirmationMode -eq 'Batch'){
        if(-not(Confirm-IWOverwrite -Count $records.Count -Mode 'Batch')){Write-IWLog 'Overwrite batch cancelled by user.';return}
    }

    $success=0;$fail=0;$errors=New-Object System.Collections.Generic.List[string]
    foreach($r in $records){
        try{
            if($overwrite -and $settings.DangerZone.ConfirmationMode -eq 'EveryFile'){
                if(-not(Confirm-IWOverwrite -Count 1 -Mode 'EveryFile' -CurrentFile $r.Path)){continue}
            }
            if($overwrite){Backup-IWOriginal $r.Path}

            if($Verb -like 'format:*'){
                $fmt=$Verb.Substring(7)
                if($fmt -eq 'pdf'){
                    Convert-IWImageToPdf $r -OverwriteMode:$overwrite | Out-Null
                } else {
                    Convert-IWImage $r -Format $fmt -Suffix '' -OverwriteMode:$overwrite | Out-Null
                }
            } elseif($Verb -like 'preset:*'){
                $name=$Verb.Substring(7);$p=Get-IWPreset $name
                if(-not $p){throw "Preset not found: $name"}
                Convert-IWImage $r -Format $p.Format -Width $p.MaxWidth -Height $p.MaxHeight -MaxBytes $p.MaxBytes -Quality $p.Quality -StripMetadata $p.StripMetadata -Suffix $p.Suffix -OverwriteMode:$overwrite | Out-Null
            } elseif($Verb -like 'resize-width:*'){
                $w=[int]$Verb.Substring(13)
                Convert-IWImage $r -Width $w -Suffix '@dimensions' -OverwriteMode:$overwrite | Out-Null
            } elseif($Verb -like 'resize-height:*'){
                $h=[int]$Verb.Substring(14)
                Convert-IWImage $r -Height $h -Suffix '@dimensions' -OverwriteMode:$overwrite | Out-Null
            } elseif($Verb -like 'maxbytes:*'){
                $b=[long]$Verb.Substring(9)
                Convert-IWImage $r -MaxBytes $b -Suffix '@maxbytes' -OverwriteMode:$overwrite | Out-Null
            } elseif($Verb -like 'imagepdf:*'){
                $requested=$Verb.Substring(9)
                $profile=if($requested -eq 'Default' -or $requested -eq 'Optimized'){[string]$settings.PDF.DefaultProfile}else{$requested}
                Convert-IWImageToOptimizedPdf $r -Profile $profile -OverwriteMode:$overwrite | Out-Null
            } elseif($Verb -like 'pdf:*'){
                $profile=$Verb.Substring(4)
                Optimize-IWPdf $r -Profile $profile -OverwriteMode:$overwrite | Out-Null
            } else { throw "Unknown Image Wrangler command: $Verb" }
            $success++
        } catch {
            $fail++
            $detail=("Failed '{0}': {1}" -f $r.Path,$_.Exception.Message)
            $errors.Add($detail)
            Write-IWLog $detail 'ERROR'
        }
    }
    Write-IWLog "Command '$Verb' finished: $success succeeded, $fail failed."
    if($fail -gt 0 -and $settings.General.ShowErrorNotification){
        $first=if($errors.Count -gt 0){[string]$errors[0]}else{'See the Image Wrangler log for details.'}
        Show-IWError "$fail item(s) could not be processed.`r`n`r`n$first"
    }
}

try{
    switch($Action){
        'Settings' { & (Join-Path $PSScriptRoot 'ImageWrangler.Settings.ps1') }
        'Test' {
            $d=Get-IWDependencyStatus
            Write-Host "ImageMagick: $($d.ImageMagick)"
            if($d.ImageMagickVersion){Write-Host "  $($d.ImageMagickVersion)"}
            Write-Host "  Bundled private copy: $($d.ImageMagickBundled)"
            Write-Host "HEIC write support: $($d.HeicSupported) ($($d.HeicMode))"
            Write-Host "  Windows HEIC helper: $($d.HeicHelper)"
            if($d.HeicHelperMessage){Write-Host "  Probe: $($d.HeicHelperMessage)" }
            Write-Host "qpdf: $($d.Qpdf)"
            if($d.QpdfVersion){Write-Host "  $($d.QpdfVersion)"}
            Write-Host "  Bundled private copy: $($d.QpdfBundled)"
            Write-Host "Settings: $(Get-IWSettingsPath)"
        }
        'ShellVerb' {
            $paths=@($InputPaths)
            if($SelectionFile -and (Test-Path -LiteralPath $SelectionFile)){
                $paths += @(Get-Content -LiteralPath $SelectionFile -Encoding UTF8 | Where-Object {$_})
                Remove-Item -LiteralPath $SelectionFile -Force -ErrorAction SilentlyContinue
            }
            Invoke-IWVerb $Verb $paths
        }
        'DrainQueue' {
            Start-Sleep -Milliseconds 550
            if(-not $QueueFile -or -not(Test-Path -LiteralPath $QueueFile)){return}
            $mutexName='Local\WiredWest_ImageWrangler_Queue_'+([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Verb)) -replace '[^A-Za-z0-9]','_')
            $m=New-Object Threading.Mutex($false,$mutexName);$locked=$false
            try{
                $locked=$m.WaitOne(5000)
                if(-not $locked){return}
                if(-not(Test-Path -LiteralPath $QueueFile)){return}
                $work=$QueueFile+'.'+[guid]::NewGuid().ToString('N')+'.work'
                Move-Item -LiteralPath $QueueFile -Destination $work -Force
            } finally {if($locked){$m.ReleaseMutex()};$m.Dispose()}
            $paths=@(Get-Content -LiteralPath $work -Encoding UTF8 | Where-Object {$_}|Select-Object -Unique)
            Remove-Item $work -Force -ErrorAction SilentlyContinue
            Invoke-IWVerb $Verb $paths
        }
    }
}catch{Show-IWError $_.Exception.Message;exit 1}
