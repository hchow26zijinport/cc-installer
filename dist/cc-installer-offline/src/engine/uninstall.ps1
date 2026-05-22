# uninstall.ps1 — Uninstall engine

function Start-Uninstall {
    Write-Host ""
    Write-Host "  即将卸载 Claude Code + CC Switch" -ForegroundColor Yellow
    Write-Host ""

    $deleteApiKey = Read-Host "  同时删除 API Key 配置？[y/N]"
    $deleteCCSwitchData = Read-Host "  同时删除 CC Switch 数据（含 Skills、历史记录）？[y/N]"

    $removeApiKey = $deleteApiKey -eq 'y' -or $deleteApiKey -eq 'Y'
    $removeCCSWData = $deleteCCSwitchData -eq 'y' -or $deleteCCSwitchData -eq 'Y'

    Write-Host ""
    Write-Host "  开始清理..." -ForegroundColor Yellow

    # 1. Remove cc-runtime directory
    $runtimeDir = "$env:USERPROFILE\cc-runtime"
    if (Test-Path $runtimeDir) {
        Remove-Item $runtimeDir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  [OK] 已删除 Node.js 运行时" -ForegroundColor Green
    }

    # 2. Remove CC Switch MSI
    $ccswPath = "${env:LocalAppData}\Programs\cc-switch"
    if (Test-Path $ccswPath) {
        $msiProduct = Get-WmiObject Win32_Product | Where-Object { $_.Name -like "*cc-switch*" }
        if ($msiProduct) {
            msiexec /x $msiProduct.IdentifyingNumber /quiet /norestart
            Write-Host "  [OK] 已卸载 CC Switch" -ForegroundColor Green
        }
    }

    # 3. Remove CC Switch data
    if ($removeCCSWData) {
        $ccswDir = "$env:USERPROFILE\.cc-switch"
        if (Test-Path $ccswDir) {
            Remove-Item $ccswDir -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "  [OK] 已删除 CC Switch 数据" -ForegroundColor Green
        }
    } else {
        Write-Host "  [SKIP] CC Switch 数据已保留" -ForegroundColor Yellow
    }

    # 4. Remove Claude Code config
    if ($removeApiKey) {
        $claudeCfg = "$env:USERPROFILE\.claude\settings.json"
        if (Test-Path $claudeCfg) {
            Remove-Item $claudeCfg -Force -ErrorAction SilentlyContinue
            Write-Host "  [OK] 已删除 API Key 配置" -ForegroundColor Green
        }
    } else {
        Write-Host "  [SKIP] API Key 配置已保留" -ForegroundColor Yellow
    }

    # 5. Remove PATH entry
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if ($userPath -and $userPath -like "*cc-runtime*") {
        $newPath = ($userPath -split ";" | Where-Object { $_ -notlike "*cc-runtime*" }) -join ";"
        [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
        Write-Host "  [OK] 已从 PATH 中移除 cc-runtime" -ForegroundColor Green
    }

    # 6. Remove DISABLE_AUTOUPDATER env var
    [Environment]::SetEnvironmentVariable("DISABLE_AUTOUPDATER", $null, "User")

    # 7. Remove desktop shortcuts
    $desktop = [Environment]::GetFolderPath("Desktop")
    @("Claude Code", "CC Switch", "检查更新") | ForEach-Object {
        $lnk = "$desktop\$_.lnk"
        if (Test-Path $lnk) {
            Remove-Item $lnk -Force
            Write-Host "  [OK] 已删除桌面快捷方式: $_" -ForegroundColor Green
        }
    }

    # 8. Remove install logs
    $logDir = "$env:APPDATA\cc-installer"
    if (Test-Path $logDir) {
        Remove-Item $logDir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  [OK] 已删除安装日志" -ForegroundColor Green
    }

    Write-Host ""
    Write-Host "  卸载完成。" -ForegroundColor Green
    Write-Host ""
}

# Auto-run if called directly (not dot-sourced)
if ($MyInvocation.InvocationName -ne '.') {
    Start-Uninstall
}
