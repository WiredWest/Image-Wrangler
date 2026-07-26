$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot 'ImageWrangler.Core.psm1') -Force
$s=Get-IWSettings

$key='HKCU:\Software\Wired West\Image Wrangler\ShellPresets'
New-Item -Path $key -Force | Out-Null

function Join-Ints($Values,[int[]]$Fallback,[int]$Min,[int]$Max){
    $r=@()
    foreach($v in @($Values)){
        try{
            $n=[int]$v
            if($n -ge $Min -and $n -le $Max){$r += $n}
        }catch{}
    }
    $r=@($r | Sort-Object -Unique)
    if($r.Count -eq 0){$r=$Fallback}
    return ($r -join ';')
}

$widths=Join-Ints $s.Resize.WidthPresets @(320,640,800,1024,1200,1600,1920,2560) 1 50000
$heights=Join-Ints $s.Resize.HeightPresets @(320,480,600,720,1080,1440,2160) 1 50000
$sizes=Join-Ints $s.Resize.FileSizePresetsKB @(100,250,500,1024,2048,5120,10240,25600) 1 102400

New-ItemProperty $key -Name Widths -Value $widths -PropertyType String -Force | Out-Null
New-ItemProperty $key -Name Heights -Value $heights -PropertyType String -Force | Out-Null
New-ItemProperty $key -Name SizesKB -Value $sizes -PropertyType String -Force | Out-Null
