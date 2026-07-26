[CmdletBinding()]
param(
    [ValidateSet('Ask','Modern','Classic')]
    [string]$Style='Ask',
    [switch]$Quiet,
    [switch]$RestartExplorer
)

$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'ImageWrangler.ContextMenuStyle.ps1')

if(-not (Test-IWWindows11)){
    return
}

if($Quiet -and $Style -eq 'Ask'){
    $Style='Modern'
}

if($Style -eq 'Ask'){
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [Windows.Forms.Application]::EnableVisualStyles()

    $form=New-Object Windows.Forms.Form
    $form.Text='Image Wrangler Setup'
    $form.Size='610,330'
    $form.StartPosition='CenterScreen'
    $form.FormBorderStyle='FixedDialog'
    $form.MaximizeBox=$false
    $form.MinimizeBox=$false
    $form.BackColor=[Drawing.Color]::FromArgb(47,28,16)
    $form.ForeColor=[Drawing.Color]::FromArgb(246,235,205)
    $form.Font=New-Object Drawing.Font('Segoe UI',9.5)

    $title=New-Object Windows.Forms.Label
    $title.Text='Windows 11 Right-Click Menu Style'
    $title.Location='25,22';$title.Size='550,34'
    $title.Font=New-Object Drawing.Font('Segoe UI Semibold',16)
    $form.Controls.Add($title)

    $desc=New-Object Windows.Forms.Label
    $desc.Text='Choose how Windows Explorer should open right-click menus. You can change this later in Image Wrangler Settings.'
    $desc.Location='27,63';$desc.Size='545,48'
    $desc.ForeColor=[Drawing.Color]::FromArgb(208,190,158)
    $form.Controls.Add($desc)

    $rbModern=New-Object Windows.Forms.RadioButton
    $rbModern.Text='Windows 11 Modern — use the compact menu and Show more options'
    $rbModern.Location='35,122';$rbModern.Size='525,28'
    $rbModern.Checked=$true
    $form.Controls.Add($rbModern)

    $rbClassic=New-Object Windows.Forms.RadioButton
    $rbClassic.Text='Classic Windows Style — show the full context menu immediately'
    $rbClassic.Location='35,160';$rbClassic.Size='525,28'
    $form.Controls.Add($rbClassic)

    $note=New-Object Windows.Forms.Label
    $note.Text='The classic option is a reversible per-user Windows 11 compatibility setting. It does not require administrator rights.'
    $note.Location='35,199';$note.Size='525,42'
    $note.ForeColor=[Drawing.Color]::FromArgb(223,151,61)
    $form.Controls.Add($note)

    $cancel=New-Object Windows.Forms.Button
    $cancel.Text='Cancel';$cancel.Location='362,249';$cancel.Size='95,34'
    $cancel.DialogResult=[Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($cancel)

    $apply=New-Object Windows.Forms.Button
    $apply.Text='Continue Setup';$apply.Location='465,249';$apply.Size='112,34'
    $apply.BackColor=[Drawing.Color]::FromArgb(223,151,61)
    $apply.ForeColor=[Drawing.Color]::FromArgb(48,32,23)
    $apply.FlatStyle='Flat';$apply.FlatAppearance.BorderSize=0
    $form.Controls.Add($apply)

    $script:ChosenStyle='Modern'
    $apply.Add_Click({
        $script:ChosenStyle=if($rbClassic.Checked){'Classic'}else{'Modern'}
        $form.DialogResult=[Windows.Forms.DialogResult]::OK
        $form.Close()
    })

    $result=$form.ShowDialog()
    if($result -ne [Windows.Forms.DialogResult]::OK){
        return
    }
    $Style=$script:ChosenStyle
}

Set-IWWindowsContextMenuStyle -Style $Style -RestartExplorer:$RestartExplorer | Out-Null
