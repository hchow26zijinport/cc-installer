# fetch_deps.ps1 — Download and package all dependencies for offline bundle
param(
    [string]$ClaudeCodeVersion = "latest",
    [string]$CCSwitchVersion = "3.13.0",
    [string]$NodeVersion = "18.20.0"
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Resolve-Path "$PSScriptRoot\.."
$BundleDir = "$ProjectRoot\bundle"
New-Item -ItemType Directory -Path $BundleDir -Force | Out-Null

Write-Host "=== Fetching dependencies for offline bundle ==="

# 1. Node.js portable
Write-Host "[1/3] Downloading Node.js v$NodeVersion portable..."
$nodeUrl = "https://mirrors.aliyun.com/nodejs-release/v$NodeVersion/node-v$NodeVersion-win-x64.zip"
$nodeZip = "$BundleDir\nodejs-portable.zip"
Invoke-WebRequest -Uri $nodeUrl -OutFile $nodeZip -UseBasicParsing
$nodeHash = (Get-FileHash $nodeZip -Algorithm SHA256).Hash
Write-Host "  Node.js: SHA256=$nodeHash"

# 2. Claude Code (npm pack)
Write-Host "[2/3] Packaging Claude Code..."
$tempDir = "$env:TEMP\cc-pack"
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
Push-Location $tempDir
npm pack @anthropic-ai/claude-code 2>&1 | Out-Null
$tgzFile = Get-ChildItem "*.tgz" | Select-Object -First 1
Copy-Item $tgzFile.FullName "$BundleDir\claude-code.tgz" -Force
Pop-Location
Remove-Item $tempDir -Recurse -Force
$ccHash = (Get-FileHash "$BundleDir\claude-code.tgz" -Algorithm SHA256).Hash
Write-Host "  Claude Code: SHA256=$ccHash"

# 3. CC Switch MSI (placeholder)
Write-Host "[3/3] CC Switch MSI: must be downloaded manually from GitHub Release"
Write-Host "  URL: https://github.com/farion1231/cc-switch/releases"
Write-Host "  Place at: $BundleDir\cc-switch.msi"
if (Test-Path "$BundleDir\cc-switch.msi") {
    $ccswHash = (Get-FileHash "$BundleDir\cc-switch.msi" -Algorithm SHA256).Hash
    Write-Host "  CC Switch: SHA256=$ccswHash"
}

Write-Host ""
Write-Host "=== Next: run build_offline.bat to create the distribution package ==="
