Set-StrictMode -Version 2.0

function Get-IWInstalledVersion {
    $versionPath=Join-Path (Get-IWAppRoot) 'VERSION.txt'
    if(Test-Path -LiteralPath $versionPath){
        return ((Get-Content -LiteralPath $versionPath -Raw -ErrorAction SilentlyContinue)|Out-String).Trim()
    }
    return '0.0.0'
}

function ConvertTo-IWVersion {
    param([string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){ return [version]'0.0.0' }
    $m=[regex]::Match($Text,'(?i)v?(\d+)\.(\d+)\.(\d+)')
    if($m.Success){
        return [version]("$($m.Groups[1].Value).$($m.Groups[2].Value).$($m.Groups[3].Value)")
    }
    return [version]'0.0.0'
}

function Get-IWGitHubRelease {
    param(
        [ValidateSet('Stable','Preview')][string]$Channel='Stable',
        [string]$Repository='WiredWest/Image-Wrangler'
    )

    $headers=@{
        'User-Agent'='Image-Wrangler-Updater'
        'Accept'='application/vnd.github+json'
    }

    try{
        if($Channel -eq 'Stable'){
            $release=Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$Repository/releases/latest" -TimeoutSec 8
        }else{
            # Windows PowerShell returns the release list as a single array object.
            $all=Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$Repository/releases?per_page=20" -TimeoutSec 8
            $release=$all | Where-Object {-not $_.draft} | Select-Object -First 1
        }

        if(-not $release){
            return [pscustomobject]@{
                Success=$false; Message='No published Image Wrangler releases were found yet.'
                Repository=$Repository
            }
        }

        $asset=$null
        foreach($a in @($release.assets)){
            if($a.name -match '(?i)^Image-Wrangler-(Update|Hotfix).+\.zip$'){
                $asset=$a
                break
            }
        }

        return [pscustomobject]@{
            Success=$true
            Repository=$Repository
            Tag=[string]$release.tag_name
            Version=(ConvertTo-IWVersion ([string]$release.tag_name))
            Name=[string]$release.name
            Notes=[string]$release.body
            PageUrl=[string]$release.html_url
            PublishedAt=[string]$release.published_at
            AssetName=if($asset){[string]$asset.name}else{''}
            AssetUrl=if($asset){[string]$asset.browser_download_url}else{''}
        }
    }
    catch{
        $msg=$_.Exception.Message
        if($msg -match '404|Not Found'){
            $msg='The public Image Wrangler GitHub repository/release is not published yet.'
        }
        return [pscustomobject]@{
            Success=$false; Message=$msg; Repository=$Repository
        }
    }
}

function Get-IWUpdateStatus {
    param(
        [ValidateSet('Stable','Preview')][string]$Channel='Stable',
        [string]$Repository='WiredWest/Image-Wrangler'
    )

    $installedText=Get-IWInstalledVersion
    $installed=ConvertTo-IWVersion $installedText
    $release=Get-IWGitHubRelease -Channel $Channel -Repository $Repository

    if(-not $release.Success){
        return [pscustomobject]@{
            Success=$false
            InstalledText=$installedText
            InstalledVersion=$installed
            UpdateAvailable=$false
            Message=$release.Message
            Release=$release
        }
    }

    [pscustomobject]@{
        Success=$true
        InstalledText=$installedText
        InstalledVersion=$installed
        UpdateAvailable=($release.Version -gt $installed)
        Message=if($release.Version -gt $installed){'An update is available.'}else{'Image Wrangler is up to date.'}
        Release=$release
    }
}

function Install-IWGitHubUpdate {
    param([Parameter(Mandatory)]$Release)

    if(-not $Release.AssetUrl){
        if($Release.PageUrl){Start-Process $Release.PageUrl}
        throw 'This release does not contain an automatic Image Wrangler update package. The release page was opened instead.'
    }

    $temp=Join-Path $env:TEMP ('ImageWranglerUpdate-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temp -Force|Out-Null
    $zip=Join-Path $temp $Release.AssetName
    $expanded=Join-Path $temp 'package'

    Invoke-WebRequest -UseBasicParsing -Uri $Release.AssetUrl -OutFile $zip
    Expand-Archive -LiteralPath $zip -DestinationPath $expanded -Force

    $apply=Get-ChildItem -LiteralPath $expanded -Filter 'Apply-Hotfix.ps1' -File -Recurse |
        Select-Object -First 1

    if(-not $apply){
        Start-Process $Release.PageUrl
        throw 'The release package did not contain Apply-Hotfix.ps1. The release page was opened.'
    }

    Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @(
        '-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+$apply.FullName+'"')
    )
}
