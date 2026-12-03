$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot 'ImageWrangler.Core.psm1') -Force
. (Join-Path $PSScriptRoot 'ImageWrangler.Updater.ps1')
. (Join-Path $PSScriptRoot 'ImageWrangler.ContextMenuStyle.ps1')

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$s=Get-IWSettings

function Ensure-Property($Object,[string]$Name,$Value){
    if(-not $Object.PSObject.Properties[$Name]){
        $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value
    }
}

# Migrate older settings files without discarding user choices.
Ensure-Property $s 'Updates' ([pscustomobject]@{})
Ensure-Property $s.Updates 'AutomaticCheck' $true
Ensure-Property $s.Updates 'Channel' 'Stable'
Ensure-Property $s.Updates 'Repository' 'WiredWest/Image-Wrangler'
Ensure-Property $s.Updates 'LastCheckUtc' ''
Ensure-Property $s.Resize 'SizePriority' 'Balanced'

# Palette
$Bg=[Drawing.Color]::FromArgb(37,22,14)
$Panel=[Drawing.Color]::FromArgb(53,31,18)
$Panel2=[Drawing.Color]::FromArgb(69,40,21)
$Brown=[Drawing.Color]::FromArgb(92,50,25)
$BrownHover=[Drawing.Color]::FromArgb(117,66,31)
$Gold=[Drawing.Color]::FromArgb(223,151,61)
$Cream=[Drawing.Color]::FromArgb(246,235,205)
$Muted=[Drawing.Color]::FromArgb(202,184,151)
# Important: avoid PowerShell automatic-variable names for palette values.
$InputColor=[Drawing.Color]::FromArgb(245,240,226)
$Ink=[Drawing.Color]::FromArgb(48,32,23)
$Red=[Drawing.Color]::FromArgb(118,18,18)
$Red2=[Drawing.Color]::FromArgb(154,28,28)

function Set-RoundedRegion($Control,[int]$Radius=10){
    if($Control.Width -lt 2 -or $Control.Height -lt 2){return}
    $r=[Math]::Min($Radius,[Math]::Min([int]($Control.Width/2),[int]($Control.Height/2)))
    $path=New-Object Drawing.Drawing2D.GraphicsPath
    $d=$r*2
    $path.AddArc(0,0,$d,$d,180,90)
    $path.AddArc($Control.Width-$d-1,0,$d,$d,270,90)
    $path.AddArc($Control.Width-$d-1,$Control.Height-$d-1,$d,$d,0,90)
    $path.AddArc(0,$Control.Height-$d-1,$d,$d,90,90)
    $path.CloseFigure()
    $old=$Control.Region
    $Control.Region=New-Object Drawing.Region($path)
    if($old){$old.Dispose()}
    $path.Dispose()
}

function New-RoundButton($Parent,[string]$Text,[int]$X,[int]$Y,[int]$W,[int]$H=36,[switch]$GoldButton,[switch]$Danger){
    $b=New-Object Windows.Forms.Button
    $b.Text=$Text
    $b.UseMnemonic=$false
    $b.Location=New-Object Drawing.Point($X,$Y)
    $b.Size=New-Object Drawing.Size($W,$H)
    $b.FlatStyle='Flat'
    $b.UseVisualStyleBackColor=$false
    $b.FlatAppearance.BorderSize=0
    $b.Cursor='Hand'
    $b.Font=New-Object Drawing.Font('Segoe UI Semibold',9.5)

    # Use WinForms' own hover/down color properties. Do not use PowerShell
    # event handlers that depend on function-local color variables.
    if($Danger){
        $normalColor=[Drawing.Color]::FromArgb(118,18,18)
        $hoverColor=[Drawing.Color]::FromArgb(154,28,28)
        $downColor=[Drawing.Color]::FromArgb(92,12,12)
        $textColor=[Drawing.Color]::White
    }elseif($GoldButton){
        $normalColor=[Drawing.Color]::FromArgb(223,151,61)
        $hoverColor=[Drawing.Color]::FromArgb(238,173,79)
        $downColor=[Drawing.Color]::FromArgb(196,126,45)
        $textColor=[Drawing.Color]::FromArgb(48,32,23)
    }else{
        $normalColor=[Drawing.Color]::FromArgb(92,50,25)
        $hoverColor=[Drawing.Color]::FromArgb(117,66,31)
        $downColor=[Drawing.Color]::FromArgb(72,39,20)
        $textColor=[Drawing.Color]::FromArgb(246,235,205)
    }

    $b.BackColor=$normalColor
    $b.ForeColor=$textColor
    $b.FlatAppearance.MouseOverBackColor=$hoverColor
    $b.FlatAppearance.MouseDownBackColor=$downColor

    [void]$Parent.Controls.Add($b)
    Set-RoundedRegion $b 9
    return $b
}

function New-Label($Parent,[string]$Text,[int]$X,[int]$Y,[int]$W=650,[int]$H=24,[int]$Size=9,[switch]$Bold,[Drawing.Color]$Color=$Cream){
    $l=New-Object Windows.Forms.Label
    $l.Text=$Text
    $l.UseMnemonic=$false
    $l.Location=New-Object Drawing.Point($X,$Y)
    $l.Size=New-Object Drawing.Size($W,$H)
    $style=if($Bold){[Drawing.FontStyle]::Bold}else{[Drawing.FontStyle]::Regular}
    $l.Font=New-Object Drawing.Font('Segoe UI',$Size,$style)
    $l.ForeColor=$Color
    $l.BackColor=[Drawing.Color]::Transparent
    [void]$Parent.Controls.Add($l)
    return $l
}

function New-TextBox($Parent,[string]$Text,[int]$X,[int]$Y,[int]$W,[int]$H=30){
    $t=New-Object Windows.Forms.TextBox
    $t.Text=$Text
    $t.Location=New-Object Drawing.Point($X,$Y)
    $t.Size=New-Object Drawing.Size($W,$H)
    $t.BackColor=$InputColor
    $t.ForeColor=$Ink
    $t.BorderStyle='FixedSingle'
    $t.Font=New-Object Drawing.Font('Segoe UI',9.5)
    [void]$Parent.Controls.Add($t)
    return $t
}

