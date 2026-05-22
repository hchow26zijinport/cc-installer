# main.ps1 — Install orchestrator
# Entry point called by 安装.bat
param(
    [string]$InstallDir = "$env:USERPROFILE\cc-runtime",
    [string]$BundleDir,
    [string]$ConfigFile,
    [switch]$Silent,
    [switch]$Verbose
)

$ErrorActionPreference = "Stop"

$ScriptRoot = $PSScriptRoot
$ProjectRoot = Resolve-Path "$ScriptRoot\..\.."
if (-not $BundleDir) {
    $BundleDir = "$ProjectRoot\bundle"
}

# Load modules
. "$ScriptRoot\..\utils\logger.ps1"
Initialize-Logger -VerboseMode:$Verbose
. "$ScriptRoot\..\mirror\speed_test.ps1"
. "$ScriptRoot\check_env.ps1"
. "$ScriptRoot\install_components.ps1"
. "$ScriptRoot\create_shortcuts.ps1"
. "$ScriptRoot\verify_install.ps1"

Write-Log "INFO" "main" "================================================"
Write-Log "INFO" "main" "CC Installer starting"
Write-Log "INFO" "main" "InstallDir: $InstallDir"
Write-Log "INFO" "main" "BundleDir: $BundleDir"
Write-Log "INFO" "main" "Silent: $Silent"
Write-Log "INFO" "main" "================================================"

# Handle silent deployment config
if ($Silent -and $ConfigFile) {
    if (-not (Test-Path $ConfigFile)) {
        Write-Log "ERROR" "main" "Config file not found: $ConfigFile"
        Write-Host "`n错误：配置文件未找到：$ConfigFile`n" -ForegroundColor Red
        exit 1
    }
    $config = Get-Content $ConfigFile -Raw | ConvertFrom-Json
    if ($config.installDir) { $InstallDir = $config.installDir }
    if ($config.apiKeyEnv) {
        $apiKey = [Environment]::GetEnvironmentVariable($config.apiKeyEnv, "User")
        if (-not $apiKey) { $apiKey = [Environment]::GetEnvironmentVariable($config.apiKeyEnv, "Machine") }
        if ($apiKey) {
            $env:ANTHROPIC_AUTH_TOKEN = $apiKey
            Write-Log "INFO" "main" "API Key loaded from env: $($config.apiKeyEnv)"
        } else {
            Write-Log "WARN" "main" "Environment variable $($config.apiKeyEnv) not found"
        }
    } elseif ($config.apiKey) {
        Write-Log "WARN" "main" "Using plaintext API Key from config (not recommended for production)"
        $env:ANTHROPIC_AUTH_TOKEN = $config.apiKey
    }
    Write-Log "INFO" "main" "Silent mode: config loaded from $ConfigFile"
}

# === Layer 1: Environment ===
$envOk = Start-EnvironmentCheck -BundleDir $BundleDir -InstallDir $InstallDir
if (-not $envOk) {
    Write-Log "ERROR" "main" "Environment check failed. Aborting."
    Write-Host "`n安装失败。请查看日志：$(Get-LogPath)`n" -ForegroundColor Red
    pause
    exit 1
}

# === Layer 2: Component Install ===
$installOk = Start-ComponentInstall -BundleDir $BundleDir -InstallDir $InstallDir
if (-not $installOk) {
    Write-Log "ERROR" "main" "Component installation failed."
    Write-Host "`n安装失败。请查看日志：$(Get-LogPath)`n" -ForegroundColor Red
    pause
    exit 1
}

# === Layer 3: Shortcuts + Verification ===
Start-CreateShortcuts
Start-VerifyInstall

Write-Log "INFO" "main" "Installation complete. Exit code 0."
exit 0
