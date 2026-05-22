# update_checker.ps1 — Check for updates via Gitee manifest
param([string]$ProjectRoot = "$PSScriptRoot\..\..")

. "$PSScriptRoot\..\utils\logger.ps1"
Initialize-Logger -LogPath "$env:APPDATA\cc-installer\update_001.log"
. "$PSScriptRoot\..\mirror\speed_test.ps1"

$script:InstallerDir = $ProjectRoot
$script:LogDir = "$env:APPDATA\cc-installer"

# Rotate update logs (keep 5)
for ($i = 5; $i -ge 1; $i--) {
    $current = "$script:LogDir\update_$($i.ToString('000')).log"
    if ($i -eq 5) {
        Remove-Item $current -Force -ErrorAction SilentlyContinue
    } else {
        $next = "$script:LogDir\update_$(($i+1).ToString('000')).log"
        if (Test-Path $current) {
            Move-Item $current $next -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-LocalVersions {
    $manifestPath = "$script:InstallerDir\bundle\manifest.json"
    if (-not (Test-Path $manifestPath)) {
        Write-Log "WARN" "update" "No local manifest found"
        return $null
    }
    return Get-Content $manifestPath -Raw | ConvertFrom-Json
}

function Get-RemoteManifest {
    $best = Select-BestMirror -ComponentName "installer-manifest"
    if (-not $best) {
        Write-Log "ERROR" "update" "Cannot reach update server"
        return $null
    }
    try {
        $json = Invoke-RestMethod -Uri $best.Url -TimeoutSec 10
        Write-Log "OK" "update" "Remote manifest fetched from $($best.Name)"
        return $json
    } catch {
        Write-Log "ERROR" "update" "Failed to fetch remote manifest: $_"
        return $null
    }
}

function Compare-Versions {
    param($Local, $Remote)
    if (-not $Local) { return -1 }
    if (-not $Remote) { return 1 }
    $lParts = ($Local -split '\.') | ForEach-Object { try { [int]$_ } catch { 0 } }
    $rParts = ($Remote -split '\.') | ForEach-Object { try { [int]$_ } catch { 0 } }
    for ($i = 0; $i -lt [Math]::Max($lParts.Count, $rParts.Count); $i++) {
        $l = if ($i -lt $lParts.Count) { $lParts[$i] } else { 0 }
        $r = if ($i -lt $rParts.Count) { $rParts[$i] } else { 0 }
        if ($l -lt $r) { return -1 }
        if ($l -gt $r) { return 1 }
    }
    return 0
}

function Test-Compatibility {
    param($LocalVersion, $MinRequired, $MaxAllowed)
    if ($MinRequired) {
        $minClean = $MinRequired -replace "[^.0-9]", ""
        if ((Compare-Versions -Local $LocalVersion -Remote $minClean) -lt 0) {
            return $false
        }
    }
    if ($MaxAllowed) {
        if ($MaxAllowed -match "^(\d+)\.x$") {
            $maxVer = "$([int]$Matches[1] + 1).0.0"
            if ((Compare-Versions -Local $LocalVersion -Remote $maxVer) -ge 0) {
                return $false
            }
        }
    }
    return $true
}

function Show-UpdateStatus {
    param($Local, $Remote)

    Write-Host ""
    Write-Host "========================================"
    Write-Host "  检查更新"
    Write-Host "========================================"
    Write-Host ""

    if (-not $Remote) {
        Write-Host "  无法连接到更新服务器。" -ForegroundColor Red
        Write-Host "  请检查网络连接后重试。" -ForegroundColor Yellow
        Write-Host ""
        Write-Host "  离线包下载地址："
        Write-Host "  https://gitee.com/{repo}/releases" -ForegroundColor White
        Write-Host ""
        return
    }

    $syncTime = if ($Remote.last_sync_at) { $Remote.last_sync_at } else { "unknown" }
    Write-Host "  上次同步时间：$syncTime"
    Write-Host ""

    # Claude Code
    $localCC = if ($Local.components.'claude-code'.version) { $Local.components.'claude-code'.version } else { "unknown" }
    $remoteCC = if ($Remote.components.'claude-code'.version) { $Remote.components.'claude-code'.version } else { "unknown" }
    $ccCmp = Compare-Versions -Local $localCC -Remote $remoteCC
    if ($ccCmp -lt 0) {
        Write-Host "  Claude Code:  v$localCC -> v$remoteCC [可更新]" -ForegroundColor Yellow
    } else {
        Write-Host "  Claude Code:  v$localCC [已是最新]" -ForegroundColor Green
    }

    # CC Switch
    $localSW = if ($Local.components.'cc-switch'.version) { $Local.components.'cc-switch'.version } else { "unknown" }
    $remoteSW = if ($Remote.components.'cc-switch'.version) { $Remote.components.'cc-switch'.version } else { "unknown" }
    $swCmp = Compare-Versions -Local $localSW -Remote $remoteSW
    if ($swCmp -lt 0) {
        Write-Host "  CC Switch:    v$localSW -> v$remoteSW [可更新]" -ForegroundColor Yellow
    } else {
        Write-Host "  CC Switch:    v$localSW [已是最新]" -ForegroundColor Green
    }

    Write-Host ""

    if ($ccCmp -lt 0 -or $swCmp -lt 0) {
        Write-Host "  发现有可用更新。请重新运行安装包获取最新版本。" -ForegroundColor Yellow
        Write-Host "  下载地址：https://gitee.com/{repo}/releases" -ForegroundColor White
    } else {
        Write-Host "  所有组件已是最新版本。" -ForegroundColor Green
    }
    Write-Host ""
}

# Main
$local = Get-LocalVersions
$remote = Get-RemoteManifest
Show-UpdateStatus -Local $local -Remote $remote
