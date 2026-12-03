$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\src\ImageWrangler.Updater.ps1')

function New-TestRelease {
    param([string]$Tag, [bool]$Draft)

    [pscustomobject]@{
        draft = $Draft
        tag_name = $Tag
        name = "Image Wrangler $Tag"
        body = ''
        html_url = "https://github.com/WiredWest/Image-Wrangler/releases/tag/$Tag"
        published_at = '2026-01-01T00:00:00Z'
        assets = @([pscustomobject]@{
            name = "Image-Wrangler-Update-$Tag-x64.zip"
            browser_download_url = "https://github.com/WiredWest/Image-Wrangler/releases/download/$Tag/Image-Wrangler-Update-$Tag-x64.zip"
        })
    }
}

function Invoke-RestMethod {
    param($Headers, $Uri, $TimeoutSec)

    if ($Uri -like '*/releases/latest') {
        return (New-TestRelease 'v0.1.37-preview' $false)
    }
    if ($Uri -notlike '*/releases?per_page=20') {
        throw "Unexpected API request: $Uri"
    }

    # Match Windows PowerShell's single-object return for the JSON array.
    return ,@(
        (New-TestRelease 'v0.1.39-preview' $true)
        (New-TestRelease 'v0.1.38-preview' $false)
        (New-TestRelease 'v0.1.37-preview' $false)
    )
}

$stable = Get-IWGitHubRelease -Channel Stable
$preview = Get-IWGitHubRelease -Channel Preview
if (-not $stable.Success -or $stable.Tag -ne 'v0.1.37-preview' -or
    $stable.AssetName -ne 'Image-Wrangler-Update-v0.1.37-preview-x64.zip') {
    throw 'Stable did not select the latest full release and its update package.'
}
if (-not $preview.Success -or $preview.Tag -ne 'v0.1.38-preview' -or
    $preview.AssetName -ne 'Image-Wrangler-Update-v0.1.38-preview-x64.zip') {
    throw 'Preview did not select the first published release and its update package.'
}
'Stable and Preview update-feed tests passed.'
