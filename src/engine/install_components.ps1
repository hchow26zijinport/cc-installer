# install_components.ps1 — Layer 2: Install Claude Code + CC Switch

$script:RuntimeDir = "$env:USERPROFILE\cc-runtime"
$script:MaxRetries = 3

function Install-ClaudeCode {
    param([string]$BundleDir, [string]$ClaudeVersion = "latest")

    $ccDest = "$script:RuntimeDir\nodejs\node_modules\@anthropic-ai\claude-code"
    $bundleTgz = "$BundleDir\claude-code.tgz"

    if (Test-Path $bundleTgz) {
        Write-Log "INFO" "install_cc" "Claude Code: found in bundle, installing offline..."
        $tempDir = "$env:TEMP\cc-extract"
        Remove-Item $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
        & tar -xzf $bundleTgz -C $tempDir 2>$null
        # npm pack creates a package/ directory; move contents to node_modules
        $extractedPkg = Get-ChildItem $tempDir -Directory | Select-Object -First 1
        if ($extractedPkg) {
            $pkgJsonPath = Join-Path $extractedPkg.FullName "package.json"
            if (Test-Path $pkgJsonPath) {
                $pkgJson = Get-Content $pkgJsonPath -Raw | ConvertFrom-Json
                $version = $pkgJson.version
                New-Item -ItemType Directory -Path (Split-Path $ccDest -Parent) -Force | Out-Null
                Copy-Item -Path "$($extractedPkg.FullName)\*" -Destination $ccDest -Recurse -Force
                Write-Log "OK" "install_cc" "Claude Code: v$version installed from bundle"
                Remove-Item $tempDir -Recurse -Force
                return @{ Success = $true; Version = $version }
            }
        }
        Remove-Item $tempDir -Recurse -Force
        Write-Log "WARN" "install_cc" "Claude Code: bundle extraction failed, falling back to online"
    }

    Write-Log "INFO" "install_cc" "Claude Code: not in bundle, trying online install..."
    $best = Select-BestMirror -ComponentName "claude-code"
    if (-not $best) {
        Write-Log "ERROR" "install_cc" "Claude Code: all sources exhausted"
        return @{ Success = $false }
    }

    $npmPrefix = "--prefix=$script:RuntimeDir\nodejs"
    for ($i = 1; $i -le $script:MaxRetries; $i++) {
        Write-Log "INFO" "install_cc" "npm install attempt $i via $($best.Name)..."
        $npmArgs = @("install", "-g", "@anthropic-ai/claude-code", $npmPrefix, "--no-audit", "--no-fund")
        if ($best.Name -match "npmmirror") {
            $npmArgs += "--registry=https://registry.npmmirror.com"
        }
        $result = & npm $npmArgs 2>&1
        if ($LASTEXITCODE -eq 0) {
            try {
                $v = & node -e "console.log(require('$ccDest/package.json').version)" 2>$null
            } catch {
                $v = (Get-Content "$ccDest\package.json" -Raw | ConvertFrom-Json).version
            }
            Write-Log "OK" "install_cc" "Claude Code: v$v installed (source=$($best.Name))"
            return @{ Success = $true; Version = $v }
        }
        if ($i -lt $script:MaxRetries) {
            $wait = [math]::Pow(2, $i)
            Write-Log "WARN" "install_cc" "npm failed, retrying in ${wait}s..."
            Start-Sleep -Seconds $wait
        }
    }
    Write-Log "ERROR" "install_cc" "Claude Code: npm install failed after $script:MaxRetries attempts"
    return @{ Success = $false }
}

function Install-CCSwitch {
    param([string]$BundleDir, [string]$Version = "3.13.0")

    $bundleMsi = "$BundleDir\cc-switch.msi"

    if (Test-Path $bundleMsi) {
        Write-Log "INFO" "install_ccsw" "CC Switch: found in bundle, installing offline..."
        $result = Start-Process msiexec -ArgumentList "/i `"$bundleMsi`" /quiet /norestart" -Wait -NoNewWindow -PassThru
        if ($result.ExitCode -eq 0 -or $result.ExitCode -eq 3010) {
            Write-Log "OK" "install_ccsw" "CC Switch: installed from bundle"
            return $true
        }
        Write-Log "ERROR" "install_ccsw" "CC Switch: msiexec failed with exit code $($result.ExitCode)"
        return $false
    }

    Write-Log "INFO" "install_ccsw" "CC Switch: not in bundle, trying online download..."
    $best = Select-BestMirror -ComponentName "cc-switch" -Version $Version
    if (-not $best) {
        Write-Log "ERROR" "install_ccsw" "CC Switch: all sources exhausted"
        return $false
    }
    $tempMsi = "$env:TEMP\cc-switch.msi"
    try {
        Invoke-WebRequest -Uri $best.Url -OutFile $tempMsi -UseBasicParsing
        $result = Start-Process msiexec -ArgumentList "/i `"$tempMsi`" /quiet /norestart" -Wait -NoNewWindow -PassThru
        Remove-Item $tempMsi -Force -ErrorAction SilentlyContinue
        if ($result.ExitCode -eq 0 -or $result.ExitCode -eq 3010) {
            Write-Log "OK" "install_ccsw" "CC Switch: installed (source=$($best.Name))"
            return $true
        }
        Write-Log "ERROR" "install_ccsw" "CC Switch: installation failed"
        return $false
    } catch {
        Write-Log "ERROR" "install_ccsw" "CC Switch download failed: $_"
        return $false
    }
}

function Set-ClaudeEnvVars {
    [Environment]::SetEnvironmentVariable("DISABLE_AUTOUPDATER", "1", "User")
    Write-Log "INFO" "install_cc" "Set DISABLE_AUTOUPDATER=1 (disable built-in auto-update)"
}

function Start-ComponentInstall {
    param([string]$BundleDir, [string]$InstallDir)

    if ($InstallDir) {
        $script:RuntimeDir = $InstallDir
    }

    Write-Log "INFO" "install_cc" "=== Layer 2: Component Install ==="

    $ccResult = Install-ClaudeCode -BundleDir $BundleDir
    if (-not $ccResult.Success) {
        Write-Log "ERROR" "install_cc" "Claude Code installation failed"
        return $false
    }

    $ccswResult = Install-CCSwitch -BundleDir $BundleDir
    if (-not $ccswResult) {
        Write-Log "WARN" "install_ccsw" "CC Switch installation failed — Claude Code is still usable"
    }

    Set-ClaudeEnvVars

    Write-Log "OK" "install_cc" "=== Layer 2 Complete ==="
    return $true
}
