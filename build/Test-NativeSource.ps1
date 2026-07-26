param(
    [Parameter(Mandatory)][string]$Source
)

$ErrorActionPreference='Stop'

if(-not(Test-Path -LiteralPath $Source)){
    throw "Native source not found: $Source"
}

$text=Get-Content -LiteralPath $Source -Raw

$required=@(
    'class ImageWranglerMenu : public IShellExtInit, public IContextMenu',
    'void LaunchSettings()',
    'void LaunchVerb(const std::wstring& verb)',
    'IFACEMETHODIMP QueryContextMenu',
    'IFACEMETHODIMP InvokeCommand',
    'IFACEMETHODIMP GetCommandString',
    'STDAPI DllCanUnloadNow(void)',
    'STDAPI DllGetClassObject'
)

foreach($needle in $required){
    if(-not $text.Contains($needle)){
        throw "Native source preflight failed. Missing: $needle"
    }
}

if($text.Contains('Invoke-ImageWranglerShell.vbs')){
    throw 'Native source still references nonexistent Invoke-ImageWranglerShell.vbs.'
}

if($text.Contains('L"\src\')){
    throw 'Native source contains an invalid unescaped Windows script path (L"\src\...).'
}

if(-not $text.Contains('L"\\src\\ImageWrangler.ps1"')){
    throw 'Native Settings PowerShell path is not correctly escaped.'
}

if(-not $text.Contains('L"\\src\\Invoke-ImageWranglerShell.ps1"')){
    throw 'Native conversion PowerShell path is not correctly escaped.'
}

# Lightweight brace-balance parser that ignores strings, character literals,
# // comments and /* */ comments.
$depth=0
$state='code'
$escape=$false
for($i=0; $i -lt $text.Length; $i++){
    $c=$text[$i]
    $n=if($i+1 -lt $text.Length){$text[$i+1]}else{[char]0}

    switch($state){
        'linecomment' {
            if($c -eq "`n"){$state='code'}
            continue
        }
        'blockcomment' {
            if($c -eq '*' -and $n -eq '/'){
                $state='code'
                $i++
            }
            continue
        }
        'string' {
            if($escape){$escape=$false;continue}
            if($c -eq '\'){$escape=$true;continue}
            if($c -eq '"'){$state='code'}
            continue
        }
        'char' {
            if($escape){$escape=$false;continue}
            if($c -eq '\'){$escape=$true;continue}
            if($c -eq "'"){$state='code'}
            continue
        }
    }

    if($c -eq '/' -and $n -eq '/'){
        $state='linecomment';$i++;continue
    }
    if($c -eq '/' -and $n -eq '*'){
        $state='blockcomment';$i++;continue
    }
    if($c -eq '"'){$state='string';continue}
    if($c -eq "'"){$state='char';continue}

    if($c -eq '{'){$depth++}
    elseif($c -eq '}'){
        $depth--
        if($depth -lt 0){
            throw "Native source preflight failed: extra closing brace near character $i."
        }
    }
}

if($depth -ne 0){
    throw "Native source preflight failed: brace balance is $depth instead of 0."
}

# Specifically ensure PdfOnly still appears inside ImageWranglerMenu before public:.
$classStart=$text.IndexOf('class ImageWranglerMenu')
$pdf=$text.IndexOf('bool PdfOnly() const', $classStart)
$public=$text.IndexOf('public:', $classStart)
if($classStart -lt 0 -or $pdf -lt 0 -or $public -lt 0 -or $pdf -gt $public){
    throw 'Native source preflight failed: ImageWranglerMenu class structure is malformed.'
}

Write-Host 'Native C++ source preflight passed.' -ForegroundColor Green
