$ErrorActionPreference = 'Stop'

try {
    $installers = @(Get-ChildItem -LiteralPath $PSScriptRoot -File -Filter 'Image-Wrangler-Setup-v*-x64.exe')
    if ($installers.Count -ne 1) {
        throw 'The update package must contain exactly one Image Wrangler installer.'
    }

    $installer = $installers[0]
    $expectedHash = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'SHA256.txt') -Raw).Trim()
    if ($expectedHash -notmatch '^[0-9a-fA-F]{64}$' -or
        (Get-FileHash -LiteralPath $installer.FullName -Algorithm SHA256).Hash -ne $expectedHash) {
        throw 'The installer does not match the update package checksum.'
    }

    $signature = Get-AuthenticodeSignature -LiteralPath $installer.FullName
    if ($signature.Status -ne 'Valid' -or
        $signature.SignerCertificate.Subject -notmatch '^CN=Wired West Computing LLC(,|$)' -or
        -not $signature.TimeStamperCertificate) {
        throw 'Windows could not verify the Wired West signature on this update.'
    }

    $associations = 'HKCU:\Software\Classes\SystemFileAssociations\.jpg'
    $shellEnabled = (Test-Path -LiteralPath "$associations\shellex\ContextMenuHandlers\ImageWrangler") -or
        (Test-Path -LiteralPath "$associations\shell\ImageWrangler")
    $shellTask = if ($shellEnabled) { 'shellintegration' } else { '!shellintegration' }
    # Skip the installer action that forces Classic mode. Windows keeps the current menu style.
    $arguments = "/SILENT /NORESTART /MERGETASKS=!classicmenu,$shellTask"
    $setup = Start-Process -FilePath $installer.FullName -ArgumentList $arguments -Wait -PassThru
    if ($setup.ExitCode -ne 0) {
        throw "Image Wrangler Setup stopped with exit code $($setup.ExitCode)."
    }
} catch {
    Add-Type -AssemblyName System.Windows.Forms
    [void][Windows.Forms.MessageBox]::Show(
        $_.Exception.Message, 'Image Wrangler Update',
        [Windows.Forms.MessageBoxButtons]::OK, [Windows.Forms.MessageBoxIcon]::Error
    )
    exit 1
}