function New-CheckBox($Parent,[string]$Text,[int]$X,[int]$Y,[bool]$Checked,[int]$W=650){
    $c=New-Object Windows.Forms.CheckBox
    $c.Text=$Text
    $c.Location=New-Object Drawing.Point($X,$Y)
    $c.Size=New-Object Drawing.Size($W,26)
    $c.Checked=$Checked
    $c.ForeColor=$Cream
    $c.BackColor=[Drawing.Color]::Transparent
    $c.Font=New-Object Drawing.Font('Segoe UI',9.5)
    [void]$Parent.Controls.Add($c)
    return $c
}

function New-Card($Parent,[int]$X,[int]$Y,[int]$W,[int]$H){
    $p=New-Object Windows.Forms.Panel
    $p.Location=New-Object Drawing.Point($X,$Y)
    $p.Size=New-Object Drawing.Size($W,$H)
    $p.BackColor=$Panel2
    $p.Add_Resize({Set-RoundedRegion $this 12})
    [void]$Parent.Controls.Add($p)
    Set-RoundedRegion $p 12
    return $p
}


function Assert-IWSingleControl($Value,[string]$Name){
    if($null -eq $Value){
        throw "$Name returned no control."
    }
    if($Value -is [System.Array] -or $Value -is [System.Collections.IList]){
        throw "$Name returned multiple values. A UI helper is leaking output into the PowerShell pipeline."
    }
    return $Value
}

function New-Page([string]$Name){
    $p=New-Object Windows.Forms.Panel
    $p.Name=$Name
    $p.Dock='Fill'
    $p.BackColor=$Bg
    $p.Visible=$false
    $p.AutoScroll=$true
    $p.AutoScrollMinSize=New-Object Drawing.Size(820,590)
    return $p
}

function New-ListEditor($Parent,[string]$Title,[int]$X,[int]$Y,[int]$W,[int]$H,[object[]]$Values,[int]$Minimum,[int]$Maximum,[string]$Unit){
    $card=New-Card $Parent $X $Y $W $H
    New-Label $card $Title 18 14 ($W-36) 28 11 -Bold | Out-Null

    # Reserve a fixed footer area so the value field and action buttons can
    # never overlap the list, each other, or the card edge.
    $footerHeight=102
    $listHeight=$H-50-$footerHeight
    if($listHeight -lt 100){$listHeight=100}

    $list=New-Object Windows.Forms.ListBox
    $list.Location=New-Object Drawing.Point(18,50)
    $list.Size=New-Object Drawing.Size(($W-36),$listHeight)
    $list.BackColor=$InputColor
    $list.ForeColor=$Ink
    $list.BorderStyle='None'
    $list.Font=New-Object Drawing.Font('Segoe UI',10)
    foreach($v in $Values){[void]$list.Items.Add([int]$v)}
    [void]$card.Controls.Add($list)

    $valueY=50+$listHeight+10
    New-Label $card 'Value:' 18 ($valueY+2) 45 24 8 -Color $Muted | Out-Null

    $unitWidth=if($Unit -eq 'KB'){34}else{28}
    $numX=64
    $numWidth=$W-$numX-$unitWidth-28
    if($numWidth -lt 82){$numWidth=82}

    $num=New-Object Windows.Forms.NumericUpDown
    $num.Location=New-Object Drawing.Point($numX,$valueY)
    $num.Size=New-Object Drawing.Size($numWidth,28)
    $num.Minimum=$Minimum
    $num.Maximum=$Maximum
    $num.Increment=if($Unit -eq 'KB'){50}else{10}
    $num.BackColor=$InputColor
    $num.ForeColor=$Ink
    [void]$card.Controls.Add($num)

    New-Label $card $Unit ($numX+$numWidth+6) ($valueY+2) $unitWidth 22 8 -Color $Muted | Out-Null

    $buttonY=$valueY+36
    $gap=8
    $removeWidth=82
    $addX=18
    $removeX=$W-18-$removeWidth
    $addWidth=$removeX-$gap-$addX
    if($addWidth -lt 92){$addWidth=92}

    $add=New-RoundButton $card 'Add / Replace' $addX $buttonY $addWidth 30
    $remove=New-RoundButton $card 'Remove' $removeX $buttonY $removeWidth 30

    $list.Add_SelectedIndexChanged({
        if($list.SelectedItem -ne $null){
            $value=[decimal][int]$list.SelectedItem
            if($value -ge $num.Minimum -and $value -le $num.Maximum){
                $num.Value=$value
            }
        }
    }.GetNewClosure())

    $add.Add_Click({
        $value=[int]$num.Value
        if($list.SelectedIndex -ge 0){
            $list.Items[$list.SelectedIndex]=$value
        }elseif(-not $list.Items.Contains($value)){
            [void]$list.Items.Add($value)
        }

        $vals=@($list.Items | ForEach-Object {[int]$_} | Sort-Object -Unique)
        $list.Items.Clear()
        foreach($v in $vals){[void]$list.Items.Add($v)}
    }.GetNewClosure())

    $remove.Add_Click({
        if($list.SelectedIndex -ge 0){
            $list.Items.RemoveAt($list.SelectedIndex)
        }
    }.GetNewClosure())

    return [pscustomobject]@{
        Card=$card
        List=$list
        Number=$num
        AddButton=$add
        RemoveButton=$remove
    }
}

# Form
$form=New-Object Windows.Forms.Form
$form.Text='Image Wrangler'
$form.Size=New-Object Drawing.Size(1060,760)
$form.MinimumSize=New-Object Drawing.Size(1060,760)
$form.AutoScaleMode=[Windows.Forms.AutoScaleMode]::Dpi
$form.StartPosition='CenterScreen'
$form.BackColor=$Bg
$form.ForeColor=$Cream
$form.Font=New-Object Drawing.Font('Segoe UI',9.5)
try{$form.Icon=New-Object Drawing.Icon((Join-Path (Get-IWAppRoot) 'assets\ImageWrangler-App.ico'))}catch{}

