# check_env.ps1 — Layer 1: Detect and fix Node.js, disk space, network

$script:RuntimeDir = "$env:USERPROFILE\cc-runtime"

function Test-NodeInstalled {
    try {
        $v = & node --version 2>$null
        if ($LASTEXITCODE -eq 0 -and $v -match "v(\d+)") {
            $major = [int]$Matches[1]
            if ($major -ge 18) {
                Write-Log "OK" "check_env" "Node.js: found v$($v.TrimStart('v')) (>=18)"
                return $true
            } else {
                Write-Log "WARN" "check_env" "Node.js: found v$($v.TrimStart('v')) but need v18+"
                return $false
            }
        }
    } catch {
        Write-Log "INFO" "check_env" "Node.js: not found, will install portable"
    }
    return $false
}

function Test-DiskSpace {
    param([string]$Path, [long]$RequiredMB = 500)
    $drive = (Get-Item $Path).PSDrive
    $freeMB = [math]::Round($drive.Free / 1MB, 0)
    if ($freeMB -lt $RequiredMB) {
        Write-Log "ERROR" "check_env" "Disk space: only ${freeMB}MB free, need ${RequiredMB}MB"
        Write-Host "`n错误：安装空间不足。需要至少 ${RequiredMB}MB，当前仅剩 ${freeMB}MB。请清理磁盘后重试。`n" -ForegroundColor Red
        return $false
    }
    Write-Log "OK" "check_env" "Disk space: ${freeMB}MB free (>= ${RequiredMB}MB required)"
    return $true
}

function Install-NodePortable {
    param([string]$BundleDir)
    $nodeDest = "$script:RuntimeDir\nodejs"
    $bundleNodeZip = "$BundleDir\nodejs-portable.zip"

    if (Test-Path $bundleNodeZip) {
        Write-Log "INFO" "check_env" "Node.js portable: found in bundle, extracting..."
        Expand-Archive -Path $bundleNodeZip -DestinationPath $nodeDest -Force
        Write-Log "OK" "check_env" "Node.js portable: extracted to $nodeDest"
        return $true
    }

    Write-Log "INFO" "check_env" "Node.js portable: not in bundle, trying online download..."
    $best = Select-BestMirror -ComponentName "nodejs" -Version "18.20.0"
    if (-not $best) {
        Write-Log "ERROR" "check_env" "Node.js portable: no online source available"
        return $false
    }
    $tempZip = "$env:TEMP\nodejs-portable.zip"
    Write-Log "INFO" "check_env" "Node.js: downloading from $($best.Name)..."
    try {
        Invoke-WebRequest -Uri $best.Url -OutFile $tempZip -UseBasicParsing
        Expand-Archive -Path $tempZip -DestinationPath $nodeDest -Force
        Remove-Item $tempZip -Force
        Write-Log "OK" "check_env" "Node.js portable: installed to $nodeDest"
        return $true
    } catch {
        Write-Log "ERROR" "check_env" "Node.js download failed: $_"
        return $false
    }
}

function Set-NodePath {
    $nodeBin = "$script:RuntimeDir\nodejs"
    $currentUserPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if (-not $currentUserPath) { $currentUserPath = "" }
    if ($currentUserPath -notlike "*$nodeBin*") {
        $newPath = "$nodeBin;$currentUserPath"
        [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
        Write-Log "OK" "check_env" "Node.js PATH: added to HKCU\Environment"
    } else {
        Write-Log "INFO" "check_env" "Node.js PATH: already in HKCU\Environment"
    }
    $env:Path = "$nodeBin;$env:Path"
}

function Start-EnvironmentCheck {
    param([string]$BundleDir, [string]$InstallDir)

    if ($InstallDir) {
        $script:RuntimeDir = $InstallDir
    }

    Write-Log "INFO" "check_env" "=== Layer 1: Environment Check ==="

    if (-not (Test-DiskSpace -Path $env:USERPROFILE -RequiredMB 500)) {
        return $false
    }

    if (-not (Test-NodeInstalled)) {
        if (-not (Install-NodePortable -BundleDir $BundleDir)) {
            Write-Log "ERROR" "check_env" "Cannot install Node.js — all sources exhausted"
            Write-Host "`n错误：无法安装 Node.js 运行环境。请使用离线安装包。`n" -ForegroundColor Red
            return $false
        }
    }

    Set-NodePath

    try {
        $v = & node --version 2>$null
        Write-Log "OK" "check_env" "Node.js: verified ($v)"
    } catch {
        Write-Log "ERROR" "check_env" "Node.js: installed but not callable"
        return $false
    }

    Write-Log "OK" "check_env" "=== Layer 1 Complete ==="
    return $true
}
