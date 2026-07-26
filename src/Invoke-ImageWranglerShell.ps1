param(
    [Parameter(Mandatory)][string]$Verb,
    [Parameter(Mandatory)][string]$Path
)

$ErrorActionPreference='Stop'

$dataRoot=Join-Path $env:LOCALAPPDATA 'Wired West\Image Wrangler'
$queueDir=Join-Path $dataRoot 'Queue'
$logDir=Join-Path $dataRoot 'Logs'
$logFile=Join-Path $logDir 'shell-launch.log'

New-Item -ItemType Directory -Path $queueDir -Force | Out-Null
New-Item -ItemType Directory -Path $logDir -Force | Out-Null

function Log([string]$Message){
    $stamp=Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'
    Add-Content -LiteralPath $logFile -Value "$stamp  $Message" -Encoding UTF8
}

try{
    Log "CLICK verb=[$Verb] path=[$Path]"

    $safe=($Verb -replace '[^A-Za-z0-9_-]','_')
    $q=Join-Path $queueDir ($safe+'.queue')

    $mutex=New-Object Threading.Mutex(
        $false,
        ('Local\WiredWest_ImageWrangler_Append_'+$safe)
    )

    $locked=$false
    try{
        $locked=$mutex.WaitOne(5000)
        if(-not $locked){
            throw "Could not lock queue for verb '$Verb'."
        }

        Add-Content -LiteralPath $q -Value $Path -Encoding UTF8
    }
    finally{
        if($locked){$mutex.ReleaseMutex()}
        $mutex.Dispose()
    }

    $engine=Join-Path $PSScriptRoot 'ImageWrangler.ps1'
    if(-not(Test-Path -LiteralPath $engine)){
        throw "Engine missing: $engine"
    }

    $proc=Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList @(
        '-NoLogo',
        '-NoProfile',
        '-ExecutionPolicy','Bypass',
        '-File',('"'+$engine+'"'),
        '-Action','DrainQueue',
        '-Verb',('"'+$Verb+'"'),
        '-QueueFile',('"'+$q+'"')
    )

    Log "LAUNCHED pid=$($proc.Id) verb=[$Verb]"
}
catch{
    try{Log "ERROR verb=[$Verb] $($_.Exception.Message)"}catch{}
    exit 1
}