# Header
$header=New-Object Windows.Forms.Panel
$header.Dock='Top'
$header.Height=105
$header.BackColor=$Panel
[void]$form.Controls.Add($header)

$logoPath=Join-Path (Get-IWAppRoot) 'assets\ImageWrangler-Logo.png'
if(Test-Path $logoPath){
    try{
        $pic=New-Object Windows.Forms.PictureBox
        $pic.Location=New-Object Drawing.Point(22,12)
        $pic.Size=New-Object Drawing.Size(175,80)
        $pic.SizeMode='Zoom'
        $pic.Image=New-Object Drawing.Bitmap($logoPath)
        [void]$header.Controls.Add($pic)
    }catch{}
}
$headerTitle=New-Label $header 'IMAGE WRANGLER' 205 18 650 40 21 -Bold
$headerTitle.TextAlign=[Drawing.ContentAlignment]::MiddleCenter
$headerTitle.Anchor='Top,Left,Right'

$headerSubtitle=New-Label $header 'Right-click image conversion, resizing and PDF tools by Wired West' 205 57 650 26 9 -Color $Muted
$headerSubtitle.TextAlign=[Drawing.ContentAlignment]::MiddleCenter
$headerSubtitle.Anchor='Top,Left,Right'

$version=Get-IWInstalledVersion
$versionLabel=New-Label $header ("v "+$version) 900 38 120 24 9 -Color $Gold
$versionLabel.TextAlign=[Drawing.ContentAlignment]::MiddleRight
$versionLabel.Anchor='Top,Right'

# Main layout
$nav=New-Object Windows.Forms.Panel
$nav.Dock='Left'
$nav.Width=205
$nav.BackColor=$Panel
[void]$form.Controls.Add($nav)

$content=New-Object Windows.Forms.Panel
$content.Dock='Fill'
$content.BackColor=$Bg
$content.AutoScroll=$true
[void]$form.Controls.Add($content)
$content.BringToFront()

$footer=New-Object Windows.Forms.Panel
$footer.Dock='Bottom'
$footer.Height=64
$footer.BackColor=$Panel
[void]$form.Controls.Add($footer)
$footer.BringToFront()

$pages=@{}
foreach($name in @('General','Quick Actions','Resize & Limits','PDF','System','Updates','DANGER ZONE')){
    $pages[$name]=New-Page ($name -replace ' ','')
    [void]$content.Controls.Add($pages[$name])
}

function Show-Page([string]$Name){
    foreach($k in $pages.Keys){$pages[$k].Visible=($k -eq $Name)}
    foreach($b in $script:NavButtons){
        if($b.Tag -eq $Name){
            $b.BackColor=[Drawing.Color]::FromArgb(117,66,31)
        }else{
            $b.BackColor=[Drawing.Color]::FromArgb(53,31,18)
        }
    }
}

$script:NavButtons=@()
$navY=22
foreach($name in @('General','Quick Actions','Resize & Limits','PDF','System','Updates')){
    $b=New-RoundButton $nav $name 14 $navY 176 38
    $b.Tag=$name
    $b.BackColor=[Drawing.Color]::FromArgb(53,31,18)
    $script:NavButtons+=$b
    $b.Add_Click({Show-Page ([string]$this.Tag)})
    $navY+=48
}
$dangerNav=New-RoundButton $nav 'DANGER ZONE' 14 ($navY+14) 176 40 -Danger
$dangerNav.Tag='DANGER ZONE'
$script:NavButtons+=$dangerNav
$dangerNav.Add_Click({Show-Page 'DANGER ZONE'})

# GENERAL
$p=$pages['General']
New-Label $p 'General' 30 24 700 36 18 -Bold|Out-Null
New-Label $p 'Choose where converted files go and how folders are handled.' 31 61 720 24 9 -Color $Muted|Out-Null
$card=Assert-IWSingleControl (New-Card $p 28 98 760 195) 'New-Card'
New-Label $card 'Output location' 20 16 680 28 11 -Bold|Out-Null

$rbSame=New-Object Windows.Forms.RadioButton;$rbSame.Text='Save beside original (renamed)';$rbSame.Location='25,52';$rbSame.Size='400,26';$rbSame.ForeColor=$Cream;[void]$card.Controls.Add($rbSame)
$rbDedicated=New-Object Windows.Forms.RadioButton;$rbDedicated.Text='Save to dedicated local/network folder';$rbDedicated.Location='25,82';$rbDedicated.Size='420,26';$rbDedicated.ForeColor=$Cream;[void]$card.Controls.Add($rbDedicated)
$rbOverwrite=New-Object Windows.Forms.RadioButton;$rbOverwrite.Text='Overwrite originals (DANGER ZONE permission required)';$rbOverwrite.Location='25,112';$rbOverwrite.Size='470,26';$rbOverwrite.ForeColor=[Drawing.Color]::FromArgb(255,160,160);[void]$card.Controls.Add($rbOverwrite)
$txtFolder=New-TextBox $card ([string]$s.Output.DedicatedFolder) 45 146 565
$btnBrowse=Assert-IWSingleControl (New-RoundButton $card 'Browse' 622 144 105 32) 'New-RoundButton'
$browse=New-Object Windows.Forms.FolderBrowserDialog
$btnBrowse.Add_Click({if($browse.ShowDialog() -eq 'OK'){$txtFolder.Text=$browse.SelectedPath}})

switch([string]$s.Output.Mode){'DedicatedFolder'{$rbDedicated.Checked=$true};'Overwrite'{$rbOverwrite.Checked=$true};default{$rbSame.Checked=$true}}

$card2=New-Card $p 28 310 760 190
New-Label $card2 'Folder behavior' 20 16 680 28 11 -Bold|Out-Null
$chkSub=New-CheckBox $card2 'Include subfolders when a folder is selected' 25 55 ([bool]$s.General.IncludeSubfolders)
$chkStruct=New-CheckBox $card2 'Preserve source folder structure in dedicated output folder' 25 88 ([bool]$s.General.PreserveFolderStructure)
$chkUpscale=New-CheckBox $card2 'Never enlarge smaller images' 25 121 ([bool]$s.General.NeverUpscale)
$chkError=New-CheckBox $card2 'Show an error notification if one or more items fail' 25 154 ([bool]$s.General.ShowErrorNotification)

