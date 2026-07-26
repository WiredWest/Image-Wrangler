Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:IWImageExtensions = @('.jpg','.jpeg','.png','.webp','.heic','.heif','.tif','.tiff','.bmp','.gif')
$script:IWPdfExtensions = @('.pdf')

function Get-IWAppRoot {
    return (Split-Path -Parent $PSScriptRoot)
}

function Get-IWDataRoot {
    $root = Join-Path $env:LOCALAPPDATA 'Wired West\Image Wrangler'
    if (-not (Test-Path $root)) { New-Item -ItemType Directory -Path $root -Force | Out-Null }
    return $root
}

function Get-IWSettingsPath { Join-Path (Get-IWDataRoot) 'settings.json' }
function Get-IWLogPath {
    $logDir = Join-Path (Get-IWDataRoot) 'Logs'
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
    Join-Path $logDir ("ImageWrangler-{0}.log" -f (Get-Date -Format 'yyyy-MM-dd'))
}

function Write-IWLog {
    param([string]$Message,[ValidateSet('INFO','WARN','ERROR')][string]$Level='INFO')
    $line = "{0} [{1}] {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'),$Level,$Message
    Add-Content -LiteralPath (Get-IWLogPath) -Value $line -Encoding UTF8
}

function Initialize-IWSettings {
    $settingsPath = Get-IWSettingsPath
    if (-not (Test-Path $settingsPath)) {
        Copy-Item -LiteralPath (Join-Path (Get-IWAppRoot) 'config\default-settings.json') -Destination $settingsPath -Force
    }
    return $settingsPath
}

function Get-IWSettings {
    $path = Initialize-IWSettings
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json)
}

function Save-IWSettings {
    param([Parameter(Mandatory)]$Settings)
    $path = Initialize-IWSettings
    $Settings | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $path -Encoding UTF8
    Write-IWLog "Settings saved to $path"
}

function Find-IWExecutable {
    param([Parameter(Mandatory)][string]$Name,[string]$ConfiguredPath='')

    # Always prefer Image Wrangler's verified private conversion engines.
    $appRoot = Get-IWAppRoot

    if ($Name -ieq 'magick.exe') {
        $portable = Join-Path $appRoot 'tools\ImageMagick-Portable\magick.exe'
        $portableMarker = Join-Path $appRoot 'tools\ImageMagick-Portable\IMAGE-WRANGLER-PORTABLE-VERIFIED.txt'

        if ((Test-Path -LiteralPath $portable) -and (Test-Path -LiteralPath $portableMarker)) {
            return (Resolve-Path -LiteralPath $portable).Path
        }

        $bundled = Join-Path $appRoot 'tools\ImageMagick\magick.exe'
    }
    elseif ($Name -ieq 'qpdf.exe') {
        $bundled = Join-Path $appRoot 'tools\qpdf\bin\qpdf.exe'
    }
    else {
        $bundled = $null
    }

    if ($bundled -and (Test-Path -LiteralPath $bundled)) {
        return (Resolve-Path -LiteralPath $bundled).Path
    }

    if ($ConfiguredPath -and (Test-Path -LiteralPath $ConfiguredPath)) {
        return (Resolve-Path -LiteralPath $ConfiguredPath).Path
    }

    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $candidates = @()
    if ($Name -ieq 'magick.exe') {
        $candidates += Get-ChildItem 'C:\Program Files\ImageMagick-*\magick.exe' -ErrorAction SilentlyContinue |
            Sort-Object FullName -Descending | Select-Object -ExpandProperty FullName
    }
    elseif ($Name -ieq 'qpdf.exe') {
        $candidates += @(
            'C:\Program Files\qpdf\bin\qpdf.exe',
            'C:\Program Files (x86)\qpdf\bin\qpdf.exe'
        )
        $candidates += Get-ChildItem 'C:\Program Files\qpdf*\bin\qpdf.exe' -ErrorAction SilentlyContinue |
            Sort-Object FullName -Descending | Select-Object -ExpandProperty FullName
    }

    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) { return $candidate }
    }
    return $null
}



function Get-IWMagickFormatMode {
    param(
        [Parameter(Mandatory)][string]$Magick,
        [Parameter(Mandatory)][string[]]$Formats
    )

    try {
        $text = & $Magick identify -list format 2>$null | Out-String
        foreach($line in @($text -split '\r?\n')) {
            foreach($format in $Formats) {
                $pattern = '^\s*' + [regex]::Escape($format) + '\*?\s+\S+\s+([rRwW+\-]+)\s+'
                if($line -match $pattern) {
                    return [string]$Matches[1]
                }
            }
        }
    } catch {}

    return ''
}

function Test-IWHeicWriteSupport {
    param([Parameter(Mandatory)][string]$Magick)
    $mode = Get-IWMagickFormatMode -Magick $Magick -Formats @('HEIC','HEIF')
    [pscustomobject]@{
        Mode = $mode
        CanRead = ($mode -match '(?i)r')
        CanWrite = ($mode -match '(?i)w')
    }
}


function Get-IWHeicHelperPath {
    Join-Path (Get-IWAppRoot) 'native\ImageWranglerHeic.exe'
}

function Test-IWWindowsHeicEncoder {
    $helper=Get-IWHeicHelperPath
    if(-not(Test-Path -LiteralPath $helper)){
        return [pscustomobject]@{Ready=$false;Helper=$helper;Message='HEIC helper is not built.'}
    }

    try{
        $output=& $helper --probe 2>&1 | Out-String
        $ok=($LASTEXITCODE -eq 0)
        return [pscustomobject]@{
            Ready=$ok
            Helper=$helper
            Message=$output.Trim()
        }
    }
    catch{
        return [pscustomobject]@{
            Ready=$false
            Helper=$helper
            Message=$_.Exception.Message
        }
    }
}

