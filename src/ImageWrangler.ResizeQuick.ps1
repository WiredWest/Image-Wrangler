[CmdletBinding()]
param(
    [ValidateSet('Width','Height','FileSize')][string]$Mode='Width',
    [Parameter(Mandatory)][string]$Path
)

$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot 'ImageWrangler.Core.psm1') -Force
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$s=Get-IWSettings

switch($Mode){
    'Width' {$values=@($s.Resize.WidthPresets);$title='Resize by Width';$unit='px'}
    'Height' {$values=@($s.Resize.HeightPresets);$title='Resize by Height';$unit='px'}
    'FileSize' {$values=@($s.Resize.FileSizePresetsKB);$title='Resize to File Size';$unit='KB'}
}

$form=New-Object Windows.Forms.Form
$form.Text="Image Wrangler - $title"
$form.Size='390,470'
$form.StartPosition='CenterScreen'
$form.FormBorderStyle='FixedDialog'
$form.MaximizeBox=$false
$form.MinimizeBox=$false
$form.BackColor=[Drawing.Color]::FromArgb(53,31,18)
$form.ForeColor=[Drawing.Color]::FromArgb(246,235,205)

$heading=New-Object Windows.Forms.Label
$heading.Text=$title
$heading.Location='20,18'
$heading.Size='340,34'
$heading.Font=New-Object Drawing.Font('Segoe UI Semibold',15)
[void]$form.Controls.Add($heading)

$list=New-Object Windows.Forms.ListBox
$list.Location='20,65'
$list.Size='340,270'
$list.Font=New-Object Drawing.Font('Segoe UI',11)
foreach($v in @($values)){
    $label=if($Mode -eq 'FileSize'){
        $n=[int]$v
        if($n -ge 1024 -and ($n % 1024) -eq 0){"$($n/1024) MB"}elseif($n -ge 1024){'{0:0.##} MB' -f ($n/1024.0)}else{"$n KB"}
    }else{"$v px"}
    [void]$list.Items.Add([pscustomobject]@{Value=[int]$v;Label=$label})
}
$list.DisplayMember='Label'
[void]$form.Controls.Add($list)

$run=New-Object Windows.Forms.Button
$run.Text='Apply'
$run.Location='235,360'
$run.Size='125,38'
[void]$form.Controls.Add($run)

$cancel=New-Object Windows.Forms.Button
$cancel.Text='Cancel'
$cancel.Location='100,360'
$cancel.Size='125,38'
[void]$form.Controls.Add($cancel)

$cancel.Add_Click({$form.Close()})
$run.Add_Click({
    if($null -eq $list.SelectedItem){return}
    $v=[int]$list.SelectedItem.Value
    $verb=switch($Mode){
        'Width' {"resize-width:$v"}
        'Height' {"resize-height:$v"}
        'FileSize' {"maxbytes:"+([long]$v*1024)}
    }
    $engine=Join-Path $PSScriptRoot 'ImageWrangler.ps1'
    Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @(
        '-NoLogo','-NoProfile','-ExecutionPolicy','Bypass',
        '-File',('"'+$engine+'"'),
        '-Action','ShellVerb',
        '-Verb',('"'+$verb+'"'),
        '-InputPaths',('"'+$Path+'"')
    )
    $form.Close()
})

[void]$form.ShowDialog()
