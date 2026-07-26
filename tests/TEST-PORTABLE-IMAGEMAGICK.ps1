$ErrorActionPreference='Stop'

$appRoot=Join-Path $env:LOCALAPPDATA 'Wired West\Image Wrangler\App'
$core=Join-Path $appRoot 'src\ImageWrangler.Core.psm1'
$testJpg=Join-Path $PSScriptRoot 'IMAGE-WRANGLER-TEST-IMAGE.jpg'

Import-Module $core -Force
$d=Get-IWDependencyStatus

Write-Host "Selected ImageMagick: $($d.ImageMagick)" -ForegroundColor Cyan

$layout=Get-IWMagickRuntimeLayout -Magick $d.ImageMagick
Write-Host "Runtime root:   $($layout.Root)"
Write-Host "Configure path: $($layout.ConfigurePath)"
Write-Host "Coder path:     $($layout.CoderPath)"
Write-Host ''

$formats=@('bmp','png','webp','tiff','gif','jpg')
foreach($ext in $formats){
    $temp=Join-Path $env:TEMP ('ImageWrangler-Runtime-'+[guid]::NewGuid().ToString('N')+'.'+$ext)
    try{
        $result=Invoke-IWMagickNative `
            -Magick $d.ImageMagick `
            -Arguments @($testJpg,'-auto-orient',$temp)

        if($result.ExitCode -ne 0 -or -not(Test-Path -LiteralPath $temp)){
            throw ("{0} failed:`r`n{1}" -f $ext.ToUpperInvariant(),$result.Output.Trim())
        }

        Write-Host ("PASS {0,-5} {1:N0} bytes" -f $ext.ToUpperInvariant(),(Get-Item -LiteralPath $temp).Length) -ForegroundColor Green
    }
    finally{
        Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
    }
}