# QUICK ACTIONS
$p=$pages['Quick Actions']
New-Label $p 'Quick Actions' 30 24 700 36 18 -Bold|Out-Null
New-Label $p 'Choose common commands that appear near the top of the Explorer menu.' 31 61 720 24 9 -Color $Muted|Out-Null
$card=New-Card $p 28 98 610 380
$listQuick=New-Object Windows.Forms.CheckedListBox
$listQuick.Location='22,24';$listQuick.Size='565,330'
$listQuick.BackColor=$InputColor;$listQuick.ForeColor=$Ink;$listQuick.CheckOnClick=$true;$listQuick.BorderStyle='None'
$listQuick.Font=New-Object Drawing.Font('Segoe UI',10)
$choices=@('JPEG','PNG','HEIC','WEBP','PDF','Optimized PDF')
foreach($c in $choices){
    $idx=$listQuick.Items.Add($c)
    $checked=($s.QuickActions -contains $c)

    if($c -eq 'WEBP' -and (
        ($s.QuickActions -contains 'Website Image') -or
        ($s.QuickActions -contains 'WebP') -or
        ($s.QuickActions -contains 'WEBP')
    )){
        $checked=$true
    }

    if($c -eq 'Optimized PDF' -and ($s.QuickActions -contains 'Optimize PDF')){
        $checked=$true
    }

    if($checked){
        $listQuick.SetItemChecked($idx,$true)
    }
}
[void]$card.Controls.Add($listQuick)
New-Label $p 'Image format commands are always available in the Explorer menu. WEBP appears last in the image-format group.' 30 495 720 42 9 -Color $Muted|Out-Null

# RESIZE & LIMITS
$p=$pages['Resize & Limits']

$resizeHeading=New-Label $p 'Resize & Limits' 28 20 760 38 18 -Bold
$resizeHeading.TextAlign=[Drawing.ContentAlignment]::MiddleLeft
New-Label $p 'Edit the presets shown in the Explorer Resize and Target File Size menus.' 30 58 760 24 9 -Color $Muted|Out-Null

# Sanitize obviously unreasonable legacy/custom size targets before displaying.
$cleanSizePresets=@(
    @($s.Resize.FileSizePresetsKB) |
    ForEach-Object {
        try {
            $v=[int]$_
            if($v -ge 1 -and $v -le 102400){$v}
        } catch {}
    } |
    Sort-Object -Unique
)
if($cleanSizePresets.Count -eq 0){
    $cleanSizePresets=@(100,250,500,1024,2048,5120,10240,25600)
}

$widthEditor=New-ListEditor $p 'Width presets' 28 92 235 330 @($s.Resize.WidthPresets) 1 50000 'px'
$heightEditor=New-ListEditor $p 'Height presets' 278 92 235 330 @($s.Resize.HeightPresets) 1 50000 'px'
$sizeEditor=New-ListEditor $p 'Target file sizes' 528 92 260 330 @($cleanSizePresets) 1 102400 'KB'

# Useful starting values when no existing item is selected.
try{$widthEditor.Number.Value=1200}catch{}
try{$heightEditor.Number.Value=1080}catch{}
try{$sizeEditor.Number.Value=500}catch{}

# Clarify the practical custom ceiling.
New-Label $sizeEditor.Card 'Custom target: 1 KB to 100 MB' 18 284 210 22 8 -Color $Muted|Out-Null

# Separate lower card prevents the priority selector and explanation from colliding.
$priorityCard=New-Card $p 28 438 760 112
New-Label $priorityCard 'File-size strategy' 20 16 155 26 10 -Bold|Out-Null

$cboPriority=New-Object Windows.Forms.ComboBox
$cboPriority.Location='180,12'
$cboPriority.Size='235,30'
$cboPriority.DropDownStyle='DropDownList'
$cboPriority.BackColor=$InputColor
$cboPriority.ForeColor=$Ink
[void]$cboPriority.Items.Add('Balanced (recommended)')
[void]$cboPriority.Items.Add('Preserve quality')
[void]$cboPriority.Items.Add('Preserve resolution')

switch([string]$s.Resize.SizePriority){
    'PreserveQuality'{$cboPriority.SelectedIndex=1}
    'PreserveResolution'{$cboPriority.SelectedIndex=2}
    default{$cboPriority.SelectedIndex=0}
}
[void]$priorityCard.Controls.Add($cboPriority)

$priorityNote=New-Label $priorityCard 'Aspect ratio is always preserved. Target file sizes are hard maximums; Image Wrangler will aim for the selected size or smaller.' 20 56 710 44 9 -Color $Muted
$priorityNote.AutoEllipsis=$false

# PDF
$p=$pages['PDF']
New-Label $p 'PDF' 30 24 700 36 18 -Bold|Out-Null
New-Label $p 'Default behavior for Convert to Optimized PDF and PDF optimization.' 31 61 720 24 9 -Color $Muted|Out-Null
$card=New-Card $p 28 98 760 225
New-Label $card 'Default optimization profile' 22 20 300 24 11 -Bold|Out-Null
$cboPdf=New-Object Windows.Forms.ComboBox
$cboPdf.Location='22,55';$cboPdf.Size='250,30';$cboPdf.DropDownStyle='DropDownList'
$cboPdf.BackColor=$InputColor;$cboPdf.ForeColor=$Ink
@('MaximumQuality','Balanced','Smallest')|ForEach-Object{[void]$cboPdf.Items.Add($_)}
$cboPdf.SelectedItem=[string]$s.PDF.DefaultProfile
[void]$card.Controls.Add($cboPdf)
$dep=Get-IWDependencyStatus
New-Label $card ("ImageMagick: "+$(if($dep.ImageMagick){'Ready'}else{'NOT FOUND'})) 22 110 700 24 9 -Color $(if($dep.ImageMagick){$Cream}else{[Drawing.Color]::OrangeRed})|Out-Null
$heicModeText=if($dep.HeicMode){' ('+[string]$dep.HeicMode+')'}else{''}
New-Label $card ("HEIC encoding: "+$(if($dep.HeicSupported){'Ready'}else{'Encoder unavailable'})+$heicModeText) 22 140 700 24 9 -Color $(if($dep.HeicSupported){$Cream}else{[Drawing.Color]::OrangeRed})|Out-Null
New-Label $card ("qpdf: "+$(if($dep.Qpdf){'Ready'}else{'NOT FOUND'})) 22 170 700 24 9 -Color $(if($dep.Qpdf){$Cream}else{[Drawing.Color]::OrangeRed})|Out-Null

