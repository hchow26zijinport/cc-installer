# verify_install.ps1 — Layer 3: Health check + completion screen

$script:RuntimeDir = "$env:USERPROFILE\cc-runtime"
$script:HealthResults = @{}

function Test-ComponentVersion {
    param([string]$Component, [string]$Command, [string]$ExpectedPattern)
    try {
        $output = Invoke-Expression $Command 2>$null
        if ($LASTEXITCODE -eq 0 -and $output -match $ExpectedPattern) {
            $version = $Matches[1]
            Write-Log "OK" "verify" "$Component`: v$version"
            $script:HealthResults[$Component] = @{ Status = "OK"; Version = $version }
            return $true
        }
    } catch {}
    Write-Log "WARN" "verify" "$Component`: not found"
    $script:HealthResults[$Component] = @{ Status = "WARN"; Version = "N/A" }
    return $false
}

function Test-APIConnectivity {
    param([string]$Name, [string]$Url, [int]$TimeoutMs = 5000)
    try {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $response = Invoke-WebRequest -Uri $Url -Method Head -TimeoutSec ($TimeoutMs/1000) -UseBasicParsing -ErrorAction Stop
        $sw.Stop()
        $latency = [math]::Round($sw.Elapsed.TotalMilliseconds, 0)
        if ($response.StatusCode -eq 401 -or ($response.StatusCode -ge 200 -and $response.StatusCode -lt 400)) {
            Write-Log "OK" "verify" "$Name API: connected ($latency ms)"
            $script:HealthResults[$Name] = @{ Status = "OK"; Latency = $latency }
            return $true
        }
        Write-Log "WARN" "verify" "$Name API: unexpected status $($response.StatusCode)"
        $script:HealthResults[$Name] = @{ Status = "WARN"; Latency = $latency }
        return $false
    } catch {
        Write-Log "WARN" "verify" "$Name API: not reachable"
        $script:HealthResults[$Name] = @{ Status = "WARN"; Latency = $null }
        return $false
    }
}

function Get-StatusIcon {
    param([string]$Status)
    switch ($Status) {
        "OK"    { return "[OK]" }
        "WARN"  { return "[!!]" }
        "ERROR" { return "[XX]" }
        default { return "[??]" }
    }
}

function Show-CompletionScreen {
    $nodeV = if ($script:HealthResults["Node.js"].Version) { $script:HealthResults["Node.js"].Version } else { "N/A" }
    $ccV = if ($script:HealthResults["Claude Code"].Version) { $script:HealthResults["Claude Code"].Version } else { "N/A" }
    $ccsw = $script:HealthResults["CC Switch"]
    $ds = $script:HealthResults["DeepSeek"]
    $glm = $script:HealthResults["GLM"]

    Write-Host ""
    Write-Host "========================================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "   安装完成！" -ForegroundColor Green
    Write-Host ""

    Write-Host "   $(Get-StatusIcon $script:HealthResults['Node.js'].Status) Node.js $nodeV               已就绪"
    Write-Host "   $(Get-StatusIcon $script:HealthResults['Claude Code'].Status) Claude Code $ccV           已安装"

    if ($ccsw.Status -eq "OK") {
        Write-Host "   $(Get-StatusIcon $ccsw.Status) CC Switch                   已安装"
    } else {
        Write-Host "   $(Get-StatusIcon $ccsw.Status) CC Switch                   未安装（不影响基本使用）"
    }

    if ($ds.Status -eq "OK") {
        Write-Host "   $(Get-StatusIcon $ds.Status) DeepSeek API               连通正常 ($($ds.Latency)ms)"
    } else {
        Write-Host "   $(Get-StatusIcon $ds.Status) DeepSeek API               未配置（在 CC Switch 中添加即可）"
    }

    if ($glm.Status -eq "OK") {
        Write-Host "   $(Get-StatusIcon $glm.Status) GLM API                   连通正常 ($($glm.Latency)ms)"
    } else {
        Write-Host "   $(Get-StatusIcon $glm.Status) GLM API                   未配置（在 CC Switch 中添加即可）"
    }

    Write-Host ""
    Write-Host "   提示：PATH 已更新，部分终端可能需要重新打开。" -ForegroundColor Yellow
    Write-Host "         桌面快捷方式已使用绝对路径，双击即可直接使用。" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "   安装日志：$env:APPDATA\cc-installer\install.log" -ForegroundColor Gray
    Write-Host ""
    Write-Host "========================================================" -ForegroundColor Cyan
    Write-Host ""

    Write-Log "INFO" "verify" "Completion screen displayed"
}

function Start-VerifyInstall {
    Write-Log "INFO" "verify" "=== Layer 3: Health Check ==="

    Test-ComponentVersion -Component "Node.js" -Command "node --version" -ExpectedPattern "v(\d+\.\d+\.\d+)"
    Test-ComponentVersion -Component "Claude Code" -Command "claude --version" -ExpectedPattern "(\d+\.\d+\.\d+)"

    $ccswExe = "${env:LocalAppData}\Programs\cc-switch\cc-switch.exe"
    if (Test-Path $ccswExe) {
        Write-Log "OK" "verify" "CC Switch: installed"
        $script:HealthResults["CC Switch"] = @{ Status = "OK" }
    } else {
        $altPath = "${env:ProgramFiles}\cc-switch\cc-switch.exe"
        if (Test-Path $altPath) {
            Write-Log "OK" "verify" "CC Switch: installed"
            $script:HealthResults["CC Switch"] = @{ Status = "OK" }
        } else {
            Write-Log "WARN" "verify" "CC Switch: not found"
            $script:HealthResults["CC Switch"] = @{ Status = "WARN" }
        }
    }

    Test-APIConnectivity -Name "DeepSeek" -Url "https://api.deepseek.com"
    Test-APIConnectivity -Name "GLM" -Url "https://open.bigmodel.cn/api/paas/v4"

    Show-CompletionScreen
    Write-Log "OK" "verify" "=== Layer 3 Complete ==="
}
