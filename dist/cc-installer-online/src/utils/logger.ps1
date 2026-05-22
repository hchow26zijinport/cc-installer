# logger.ps1 — Structured installation logger
# Format: [YYYY-MM-DD HH:MM:SS] [LEVEL] [MODULE] message

$script:LogDir = "$env:APPDATA\cc-installer"
$script:LogFile = "$script:LogDir\install.log"
$script:Verbose = $false

function Initialize-Logger {
    param([string]$LogPath, [switch]$VerboseMode)
    if ($LogPath) {
        $resolved = Resolve-Path $LogPath -ErrorAction SilentlyContinue
        if ($resolved) { $script:LogFile = $resolved.Path } else { $script:LogFile = $LogPath }
        $script:LogDir = Split-Path $script:LogFile -Parent
        if (-not $script:LogDir) {
            $script:LogDir = Get-Location
        }
    }
    if (-not (Test-Path $script:LogDir)) {
        New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
    }
    $script:Verbose = $VerboseMode
    "" | Out-File -FilePath $script:LogFile -Encoding UTF8
    Write-Log "INFO" "logger" "Logger initialized: $script:LogFile"
}

function Write-Log {
    param([string]$Level, [string]$Module, [string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $entry = "[$timestamp] [$Level] [$Module] $Message"
    Add-Content -Path $script:LogFile -Value $entry -Encoding UTF8
    switch ($Level) {
        "ERROR" { Write-Host $entry -ForegroundColor Red }
        "WARN"  { Write-Host $entry -ForegroundColor Yellow }
        "OK"    { Write-Host $entry -ForegroundColor Green }
        "DEBUG" { if ($script:Verbose) { Write-Host $entry -ForegroundColor Gray } }
        default { Write-Host $entry -ForegroundColor White }
    }
}

function Get-LogPath {
    return $script:LogFile
}