# SYSTEM
$p=$pages['System']
New-Label $p 'System' 30 24 700 36 18 -Bold|Out-Null
New-Label $p 'Explorer integration, Windows context-menu behavior, diagnostics and repair.' 31 61 740 24 9 -Color $Muted|Out-Null

$card=New-Card $p 28 98 760 220
$lblShell=New-Label $card 'Explorer integration: checking...' 22 20 700 25 10 -Bold
function Update-ShellStatus {
    $classes='HKCU:\Software\Classes'
    $legacy=Join-Path $classes 'SystemFileAssociations\.jpg\shell\ImageWrangler'
    $handler=Join-Path $classes 'SystemFileAssociations\.jpg\shellex\ContextMenuHandlers\ImageWrangler'
    $entry=Get-Item -LiteralPath $handler -ErrorAction SilentlyContinue
    $registered=Test-Path -LiteralPath $legacy
    if($entry){
        $clsid=$entry.GetValue('')
        if($clsid){
            $server=Get-Item -LiteralPath (Join-Path $classes "CLSID\$clsid\InprocServer32") -ErrorAction SilentlyContinue
            if($server){
                $dll=$server.GetValue('')
                $registered=$registered -or ($dll -and (Test-Path -LiteralPath $dll -PathType Leaf))
            }
        }
    }
    $lblShell.Text=if($registered){'Explorer integration: Registered'}else{'Explorer integration: Not registered'}
}
Update-ShellStatus

$btnRegister=New-RoundButton $card 'Register / Repair Explorer Menu' 22 62 225 36 -GoldButton
$btnRemoveShell=New-RoundButton $card 'Remove Explorer Menu' 260 62 185 36
$btnLogs=New-RoundButton $card 'Open Logs' 458 62 120 36
$btnAppRepair=New-RoundButton $card 'Repair Desktop / Start Menu' 22 115 225 36
$btnUninstall=New-RoundButton $card 'Uninstall Image Wrangler' 260 115 185 36 -Danger

$btnRegister.Add_Click({
    try{
        & (Join-Path $PSScriptRoot 'Register-ClassicContextMenu.ps1') -Refresh|Out-Null
        Update-ShellStatus
        [Windows.Forms.MessageBox]::Show('Explorer integration registered/repaired.','Image Wrangler')|Out-Null
    }catch{[Windows.Forms.MessageBox]::Show($_.Exception.Message,'Image Wrangler')|Out-Null}
})
$btnRemoveShell.Add_Click({
    try{& (Join-Path $PSScriptRoot 'Unregister-ClassicContextMenu.ps1')|Out-Null}
    catch{[Windows.Forms.MessageBox]::Show($_.Exception.Message,'Image Wrangler')|Out-Null}
    Update-ShellStatus
})
$btnLogs.Add_Click({
    $dir=Split-Path -Parent (Get-IWLogPath)
    Start-Process -FilePath explorer.exe -ArgumentList ('"{0}"' -f $dir)
})
$btnAppRepair.Add_Click({
    try{
        & (Join-Path $PSScriptRoot 'Register-Application.ps1')|Out-Null
        [Windows.Forms.MessageBox]::Show('Desktop and Start Menu shortcut registration repaired.','Image Wrangler')|Out-Null
    }catch{[Windows.Forms.MessageBox]::Show($_.Exception.Message,'Image Wrangler')|Out-Null}
})
$btnUninstall.Add_Click({
    try{
        $appRoot=Get-IWAppRoot
        if(Test-Path -LiteralPath (Join-Path $appRoot 'INSTALLER-MANAGED.txt')){
            $key='HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{A35F168F-809C-47A8-BAB9-B9AA92D018DA}_is1'
            $entry=Get-ItemProperty -LiteralPath $key -Name UninstallString -ErrorAction SilentlyContinue
            $match=if($entry){[regex]::Match($entry.UninstallString,'^"([^"]+)"\s*$')}
            if(-not $match -or -not $match.Success){throw 'The Image Wrangler uninstaller could not be found. Repair the installation or use Windows Settings > Installed apps.'}
            $uninstaller=$match.Groups[1].Value
            if((Split-Path -Parent $uninstaller) -ine $appRoot -or (Split-Path -Leaf $uninstaller) -notmatch '^unins\d+\.exe$' -or -not(Test-Path -LiteralPath $uninstaller -PathType Leaf)){
                throw 'The Image Wrangler uninstaller could not be found in the app folder. Repair the installation or use Windows Settings > Installed apps.'
            }
            Start-Process -FilePath $uninstaller
        }else{
            $vbs=Join-Path $PSScriptRoot 'Uninstall-ImageWrangler.vbs'
            if(-not(Test-Path -LiteralPath $vbs -PathType Leaf)){throw 'The Image Wrangler uninstaller could not be found.'}
            Start-Process -FilePath wscript.exe -ArgumentList @('//NoLogo',('"'+$vbs+'"'))
        }
        $form.Close()
    }catch{[Windows.Forms.MessageBox]::Show($_.Exception.Message,'Image Wrangler')|Out-Null}
})
New-Label $card 'The native Windows 11 Image Wrangler extension will eventually allow Image Wrangler itself to live in the modern menu.' 22 169 710 36 9 -Color $Muted|Out-Null