function Invoke-IWWindowsHeicEncode {
    param(
        [Parameter(Mandatory)][string]$Helper,
        [string]$Magick,
        [Parameter(Mandatory)][string]$InputPath,
        [Parameter(Mandatory)][string]$OutputPath,
        [Nullable[int]]$Width,
        [Nullable[int]]$Height,
        [int]$Quality=90,
        [bool]$StripMetadata=$false,
        [bool]$NeverUpscale=$true
    )

    $sourceExt=[IO.Path]::GetExtension($InputPath).ToLowerInvariant()
    $wicFriendly=$sourceExt -in @('.jpg','.jpeg','.png','.tif','.tiff','.bmp','.gif','.heic','.heif')

    $directInput=$InputPath
    $prepared=$null

    try{
        if(-not $wicFriendly){
            if([string]::IsNullOrWhiteSpace($Magick) -or -not(Test-Path -LiteralPath $Magick)){
                throw "Windows cannot decode '$sourceExt' directly and ImageMagick is unavailable for fallback preparation."
            }

            $tempDir=Join-Path (Get-IWDataRoot) 'Temp'
            New-Item -ItemType Directory -Path $tempDir -Force|Out-Null
            $prepared=Join-Path $tempDir (([guid]::NewGuid().ToString('N'))+'.png')

            Invoke-IWMagickEncode `
                -Magick $Magick `
                -InputPath $InputPath `
                -OutputPath $prepared `
                -Width $null `
                -Height $null `
                -Quality 100 `
                -StripMetadata $StripMetadata `
                -NeverUpscale $NeverUpscale

            $directInput=$prepared
        }

        Remove-Item -LiteralPath $OutputPath -Force -ErrorAction SilentlyContinue

        $w=if($Width){[int]$Width}else{0}
        $h=if($Height){[int]$Height}else{0}
        $upscaleFlag=if($NeverUpscale){1}else{0}

        $output=& $Helper `
            $directInput `
            $OutputPath `
            ([string]$Quality) `
            ([string]$w) `
            ([string]$h) `
            ([string]$upscaleFlag) 2>&1 | Out-String

        if($LASTEXITCODE -ne 0){
            throw ("Windows HEIC encoding failed:`r`n`r`n" + $output.Trim())
        }

        if(-not(Test-Path -LiteralPath $OutputPath) -or (Get-Item -LiteralPath $OutputPath).Length -le 0){
            throw 'Windows HEIC encoder reported success but did not create a valid output file.'
        }
    }
    finally{
        if($prepared){
            Remove-Item -LiteralPath $prepared -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-IWWindowsImageDimensions {
    param(
        [Parameter(Mandatory)][string]$Helper,
        [Parameter(Mandatory)][string]$Path
    )

    $output=& $Helper --size $Path 2>&1 | Out-String
    if($LASTEXITCODE -ne 0){
        throw ("Windows image-dimension query failed:`r`n`r`n" + $output.Trim())
    }

    $text=$output.Trim()
    if($text -notmatch '^\s*(\d+)\s+(\d+)\s*$'){
        throw "Unexpected Windows dimension result: '$text'"
    }

    [pscustomobject]@{
        Width=[int]$Matches[1]
        Height=[int]$Matches[2]
    }
}

function Get-IWEncodedImageDimensions {
    param(
        [Parameter(Mandatory)][string]$Format,
        [Parameter(Mandatory)]$Dependencies,
        [Parameter(Mandatory)][string]$Path,
        [string]$Magick
    )

    if($Format -in @('heic','heif')){
        return Get-IWWindowsImageDimensions `
            -Helper ([string]$Dependencies.HeicHelper) `
            -Path $Path
    }

    return Get-IWImageDimensions $Path $Magick
}

function Invoke-IWTargetImageEncode {
    param(
        [Parameter(Mandatory)][string]$Format,
        [Parameter(Mandatory)]$Dependencies,
        [Parameter(Mandatory)][string]$InputPath,
        [Parameter(Mandatory)][string]$OutputPath,
        [Nullable[int]]$Width,
        [Nullable[int]]$Height,
        [int]$Quality=90,
        [bool]$StripMetadata=$false,
        [bool]$NeverUpscale=$true
    )

    if($Format -in @('heic','heif')){
        Invoke-IWWindowsHeicEncode `
            -Helper ([string]$Dependencies.HeicHelper) `
            -Magick ([string]$Dependencies.ImageMagick) `
            -InputPath $InputPath `
            -OutputPath $OutputPath `
            -Width $Width `
            -Height $Height `
            -Quality $Quality `
            -StripMetadata $StripMetadata `
            -NeverUpscale $NeverUpscale
        return
    }

    Invoke-IWMagickEncode `
        -Magick ([string]$Dependencies.ImageMagick) `
        -InputPath $InputPath `
        -OutputPath $OutputPath `
        -Width $Width `
        -Height $Height `
        -Quality $Quality `
        -StripMetadata $StripMetadata `
        -NeverUpscale $NeverUpscale
}

function Get-IWDependencyStatus {
    $s = Get-IWSettings

    # Locating ImageMagick does not execute it. This is intentional:
    # HEIC no longer depends on ImageMagick at all, and some incomplete
    # ImageMagick runtimes emit delegates.xml warnings merely while being
    # probed for version/format information.
    $magick = Find-IWExecutable 'magick.exe' $s.Dependencies.ImageMagickPath
    $qpdf = Find-IWExecutable 'qpdf.exe' $s.Dependencies.QpdfPath

    $magickVersion = ''
    $qpdfVersion = ''

    # qpdf is safe to probe. ImageMagick is not executed here.
    if ($qpdf) {
        try {
            $oldEap=$ErrorActionPreference
            $ErrorActionPreference='SilentlyContinue'
            try {
                $qpdfVersion = ((& $qpdf --version 2>$null | Select-Object -First 1) | Out-String).Trim()
            }
            finally {
                $ErrorActionPreference=$oldEap
            }
        } catch {}
    }

    $appRoot = Get-IWAppRoot
    $bundledIM = Join-Path $appRoot 'tools\ImageMagick\magick.exe'
    $bundledQ = Join-Path $appRoot 'tools\qpdf\bin\qpdf.exe'

    $imBundled = $false
    $qBundled = $false

    if ($magick -and (Test-Path -LiteralPath $bundledIM)) {
        try {
            $imBundled = [string]::Equals(
                (Resolve-Path -LiteralPath $magick).Path,
                (Resolve-Path -LiteralPath $bundledIM).Path,
                [StringComparison]::OrdinalIgnoreCase
            )
        } catch {}
    }

    if ($qpdf -and (Test-Path -LiteralPath $bundledQ)) {
        try {
            $qBundled = [string]::Equals(
                (Resolve-Path -LiteralPath $qpdf).Path,
                (Resolve-Path -LiteralPath $bundledQ).Path,
                [StringComparison]::OrdinalIgnoreCase
            )
        } catch {}
    }

    # HEIC support is determined ONLY by the native Windows WIC helper.
    # ImageMagick HEIC/libheif state is completely irrelevant now.
    $wicHeic=Test-IWWindowsHeicEncoder

    [pscustomobject]@{
        ImageMagick=$magick
        Qpdf=$qpdf
        HeicSupported=[bool]$wicHeic.Ready
        HeicMode=$(if($wicHeic.Ready){'Windows WIC HEVC'}else{'Windows WIC unavailable'})
        HeicImageMagick=$null
        HeicHelper=$wicHeic.Helper
        HeicHelperMessage=$wicHeic.Message
        ImageMagickVersion=$magickVersion
        QpdfVersion=$qpdfVersion
        ImageMagickBundled=$imBundled
        QpdfBundled=$qBundled
    }
}

function Expand-IWInputPaths {
    param([Parameter(Mandatory)][string[]]$InputPaths,[ValidateSet('Image','PDF','Any')][string]$Kind='Any')
    $settings = Get-IWSettings
    $results = New-Object System.Collections.Generic.List[object]
    $seen = @{}
    foreach ($raw in $InputPaths) {
        if ([string]::IsNullOrWhiteSpace($raw)) { continue }
        $path = [Environment]::ExpandEnvironmentVariables($raw.Trim('"'))
        if (-not (Test-Path -LiteralPath $path)) { Write-IWLog "Input not found: $path" 'WARN'; continue }
        $item = Get-Item -LiteralPath $path -Force
        if ($item.PSIsContainer) {
            $root = $item.FullName.TrimEnd('\')
            $gciArgs = @{LiteralPath=$item.FullName;File=$true;Force=$true;ErrorAction='SilentlyContinue'}
            if ($settings.General.IncludeSubfolders) { $gciArgs.Recurse = $true }
            foreach ($f in (Get-ChildItem @gciArgs)) {
                $ext = $f.Extension.ToLowerInvariant()
                $ok = ($Kind -eq 'Any' -and (($script:IWImageExtensions -contains $ext) -or ($script:IWPdfExtensions -contains $ext))) -or
                      ($Kind -eq 'Image' -and ($script:IWImageExtensions -contains $ext)) -or
                      ($Kind -eq 'PDF' -and ($script:IWPdfExtensions -contains $ext))
                if ($ok -and -not $seen.ContainsKey($f.FullName.ToLowerInvariant())) {
                    $seen[$f.FullName.ToLowerInvariant()]=$true
                    $results.Add([pscustomobject]@{Path=$f.FullName;Root=$root;FromFolder=$true})
                }
            }
        } else {
            $ext = $item.Extension.ToLowerInvariant()
            $ok = ($Kind -eq 'Any' -and (($script:IWImageExtensions -contains $ext) -or ($script:IWPdfExtensions -contains $ext))) -or
                  ($Kind -eq 'Image' -and ($script:IWImageExtensions -contains $ext)) -or
                  ($Kind -eq 'PDF' -and ($script:IWPdfExtensions -contains $ext))
            if ($ok -and -not $seen.ContainsKey($item.FullName.ToLowerInvariant())) {
                $seen[$item.FullName.ToLowerInvariant()]=$true
                $results.Add([pscustomobject]@{Path=$item.FullName;Root=$item.DirectoryName;FromFolder=$false})
            }
        }
    }
    return $results
}

function Get-IWSafePath {
    param([Parameter(Mandatory)][string]$Path,[string]$Collision='AutoRename')
    if (-not (Test-Path -LiteralPath $Path)) { return $Path }
    if ($Collision -eq 'Overwrite') { return $Path }
    $dir=[IO.Path]::GetDirectoryName($Path); $name=[IO.Path]::GetFileNameWithoutExtension($Path); $ext=[IO.Path]::GetExtension($Path)
    for($i=2;$i -lt 10000;$i++) {
        $candidate=Join-Path $dir ("{0} ({1}){2}" -f $name,$i,$ext)
        if(-not(Test-Path -LiteralPath $candidate)){ return $candidate }
    }
    throw "Could not generate a unique output filename for $Path"
}

function Resolve-IWOutputPath {
    param(
        [Parameter(Mandatory)]$InputRecord,
        [Parameter(Mandatory)][string]$OutputExtension,
        [string]$Suffix='-converted',
        [switch]$OverwriteMode
    )
    $settings=Get-IWSettings
    $src=$InputRecord.Path
    $srcDir=[IO.Path]::GetDirectoryName($src)
    $base=[IO.Path]::GetFileNameWithoutExtension($src)
    $ext='.'+$OutputExtension.TrimStart('.').ToLowerInvariant()

    if ($OverwriteMode) {
        return (Join-Path $srcDir ($base+$ext))
    }

    if ($settings.Output.Mode -eq 'DedicatedFolder' -and $settings.Output.DedicatedFolder) {
        $destRoot=[Environment]::ExpandEnvironmentVariables([string]$settings.Output.DedicatedFolder)
        if (-not(Test-Path -LiteralPath $destRoot)){ New-Item -ItemType Directory -Path $destRoot -Force|Out-Null }
        $destDir=$destRoot
        if ($settings.General.PreserveFolderStructure -and $InputRecord.FromFolder) {
            $relative=$srcDir.Substring(([string]$InputRecord.Root).Length).TrimStart('\')
            if ($relative) { $destDir=Join-Path $destRoot $relative; New-Item -ItemType Directory -Path $destDir -Force|Out-Null }
        }
    } else { $destDir=$srcDir }

    $sameExt=([IO.Path]::GetExtension($src).ToLowerInvariant() -eq $ext)
    $name = if ($sameExt -or $Suffix) { $base+$Suffix+$ext } else { $base+$ext }
    Get-IWSafePath (Join-Path $destDir $name) $settings.Output.Collision
}


function Get-IWMagickRuntimeLayout {
    param([Parameter(Mandatory)][string]$Magick)

    $root=Split-Path -Parent $Magick
    $configurePath=$null
    $coderPath=$null
    $filterPath=$null

    # Configuration XML is commonly beside magick.exe in portable Windows
    # distributions. Fall back to a recursive lookup for dynamic layouts.
    if(Test-Path -LiteralPath (Join-Path $root 'delegates.xml')){
        $configurePath=$root
    }
    else{
        try{
            $config=Get-ChildItem -LiteralPath $root -Filter 'delegates.xml' -File -Recurse -ErrorAction SilentlyContinue |
                Select-Object -First 1
            if($config){$configurePath=$config.Directory.FullName}
        }catch{}
    }

    # Dynamic Windows builds use IM_MOD_RL_* coder DLLs. Locating the JPEG
    # coder gives us the correct coder module directory without trusting the
    # ImageMagick registry.
    try{
        $jpegCoder=Get-ChildItem -LiteralPath $root -Filter 'IM_MOD_RL_JPEG_*.dll' -File -Recurse -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if($jpegCoder){$coderPath=$jpegCoder.Directory.FullName}
    }catch{}

    try{
        $filter=Get-ChildItem -LiteralPath $root -Filter 'IM_MOD_RL_ANALYZE_*.dll' -File -Recurse -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if($filter){$filterPath=$filter.Directory.FullName}
    }catch{}

    [pscustomobject]@{
        Root=$root
        ConfigurePath=$configurePath
        CoderPath=$coderPath
        FilterPath=$filterPath
    }
}

function Invoke-IWMagickNative {
    param(
        [Parameter(Mandatory)][string]$Magick,
        [Parameter(Mandatory)][object[]]$Arguments
    )

    $layout=Get-IWMagickRuntimeLayout -Magick $Magick
    $oldEap=$ErrorActionPreference
    $exitCode=$null
    $output=''

    $names=@(
        'MAGICK_HOME',
        'MAGICK_CONFIGURE_PATH',
        'MAGICK_CODER_MODULE_PATH',
        'MAGICK_FILTER_MODULE_PATH',
        'MAGICK_ERRORMODE',
        'PATH'
    )

    $saved=@{}
    foreach($name in $names){
        $saved[$name]=[Environment]::GetEnvironmentVariable($name,'Process')
    }

    try {
        # Force ImageMagick to use the runtime that contains THIS magick.exe.
        # This prevents stale ImageMagick installer registry paths from
        # redirecting coder/config lookups to deleted temporary directories.
        $env:MAGICK_HOME=$layout.Root
        $env:MAGICK_ERRORMODE='1'

        if($layout.ConfigurePath){
            $env:MAGICK_CONFIGURE_PATH=$layout.ConfigurePath
        }else{
            Remove-Item Env:MAGICK_CONFIGURE_PATH -ErrorAction SilentlyContinue
        }

        if($layout.CoderPath){
            $env:MAGICK_CODER_MODULE_PATH=$layout.CoderPath
        }else{
            Remove-Item Env:MAGICK_CODER_MODULE_PATH -ErrorAction SilentlyContinue
        }

        if($layout.FilterPath){
            $env:MAGICK_FILTER_MODULE_PATH=$layout.FilterPath
        }else{
            Remove-Item Env:MAGICK_FILTER_MODULE_PATH -ErrorAction SilentlyContinue
        }

        $existingPath=$saved['PATH']
        if([string]::IsNullOrWhiteSpace($existingPath)){
            $env:PATH=$layout.Root
        }else{
            $env:PATH=$layout.Root+';'+$existingPath
        }

        # Native stderr is diagnostic output. Do not let Windows PowerShell
        # turn a native warning into a terminating script ErrorRecord.
        $ErrorActionPreference='Continue'
        $output=(& $Magick @Arguments 2>&1 | Out-String)
        $exitCode=$LASTEXITCODE
    }
    finally {
        $ErrorActionPreference=$oldEap

        foreach($name in $names){
            $value=$saved[$name]
            if($null -eq $value){
                Remove-Item ("Env:"+$name) -ErrorAction SilentlyContinue
            }else{
                [Environment]::SetEnvironmentVariable($name,[string]$value,'Process')
            }
        }
    }

    [pscustomobject]@{
        ExitCode=if($null -eq $exitCode){-1}else{[int]$exitCode}
        Output=[string]$output
        RuntimeRoot=$layout.Root
        ConfigurePath=$layout.ConfigurePath
        CoderPath=$layout.CoderPath
    }
}

function Get-IWImageDimensions {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Magick
    )

    $result=Invoke-IWMagickNative `
        -Magick $Magick `
        -Arguments @('identify','-ping','-format','%w %h','--',$Path)

    if($result.ExitCode -ne 0){
        throw ("Unable to read image dimensions for '{0}':`r`n`r`n{1}" -f $Path,$result.Output.Trim())
    }

    # Warnings may precede stdout, so parse the final width/height pair.
    $raw=$result.Output.Trim()
    if($raw -notmatch '(\d+)\s+(\d+)\s*$'){
        throw "Unable to parse image dimensions for '$Path'. ImageMagick returned: $raw"
    }

    [pscustomobject]@{
        Width=[int]$Matches[1]
        Height=[int]$Matches[2]
    }
}

function New-IWResizeGeometry {
    param([Nullable[int]]$Width,[Nullable[int]]$Height,[bool]$NeverUpscale=$true)
    if (-not $Width -and -not $Height) { return $null }
    $suffix=if($NeverUpscale){'>'}else{''}
    if($Width -and $Height){ return "${Width}x${Height}${suffix}" }
    if($Width){ return "${Width}x${suffix}" }
    return "x${Height}${suffix}"
}

function Invoke-IWMagickEncode {
    param(
        [Parameter(Mandatory)][string]$Magick,
        [Parameter(Mandatory)][string]$InputPath,
        [Parameter(Mandatory)][string]$OutputPath,
        [Nullable[int]]$Width,
        [Nullable[int]]$Height,
        [int]$Quality=90,
        [bool]$StripMetadata=$false,
        [bool]$NeverUpscale=$true
    )

    $args=@($InputPath,'-auto-orient')
    $geometry=New-IWResizeGeometry $Width $Height $NeverUpscale
    if($geometry){ $args += @('-resize',$geometry) }
    if($StripMetadata){$args+='-strip'}

    $ext=[IO.Path]::GetExtension($OutputPath).ToLowerInvariant()
    $isHeic=($ext -in @('.heic','.heif'))

    if($ext -in @('.jpg','.jpeg','.webp','.heic','.heif')){
        $args += @('-quality',[string]$Quality)
    }

    if($ext -in @('.jpg','.jpeg')){
        $args += @('-interlace','Plane')
    }

    if($isHeic){
        # Favor broad compatibility and avoid carrying problematic HEIC color
        # metadata from unrelated source formats.
        $args += @(
            '-colorspace','sRGB',
            '-alpha','off',
            '-define','heic:preserve-cicp=false',
            '-define','heic:chroma=420',
            '-define','heic:speed=5'
        )
        $outputTarget='HEIC:'+$OutputPath
    }
    else {
        $outputTarget=$OutputPath
    }

    $args += $outputTarget
    $result=Invoke-IWMagickNative -Magick $Magick -Arguments $args

    if($result.ExitCode -ne 0){
        if($isHeic){
            throw ("HEIC encoding failed. ImageMagick requires writable HEIC/libheif support.`r`n`r`n" + $result.Output.Trim())
        }
        throw ("ImageMagick failed with exit code {0}:`r`n`r`n{1}" -f $result.ExitCode,$result.Output.Trim())
    }

    if(-not(Test-Path -LiteralPath $OutputPath)){
        throw ("ImageMagick exited successfully but did not create the expected output file:`r`n{0}`r`n`r`n{1}" -f $OutputPath,$result.Output.Trim())
    }

    # ImageMagick may emit harmless configuration warnings such as a missing
    # delegates.xml even when a simple conversion succeeds. Keep those out of
    # the user-facing error path, but retain them in Image Wrangler's log.
    if(-not [string]::IsNullOrWhiteSpace($result.Output)){
        $diagnostic=$result.Output.Trim()
        if($diagnostic -match '(?i)warning|UnableToOpenConfigureFile'){
            Write-IWLog ("ImageMagick diagnostic while creating '{0}': {1}" -f $OutputPath,$diagnostic) 'WARN'
        }
    }
}


function Get-IWMaxBytesSuffix {
    param([Parameter(Mandatory)][long]$MaxBytes)

    $oneMB = 1024L * 1024L
    if($MaxBytes -ge $oneMB -and ($MaxBytes % $oneMB) -eq 0) {
        return ('-{0}mb' -f [int]($MaxBytes / $oneMB))
    }

    if(($MaxBytes % 1024L) -eq 0) {
        return ('-{0}kb' -f [int]($MaxBytes / 1024L))
    }

    return ('-{0}b' -f $MaxBytes)
}

function Convert-IWImage {
    param(
        [Parameter(Mandatory)]$InputRecord,
        [string]$Format,
        [Nullable[int]]$Width,
        [Nullable[int]]$Height,
        [Nullable[long]]$MaxBytes,
        [Nullable[int]]$Quality,
        [Nullable[bool]]$StripMetadata,
        [string]$Suffix='-converted',
        [switch]$OverwriteMode
    )
    $settings=Get-IWSettings
    $dep=Get-IWDependencyStatus
    $source=$InputRecord.Path
    if(-not $Format){ $Format=[IO.Path]::GetExtension($source).TrimStart('.').ToLowerInvariant() }
    if($Format -eq 'jpeg'){$Format='jpg'}
    if($Format -eq 'tif'){$Format='tiff'}

    if($Format -notin @('heic','heif') -and -not $dep.ImageMagick){
        throw 'ImageMagick was not found. Install ImageMagick 7 or set its path in Settings.'
    }

    if($Format -in @('heic','heif') -and -not $dep.HeicSupported){
        $detail=if($dep.HeicHelperMessage){[string]$dep.HeicHelperMessage}else{'Windows HEIF encoder is unavailable.'}
        throw ("HEIC encoding is unavailable through Windows.`r`n`r`n" + $detail)
    }

    $activeMagick=[string]$dep.ImageMagick

    $fmtKey=switch($Format){'jpg'{'JPEG'};'webp'{'WEBP'};'heic'{'HEIC'};'heif'{'HEIC'};'png'{'PNG'};default{$null}}
    if(-not $Quality){
        if($fmtKey -and ($settings.Formats.$fmtKey).PSObject.Properties['Quality']){$Quality=[int]$settings.Formats.$fmtKey.Quality}else{$Quality=90}
    }
    if($null -eq $StripMetadata){
        if($fmtKey){$StripMetadata=[bool]$settings.Formats.$fmtKey.StripMetadata}else{$StripMetadata=$false}
    }

    $tempDir=Join-Path (Get-IWDataRoot) 'Temp'; New-Item -ItemType Directory -Path $tempDir -Force|Out-Null
    $temp=Join-Path $tempDir (([guid]::NewGuid().ToString('N'))+'.'+$Format)
    try {
        $targetWidth=$Width; $targetHeight=$Height; $q=[int]$Quality
        Invoke-IWTargetImageEncode $Format $dep $source $temp $targetWidth $targetHeight $q ([bool]$StripMetadata) ([bool]$settings.General.NeverUpscale)

        if($MaxBytes -and (Get-Item -LiteralPath $temp).Length -gt $MaxBytes){
            $lossy=$Format -in @('jpg','webp','heic','heif')
            if($lossy){
                $lo=35;$hi=$q;$best=$null
                while($lo -le $hi){
                    $mid=[int][math]::Floor(($lo+$hi)/2)
                    Remove-Item $temp -Force -ErrorAction SilentlyContinue
                    Invoke-IWTargetImageEncode $Format $dep $source $temp $targetWidth $targetHeight $mid ([bool]$StripMetadata) ([bool]$settings.General.NeverUpscale)
                    $len=(Get-Item $temp).Length
                    if($len -le $MaxBytes){$best=$mid;$lo=$mid+1}else{$hi=$mid-1}
                }
                if($best){
                    Remove-Item $temp -Force -ErrorAction SilentlyContinue
                    Invoke-IWTargetImageEncode $Format $dep $source $temp $targetWidth $targetHeight $best ([bool]$StripMetadata) ([bool]$settings.General.NeverUpscale)
                }
            }

            $round=0
            while((Get-Item $temp).Length -gt $MaxBytes -and $round -lt 12){
                $dims=Get-IWEncodedImageDimensions $Format $dep $temp $activeMagick
                $targetWidth=[math]::Max(64,[int]($dims.Width*0.88))
                $targetHeight=[math]::Max(64,[int]($dims.Height*0.88))
                $q=if($lossy){[math]::Max(42,$q-3)}else{$q}
                Remove-Item $temp -Force -ErrorAction SilentlyContinue
                Invoke-IWTargetImageEncode $Format $dep $source $temp $targetWidth $targetHeight $q ([bool]$StripMetadata) $false
                $round++
            }
            if((Get-Item $temp).Length -gt $MaxBytes){ throw "Could not meet the requested maximum size of $MaxBytes bytes without reducing below safe limits." }
        }

        $effectiveSuffix=$Suffix
        if($Suffix -eq '@dimensions'){
            $actual=Get-IWEncodedImageDimensions $Format $dep $temp $activeMagick
            $effectiveSuffix=('-{0}x{1}' -f $actual.Width,$actual.Height)
        }
        elseif($Suffix -eq '@maxbytes'){
            if(-not $MaxBytes){throw 'Internal naming error: @maxbytes requires MaxBytes.'}
            $effectiveSuffix=Get-IWMaxBytesSuffix $MaxBytes
        }

        $final=Resolve-IWOutputPath $InputRecord $Format $effectiveSuffix -OverwriteMode:$OverwriteMode

        if($OverwriteMode){
            $same=[string]::Equals((Resolve-Path $source).Path,$final,[StringComparison]::OrdinalIgnoreCase)
            if($same){
                Move-Item -LiteralPath $temp -Destination $source -Force
            } else {
                if(Test-Path -LiteralPath $final){Remove-Item -LiteralPath $final -Force}
                Move-Item -LiteralPath $temp -Destination $final -Force
                Remove-Item -LiteralPath $source -Force
            }
        } else {
            Move-Item -LiteralPath $temp -Destination $final -Force
        }
        Write-IWLog "Converted '$source' -> '$final'"
        return $final
    } finally { if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue} }
}


function Write-IWJpegPdf {
    param(
        [Parameter(Mandatory)][string]$JpegPath,
        [Parameter(Mandatory)][string]$PdfPath,
        [Parameter(Mandatory)][string]$Magick
    )

    $dims = Get-IWImageDimensions $JpegPath $Magick
    $iw = [double]$dims.Width
    $ih = [double]$dims.Height

    # Use a print-friendly page whose longest side is 11 inches (792 points),
    # while preserving the source aspect ratio exactly.
    if ($iw -ge $ih) {
        $pageW = 792.0
        $pageH = 792.0 * ($ih / $iw)
    } else {
        $pageH = 792.0
        $pageW = 792.0 * ($iw / $ih)
    }

    $inv = [Globalization.CultureInfo]::InvariantCulture
    $pw = [string]::Format($inv, '{0:0.###}', $pageW)
    $ph = [string]::Format($inv, '{0:0.###}', $pageH)

    $jpeg = [IO.File]::ReadAllBytes($JpegPath)
    $contentText = "q`n$pw 0 0 $ph 0 0 cm`n/Im0 Do`nQ`n"
    $ascii = [Text.Encoding]::ASCII
    $content = $ascii.GetBytes($contentText)

    $fs = [IO.File]::Open(
        $PdfPath,
        [IO.FileMode]::Create,
        [IO.FileAccess]::Write,
        [IO.FileShare]::None
    )

    try {
        function WriteAscii([string]$Text) {
            $bytes = $ascii.GetBytes($Text)
            $fs.Write($bytes,0,$bytes.Length)
        }

        $offsets = New-Object 'System.Collections.Generic.List[long]'
        $offsets.Add(0)

        WriteAscii "%PDF-1.4`n% Image Wrangler by Wired West`n"

        $offsets.Add($fs.Position)
        WriteAscii "1 0 obj`n<< /Type /Catalog /Pages 2 0 R >>`nendobj`n"

        $offsets.Add($fs.Position)
        WriteAscii "2 0 obj`n<< /Type /Pages /Kids [3 0 R] /Count 1 >>`nendobj`n"

        $offsets.Add($fs.Position)
        WriteAscii "3 0 obj`n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $pw $ph] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>`nendobj`n"

        $offsets.Add($fs.Position)
        WriteAscii "4 0 obj`n<< /Type /XObject /Subtype /Image /Width $($dims.Width) /Height $($dims.Height) /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length $($jpeg.Length) >>`nstream`n"
        $fs.Write($jpeg,0,$jpeg.Length)
        WriteAscii "`nendstream`nendobj`n"

        $offsets.Add($fs.Position)
        WriteAscii "5 0 obj`n<< /Length $($content.Length) >>`nstream`n"
        $fs.Write($content,0,$content.Length)
        WriteAscii "endstream`nendobj`n"

        $xref = $fs.Position
        WriteAscii "xref`n0 6`n"
        WriteAscii "0000000000 65535 f `n"
        for($n=1;$n -le 5;$n++) {
            WriteAscii (($offsets[$n].ToString('0000000000')) + " 00000 n `n")
        }
        WriteAscii "trailer`n<< /Size 6 /Root 1 0 R >>`nstartxref`n$xref`n%%EOF`n"
    }
    finally {
        $fs.Dispose()
    }
}

function Convert-IWImageToPdf {
    param(
        [Parameter(Mandatory)]$InputRecord,
        [switch]$OverwriteMode
    )

    $dep = Get-IWDependencyStatus
    if (-not $dep.ImageMagick) { throw 'ImageMagick was not found.' }

    $source = $InputRecord.Path
    $final = Resolve-IWOutputPath $InputRecord 'pdf' '' -OverwriteMode:$OverwriteMode
    $tempDir = Join-Path (Get-IWDataRoot) 'Temp'
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
    $token = [guid]::NewGuid().ToString('N')
    $tempJpg = Join-Path $tempDir ($token + '.jpg')
    $tempPdf = Join-Path $tempDir ($token + '.pdf')

    try {
        $args = @(
            $source,
            '-auto-orient',
            '-background','white',
            '-alpha','remove',
            '-alpha','off',
            '-colorspace','sRGB',
            '-quality','95',
            '-interlace','Plane',
            $tempJpg
        )

        $magickResult=Invoke-IWMagickNative -Magick $dep.ImageMagick -Arguments $args
        if($magickResult.ExitCode -ne 0 -or -not(Test-Path -LiteralPath $tempJpg)){
            throw ("Image preparation failed with exit code {0}:`r`n`r`n{1}" -f $magickResult.ExitCode,$magickResult.Output.Trim())
        }
        if($magickResult.Output -match '(?i)warning|UnableToOpenConfigureFile'){
            Write-IWLog ("ImageMagick PDF preparation diagnostic for '{0}': {1}" -f $source,$magickResult.Output.Trim()) 'WARN'
        }

        Write-IWJpegPdf -JpegPath $tempJpg -PdfPath $tempPdf -Magick $dep.ImageMagick

        if ($OverwriteMode) {
            if (Test-Path -LiteralPath $final) { Remove-Item -LiteralPath $final -Force }
            Move-Item -LiteralPath $tempPdf -Destination $final -Force
            Remove-Item -LiteralPath $source -Force
        } else {
            Move-Item -LiteralPath $tempPdf -Destination $final -Force
        }

        Write-IWLog "Converted image '$source' -> PDF '$final'"
        return $final
    }
    finally {
        foreach($p in @($tempJpg,$tempPdf)) {
            if(Test-Path -LiteralPath $p) {
                Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

function Convert-IWImageToOptimizedPdf {
    param(
        [Parameter(Mandatory)]$InputRecord,
        [ValidateSet('MaximumQuality','Balanced','Smallest')][string]$Profile='Balanced',
        [switch]$OverwriteMode
    )

    $dep = Get-IWDependencyStatus
    if (-not $dep.ImageMagick) { throw 'ImageMagick was not found.' }

    $source = $InputRecord.Path

    switch ($Profile) {
        'MaximumQuality' { $jpegQuality=92; $maxEdge=3600 }
        'Smallest'       { $jpegQuality=72; $maxEdge=1600 }
        default          { $jpegQuality=82; $maxEdge=2400 }
    }

    $final = Resolve-IWOutputPath $InputRecord 'pdf' '-optimized' -OverwriteMode:$OverwriteMode
    $tempDir = Join-Path (Get-IWDataRoot) 'Temp'
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
    $token = [guid]::NewGuid().ToString('N')
    $tempJpg = Join-Path $tempDir ($token + '.jpg')
    $tempPdf = Join-Path $tempDir ($token + '.pdf')
    $tempQpdf = Join-Path $tempDir ($token + '-qpdf.pdf')

    try {
        $args = @(
            $source,
            '-auto-orient',
            '-background','white',
            '-alpha','remove',
            '-alpha','off',
            '-colorspace','sRGB',
            '-resize',("${maxEdge}x${maxEdge}>"),
            '-strip',
            '-quality',[string]$jpegQuality,
            '-interlace','Plane',
            $tempJpg
        )

        $magickResult=Invoke-IWMagickNative -Magick $dep.ImageMagick -Arguments $args
        if($magickResult.ExitCode -ne 0 -or -not(Test-Path -LiteralPath $tempJpg)){
            throw ("Optimized image preparation failed with exit code {0}:`r`n`r`n{1}" -f $magickResult.ExitCode,$magickResult.Output.Trim())
        }
        if($magickResult.Output -match '(?i)warning|UnableToOpenConfigureFile'){
            Write-IWLog ("ImageMagick optimized-PDF diagnostic for '{0}': {1}" -f $source,$magickResult.Output.Trim()) 'WARN'
        }

        Write-IWJpegPdf -JpegPath $tempJpg -PdfPath $tempPdf -Magick $dep.ImageMagick

        $readyPdf = $tempPdf
        if ($dep.Qpdf) {
            $qargs = @(
                '--compress-streams=y',
                '--recompress-flate',
                '--compression-level=9',
                '--object-streams=generate',
                $tempPdf,
                $tempQpdf
            )
            $qout = & $dep.Qpdf @qargs 2>&1 | Out-String
            if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $tempQpdf)) {
                $readyPdf = $tempQpdf
            } else {
                Write-IWLog "qpdf final pass skipped for '$source': $qout" 'WARN'
            }
        }

        if ($OverwriteMode) {
            if (Test-Path -LiteralPath $final) { Remove-Item -LiteralPath $final -Force }
            Copy-Item -LiteralPath $readyPdf -Destination $final -Force
            Remove-Item -LiteralPath $source -Force
        } else {
            Copy-Item -LiteralPath $readyPdf -Destination $final -Force
        }

        Write-IWLog "Converted image '$source' -> optimized PDF '$final' ($Profile)"
        return $final
    }
    finally {
        foreach($p in @($tempJpg,$tempPdf,$tempQpdf)) {
            if(Test-Path -LiteralPath $p) {
                Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

function Optimize-IWPdf {
    param([Parameter(Mandatory)]$InputRecord,[ValidateSet('MaximumQuality','Balanced','Smallest')][string]$Profile='Balanced',[switch]$OverwriteMode)
    $settings=Get-IWSettings; $dep=Get-IWDependencyStatus
    if(-not $dep.Qpdf){ throw 'qpdf was not found. Install qpdf or set its path in Settings.' }
    $source=$InputRecord.Path
    $final=Resolve-IWOutputPath $InputRecord 'pdf' '-optimized' -OverwriteMode:$OverwriteMode
    $tempDir=Join-Path (Get-IWDataRoot) 'Temp';New-Item -ItemType Directory -Path $tempDir -Force|Out-Null
    $temp=Join-Path $tempDir (([guid]::NewGuid().ToString('N'))+'.pdf')
    $args=@('--compress-streams=y','--recompress-flate','--compression-level=9','--object-streams=generate')
    if($Profile -eq 'Balanced'){$args+='--optimize-images'}
    if($Profile -eq 'Smallest'){$args+=@('--optimize-images','--oi-min-width=0','--oi-min-height=0','--oi-min-area=0')}
    $args+=@($source,$temp)
    try{
        $out=& $dep.Qpdf @args 2>&1|Out-String
        if($LASTEXITCODE -ne 0){throw "qpdf failed: $out"}
        if($OverwriteMode){Move-Item $temp $source -Force;$final=$source}else{Move-Item $temp $final -Force}
        Write-IWLog "Optimized PDF '$source' -> '$final' ($Profile)"
        return $final
    }finally{if(Test-Path $temp){Remove-Item $temp -Force -ErrorAction SilentlyContinue}}
}

function Get-IWPreset {
    param([Parameter(Mandatory)][string]$Name)
    $s=Get-IWSettings
    return @($s.Presets | Where-Object {$_.Name -eq $Name})[0]
}

function Confirm-IWOverwrite {
    param([int]$Count,[string]$Mode='Batch',[string]$CurrentFile='')
    Add-Type -AssemblyName System.Windows.Forms
    if($Mode -eq 'EveryFile' -and $CurrentFile){$text="Permanently replace the original file?`r`n`r`n$CurrentFile`r`n`r`nThis cannot be undone by Image Wrangler."}
    else{$text="Permanently replace $Count original file(s)?`r`n`r`nThe originals may be resized, recompressed, converted, or deleted after successful conversion. This cannot be undone by Image Wrangler."}
    $r=[Windows.Forms.MessageBox]::Show($text,'Image Wrangler - DANGER ZONE',[Windows.Forms.MessageBoxButtons]::OKCancel,[Windows.Forms.MessageBoxIcon]::Warning)
    return ($r -eq [Windows.Forms.DialogResult]::OK)
}

function Backup-IWOriginal {
    param([Parameter(Mandatory)][string]$Path)
    $s=Get-IWSettings
    if(-not $s.DangerZone.BackupOriginals){return}
    $dir=[IO.Path]::GetDirectoryName($Path);$backup=Join-Path $dir ([string]$s.DangerZone.BackupFolderName)
    New-Item -ItemType Directory -Path $backup -Force|Out-Null
    $dest=Get-IWSafePath (Join-Path $backup ([IO.Path]::GetFileName($Path))) 'AutoRename'
    Copy-Item -LiteralPath $Path -Destination $dest
}

function Get-IWEstimatedOutputBytes {
    param([Parameter(Mandatory)][string]$Path,[Nullable[int]]$Width,[Nullable[int]]$Height,[string]$Format='jpg')
    $dep=Get-IWDependencyStatus
    if(-not $dep.ImageMagick){return $null}
    $dims=Get-IWImageDimensions $Path $dep.ImageMagick
    $ratio=1.0
    if($Width){$ratio=[math]::Min($ratio,$Width/$dims.Width)}
    if($Height){$ratio=[math]::Min($ratio,$Height/$dims.Height)}
    $ratio=[math]::Min(1.0,$ratio)
    $pixels=$dims.Width*$dims.Height*$ratio*$ratio
    $bpp=switch($Format.ToLowerInvariant()){'webp'{0.22};'heic'{0.18};'png'{0.75};default{0.30}}
    return [long]($pixels*$bpp)
}

Export-ModuleMember -Function *-IW*