# Windows 11 context-menu style card
$styleCard=New-Card $p 28 335 760 205
New-Label $styleCard 'Windows 11 Context Menu Style' 22 17 400 28 11 -Bold|Out-Null
$currentStyle=Get-IWWindowsContextMenuStyle
$lblContextStyle=New-Label $styleCard ("Current: "+$(if($currentStyle -eq 'Classic'){'Classic Windows Style'}else{'Windows 11 Modern'})) 22 51 700 26 10 -Bold -Color $Gold

$rbModernMenu=New-Object Windows.Forms.RadioButton
$rbModernMenu.Text='Windows 11 Modern - compact menu + Show more options'
$rbModernMenu.Location='25,85';$rbModernMenu.Size='500,26'
$rbModernMenu.ForeColor=$Cream;$rbModernMenu.BackColor=[Drawing.Color]::Transparent
[void]$styleCard.Controls.Add($rbModernMenu)

$rbClassicMenu=New-Object Windows.Forms.RadioButton
$rbClassicMenu.Text='Classic Windows Style - full context menu immediately'
$rbClassicMenu.Location='25,116';$rbClassicMenu.Size='500,26'
$rbClassicMenu.ForeColor=$Cream;$rbClassicMenu.BackColor=[Drawing.Color]::Transparent
[void]$styleCard.Controls.Add($rbClassicMenu)

if($currentStyle -eq 'Classic'){$rbClassicMenu.Checked=$true}else{$rbModernMenu.Checked=$true}

$btnApplyMenuStyle=New-RoundButton $styleCard 'Apply & Restart Explorer' 525 93 190 38 -GoldButton
$btnApplyMenuStyle.Add_Click({
    try{
        $desired=if($rbClassicMenu.Checked){'Classic'}else{'Modern'}
        $friendly=if($desired -eq 'Classic'){'Classic Windows Style'}else{'Windows 11 Modern'}
        $r=[Windows.Forms.MessageBox]::Show(
            "Switch Windows Explorer to ${friendly}?`r`n`r`nExplorer will restart, which closes currently open File Explorer windows.",
            'Image Wrangler',
            [Windows.Forms.MessageBoxButtons]::YesNo,
            [Windows.Forms.MessageBoxIcon]::Question
        )
        if($r -eq [Windows.Forms.DialogResult]::Yes){
            Set-IWWindowsContextMenuStyle -Style $desired -RestartExplorer | Out-Null
            $lblContextStyle.Text="Current: $friendly"
        }
    }catch{
        [Windows.Forms.MessageBox]::Show($_.Exception.Message,'Image Wrangler',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Error)|Out-Null
    }
})
New-Label $styleCard 'This is reversible and applies only to your Windows user account.' 25 158 690 26 8 -Color $Muted|Out-Null

# UPDATES
$p=$pages['Updates']
New-Label $p 'Updates' 30 24 700 36 18 -Bold|Out-Null
New-Label $p 'Check WiredWest/Image-Wrangler on GitHub for newer releases.' 31 61 720 24 9 -Color $Muted|Out-Null
$card=New-Card $p 28 98 760 315
$chkAuto=New-CheckBox $card 'Automatically check for updates when Image Wrangler Settings opens' 22 22 ([bool]$s.Updates.AutomaticCheck) 650
New-Label $card 'Update channel' 22 62 140 24 9 -Bold|Out-Null
$cboChannel=New-Object Windows.Forms.ComboBox
$cboChannel.Location='165,58';$cboChannel.Size='160,30';$cboChannel.DropDownStyle='DropDownList'
$cboChannel.BackColor=$InputColor;$cboChannel.ForeColor=$Ink
@('Stable','Preview')|ForEach-Object{[void]$cboChannel.Items.Add($_)}
$cboChannel.SelectedItem=[string]$s.Updates.Channel
[void]$card.Controls.Add($cboChannel)

$lblUpdate=New-Label $card 'Update status has not been checked yet.' 22 110 705 48 11 -Bold
$lblLatest=New-Label $card '' 22 160 705 40 9 -Color $Muted
$btnCheck=New-RoundButton $card 'Check Now' 22 220 120 36 -GoldButton
$btnGet=New-RoundButton $card 'Download / Install Update' 155 220 205 36
$btnGet.Enabled=$false
$btnGitHub=New-RoundButton $card 'Open GitHub' 373 220 125 36

$script:LatestRelease=$null
function Invoke-SettingsUpdateCheck([bool]$Manual=$false){
    $lblUpdate.Text='Checking GitHub...'
    $lblLatest.Text=''
    $form.Refresh()
    $status=Get-IWUpdateStatus -Channel ([string]$cboChannel.SelectedItem) -Repository ([string]$s.Updates.Repository)
    $s.Updates.LastCheckUtc=[DateTime]::UtcNow.ToString('o')
    if($status.Success){
        $script:LatestRelease=$status.Release
        if($status.UpdateAvailable){
            $lblUpdate.Text="Update available: $($status.Release.Tag)"
            $lblUpdate.ForeColor=$Gold
            $lblLatest.Text="Installed: $($status.InstalledText)    Published: $($status.Release.PublishedAt)"
            $btnGet.Enabled=$true
        }else{
            $lblUpdate.Text='Image Wrangler is up to date.'
            $lblUpdate.ForeColor=$Cream
            $lblLatest.Text="Installed: $($status.InstalledText)    Latest: $($status.Release.Tag)"
            $btnGet.Enabled=$false
        }
    }else{
        $script:LatestRelease=$null
        $lblUpdate.Text=$status.Message
        $lblUpdate.ForeColor=[Drawing.Color]::FromArgb(240,180,95)
        $btnGet.Enabled=$false
    }
    if($Manual){Save-IWSettings $s}
}
$btnCheck.Add_Click({Invoke-SettingsUpdateCheck $true})
$btnGet.Add_Click({
    if($script:LatestRelease){
        try{
            $r=[Windows.Forms.MessageBox]::Show("Download and apply $($script:LatestRelease.Tag)?`r`n`r`nImage Wrangler Settings will close while the update is applied.",'Image Wrangler Update',[Windows.Forms.MessageBoxButtons]::YesNo,[Windows.Forms.MessageBoxIcon]::Question)
            if($r -eq [Windows.Forms.DialogResult]::Yes){
                Install-IWGitHubUpdate $script:LatestRelease
                $form.Close()
            }
        }catch{[Windows.Forms.MessageBox]::Show($_.Exception.Message,'Image Wrangler Update',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Information)|Out-Null}
    }
})
$btnGitHub.Add_Click({Start-Process ('https://github.com/'+[string]$s.Updates.Repository)})
New-Label $card 'Automatic checking only checks for a newer version. Updates are never installed without your approval.' 22 274 710 24 8 -Color $Muted|Out-Null

# DANGER ZONE
$p=$pages['DANGER ZONE']

$dangerHeading=New-Label $p 'DANGER ZONE' 28 20 760 44 18 -Bold -Color ([Drawing.Color]::FromArgb(255,205,205))
$dangerHeading.TextAlign=[Drawing.ContentAlignment]::MiddleCenter

# Main card is solid. Hazard stripes are confined to thin top/bottom bars
# so they never paint through controls or text.
$danger=New-Object Windows.Forms.Panel
$danger.Location='28,82'
$danger.Size='760,410'
$danger.BackColor=[Drawing.Color]::FromArgb(91,9,9)
[void]$p.Controls.Add($danger)

$hazardTop=New-Object Windows.Forms.Panel
$hazardTop.Location='0,0'
$hazardTop.Size='760,16'
$hazardTop.BackColor=[Drawing.Color]::FromArgb(78,8,8)
$hazardTop.Add_Paint({
    param($sender,$e)
    $pen=New-Object Drawing.Pen([Drawing.Color]::FromArgb(180,48,48),8)
    for($x=-30;$x -lt 800;$x+=34){
        $e.Graphics.DrawLine($pen,$x,16,$x+18,0)
    }
    $pen.Dispose()
})
[void]$danger.Controls.Add($hazardTop)

$hazardBottom=New-Object Windows.Forms.Panel
$hazardBottom.Location='0,394'
$hazardBottom.Size='760,16'
$hazardBottom.BackColor=[Drawing.Color]::FromArgb(78,8,8)
$hazardBottom.Add_Paint({
    param($sender,$e)
    $pen=New-Object Drawing.Pen([Drawing.Color]::FromArgb(180,48,48),8)
    for($x=-30;$x -lt 800;$x+=34){
        $e.Graphics.DrawLine($pen,$x,16,$x+18,0)
    }
    $pen.Dispose()
})
[void]$danger.Controls.Add($hazardBottom)

$titleBar=New-Object Windows.Forms.Panel
$titleBar.Location='20,35'
$titleBar.Size='720,58'
$titleBar.BackColor=[Drawing.Color]::FromArgb(145,18,18)
[void]$danger.Controls.Add($titleBar)

# Small black shadow behind white title.
$titleShadow=New-Object Windows.Forms.Label
$titleShadow.Text='!  OVERWRITE ORIGINAL FILES'
$titleShadow.Location='24,15'
$titleShadow.Size='660,32'
$titleShadow.Font=New-Object Drawing.Font('Segoe UI Semibold',15)
$titleShadow.ForeColor=[Drawing.Color]::Black
$titleShadow.BackColor=$titleBar.BackColor
[void]$titleBar.Controls.Add($titleShadow)

$title=New-Object Windows.Forms.Label
$title.Text='!  OVERWRITE ORIGINAL FILES'
$title.Location='22,13'
$title.Size='660,32'
$title.Font=New-Object Drawing.Font('Segoe UI Semibold',15)
$title.ForeColor=[Drawing.Color]::White
$title.BackColor=$titleBar.BackColor
[void]$titleBar.Controls.Add($title)
$title.BringToFront()

$chkOverwrite=New-Object Windows.Forms.CheckBox
$chkOverwrite.Text='ALLOW permanent replacement of original images/PDFs'
$chkOverwrite.Location='36,116'
$chkOverwrite.Size='660,30'
$chkOverwrite.Checked=[bool]$s.DangerZone.AllowOverwriteOriginals
$chkOverwrite.ForeColor=[Drawing.Color]::White
$chkOverwrite.BackColor=$danger.BackColor
$chkOverwrite.Font=New-Object Drawing.Font('Segoe UI Semibold',10.5)
[void]$danger.Controls.Add($chkOverwrite)

$warningShadow=New-Object Windows.Forms.Label
$warningShadow.Text='This can permanently replace or remove the source file after a successful conversion.'
$warningShadow.Location='39,159'
$warningShadow.Size='660,38'
$warningShadow.Font=New-Object Drawing.Font('Segoe UI',9)
$warningShadow.ForeColor=[Drawing.Color]::Black
$warningShadow.BackColor=$danger.BackColor
[void]$danger.Controls.Add($warningShadow)

$warningText=New-Object Windows.Forms.Label
$warningText.Text='This can permanently replace or remove the source file after a successful conversion.'
$warningText.Location='37,157'
$warningText.Size='660,38'
$warningText.Font=New-Object Drawing.Font('Segoe UI',9)
$warningText.ForeColor=[Drawing.Color]::White
$warningText.BackColor=$danger.BackColor
[void]$danger.Controls.Add($warningText)
$warningText.BringToFront()

$rbBatch=New-Object Windows.Forms.RadioButton
$rbBatch.Text='One warning for each batch'
$rbBatch.Location='45,218'
$rbBatch.Size='320,28'
$rbBatch.ForeColor=[Drawing.Color]::White
$rbBatch.BackColor=$danger.BackColor
[void]$danger.Controls.Add($rbBatch)

$rbEach=New-Object Windows.Forms.RadioButton
$rbEach.Text='Warning before every file'
$rbEach.Location='45,254'
$rbEach.Size='320,28'
$rbEach.ForeColor=[Drawing.Color]::White
$rbEach.BackColor=$danger.BackColor
[void]$danger.Controls.Add($rbEach)

if($s.DangerZone.ConfirmationMode -eq 'EveryFile'){
    $rbEach.Checked=$true
}else{
    $rbBatch.Checked=$true
}

$chkBackup=New-Object Windows.Forms.CheckBox
$chkBackup.Text='Back up originals into an Originals folder before replacement'
$chkBackup.Location='45,310'
$chkBackup.Size='650,30'
$chkBackup.Checked=[bool]$s.DangerZone.BackupOriginals
$chkBackup.ForeColor=[Drawing.Color]::White
$chkBackup.BackColor=$danger.BackColor
[void]$danger.Controls.Add($chkBackup)

$chkOverwrite.Add_CheckedChanged({
    if($chkOverwrite.Checked -and -not [bool]$s.DangerZone.AllowOverwriteOriginals){
        $r=[Windows.Forms.MessageBox]::Show(
            'This enables destructive replacement of original files. Image Wrangler will still warn before each overwrite batch or file. Enable DANGER ZONE?',
            'Image Wrangler',
            [Windows.Forms.MessageBoxButtons]::YesNo,
            [Windows.Forms.MessageBoxIcon]::Warning
        )
        if($r -ne [Windows.Forms.DialogResult]::Yes){
            $chkOverwrite.Checked=$false
        }
    }
})

# Footer
$lblSaveStatus=New-Label $footer '' 18 20 300 28 9 -Color $Muted
$btnClose=New-RoundButton $footer 'Close' 0 14 90 36
$btnSave=New-RoundButton $footer 'Save Settings' 0 14 125 36 -GoldButton

function Layout-IWFooter {
    if($null -eq $footer -or $footer.IsDisposed){return}

    $rightMargin=14
    $gap=10

    $saveX=$footer.ClientSize.Width-$rightMargin-$btnSave.Width
    $closeX=$saveX-$gap-$btnClose.Width

    # The form has a safe minimum width, but clamp anyway for unusual DPI states.
    if($closeX -lt 180){
        $closeX=180
        $saveX=$closeX+$btnClose.Width+$gap
    }

    $btnClose.Location=New-Object Drawing.Point($closeX,14)
    $btnSave.Location=New-Object Drawing.Point($saveX,14)

    $statusWidth=$closeX-36
    if($statusWidth -lt 120){$statusWidth=120}
    $lblSaveStatus.Size=New-Object Drawing.Size($statusWidth,28)
}

$footer.Add_Resize({Layout-IWFooter})
$form.Add_Shown({Layout-IWFooter})
$btnClose.Add_Click({$form.Close()})
Layout-IWFooter

function List-Ints($ListBox){
    @($ListBox.Items|ForEach-Object{[int]$_}|Sort-Object -Unique)
}

$btnSave.Add_Click({
    try{
        if($rbOverwrite.Checked -and -not $chkOverwrite.Checked){
            [Windows.Forms.MessageBox]::Show('Enable ALLOW permanent replacement in the DANGER ZONE before selecting Overwrite originals.','Image Wrangler',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Warning)|Out-Null
            return
        }

        $s.General.IncludeSubfolders=$chkSub.Checked
        $s.General.PreserveFolderStructure=$chkStruct.Checked
        $s.General.NeverUpscale=$chkUpscale.Checked
        $s.General.ShowErrorNotification=$chkError.Checked

        $s.Output.Mode=if($rbOverwrite.Checked){'Overwrite'}elseif($rbDedicated.Checked){'DedicatedFolder'}else{'SameFolder'}
        $s.Output.DedicatedFolder=$txtFolder.Text

        $s.Resize.WidthPresets=List-Ints $widthEditor.List
        $s.Resize.HeightPresets=List-Ints $heightEditor.List
        $s.Resize.FileSizePresetsKB=List-Ints $sizeEditor.List
        $s.Resize.SizePriority=switch($cboPriority.SelectedIndex){
            1 {'PreserveQuality'}
            2 {'PreserveResolution'}
            default {'Balanced'}
        }

        $s.QuickActions=@($listQuick.CheckedItems|ForEach-Object{[string]$_})
        $s.PDF.DefaultProfile=[string]$cboPdf.SelectedItem

        $s.DangerZone.AllowOverwriteOriginals=$chkOverwrite.Checked
        $s.DangerZone.ConfirmationMode=if($rbEach.Checked){'EveryFile'}else{'Batch'}
        $s.DangerZone.BackupOriginals=$chkBackup.Checked

        $s.Updates.AutomaticCheck=$chkAuto.Checked
        $s.Updates.Channel=[string]$cboChannel.SelectedItem

        Save-IWSettings $s
        & (Join-Path $PSScriptRoot 'Sync-NativeShellPresets.ps1') | Out-Null

        $lblSaveStatus.Text='Saved. Explorer menu presets were refreshed.'
        $lblSaveStatus.ForeColor=$Gold
    }catch{
        [Windows.Forms.MessageBox]::Show($_.Exception.Message,'Image Wrangler',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Error)|Out-Null
    }
})

Show-Page 'General'

# Final layout pass: keep any directly parented button within its parent bounds.
function Repair-IWButtonBounds($Parent){
    foreach($control in @($Parent.Controls)){
        if($control -is [Windows.Forms.Button]){
            $maxX=$Parent.ClientSize.Width-$control.Width-8
            if($control.Left -gt $maxX -and $maxX -ge 8){
                $control.Left=$maxX
            }
            if($control.Left -lt 0){$control.Left=8}

            $maxY=$Parent.ClientSize.Height-$control.Height-8
            if($control.Top -gt $maxY -and $maxY -ge 8){
                $control.Top=$maxY
            }
            if($control.Top -lt 0){$control.Top=8}
        }

        if($control.HasChildren){
            Repair-IWButtonBounds $control
        }
    }
}

$form.Add_Shown({
    Layout-IWFooter
    Repair-IWButtonBounds $form
})

# Automatic check after UI appears. It is intentionally a check only.
$timer=New-Object Windows.Forms.Timer
$timer.Interval=800
$timer.Add_Tick({
    $timer.Stop()
    if([bool]$s.Updates.AutomaticCheck){
        try{Invoke-SettingsUpdateCheck $false}catch{}
    }
})
$timer.Start()

[void]$form.ShowDialog()
