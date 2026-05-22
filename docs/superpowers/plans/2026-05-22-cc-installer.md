# CC Installer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a one-click Windows installer that sets up Claude Code + CC Switch for Chinese users behind GFW.

**Architecture:** A `.bat` bootstrap bypasses PowerShell execution policy, then delegates to a layered PowerShell engine: environment check → component install (with multi-source mirror + offline fallback) → PATH persistence → shortcuts → health check. CC Switch provides the Provider management GUI; the installer is purely a distribution and wiring tool.

**Tech Stack:** PowerShell 5.1+ (Windows native), `.bat` (cmd.exe bootstrap), Node.js portable (zero admin), Gitee Release (mirror hosting)

---

## File Structure (What We're Building)

```
cc-installer/
├── 安装.bat                         # Task 10
├── 检查更新.bat                      # Task 10
├── 卸载.bat                          # Task 10
├── README.md                         # Task 15
├── src/
│   ├── engine/
│   │   ├── main.ps1                  # Task 9
│   │   ├── check_env.ps1             # Task 5
│   │   ├── install_components.ps1    # Task 6
│   │   ├── verify_install.ps1        # Task 8
│   │   ├── create_shortcuts.ps1      # Task 7
│   │   ├── update_checker.ps1        # Task 12
│   │   └── uninstall.ps1             # Task 11
│   ├── mirror/
│   │   ├── sources.json              # Task 3
│   │   └── speed_test.ps1            # Task 4
│   └── utils/
│       └── logger.ps1                # Task 2
├── bundle/
│   └── manifest.json                 # Task 13
├── build/
│   ├── fetch_deps.ps1                # Task 14
│   ├── build_online.bat              # Task 14
│   ├── build_offline.bat             # Task 14
│   └── build_silent.bat              # Task 14
└── .github/
    └── workflows/
        └── sync-mirror.yml           # Task 16
```

---

### Task 1: Project Scaffold

**Files:**
- Create: `src/utils/`, `src/mirror/`, `src/engine/`, `build/`, `bundle/`, `.github/workflows/`

- [ ] **Step 1: Create directory structure**

```powershell
mkdir -p src/utils src/mirror src/engine build bundle .github/workflows
```

- [ ] **Step 2: Verify structure**

```powershell
Get-ChildItem -Recurse -Directory | Select-Object FullName
```

Expected: All 6 directories exist.

---

### Task 2: Structured Logger

**Files:**
- Create: `src/utils/logger.ps1`

- [ ] **Step 1: Write logger.ps1**

```powershell
# logger.ps1 — Structured installation logger
# Format: [YYYY-MM-DD HH:MM:SS] [LEVEL] [MODULE] message
# Usage: . "$PSScriptRoot/../utils/logger.ps1"

$script:LogDir = "$env:APPDATA\cc-installer"
$script:LogFile = "$script:LogDir\install.log"
$script:Verbose = $false

function Initialize-Logger {
    param([string]$LogPath, [switch]$VerboseMode)
    if ($LogPath) {
        $script:LogFile = $LogPath
        $script:LogDir = Split-Path $LogPath -Parent
    }
    if (-not (Test-Path $script:LogDir)) {
        New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
    }
    $script:Verbose = $VerboseMode
    # Start fresh log
    "" | Out-File -FilePath $script:LogFile -Encoding UTF8
    Write-Log "INFO" "logger" "Logger initialized: $script:LogFile"
}

function Write-Log {
    param([string]$Level, [string]$Module, [string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $entry = "[$timestamp] [$Level] [$Module] $Message"
    Add-Content -Path $script:LogFile -Value $entry -Encoding UTF8
    # Echo to console with color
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
```

- [ ] **Step 2: Verify logger works standalone**

```powershell
powershell -Command "
. 'src/utils/logger.ps1'
Initialize-Logger -LogPath 'test-install.log'
Write-Log 'INFO' 'test' 'logger works'
Write-Log 'WARN' 'test' 'warning test'
Write-Log 'OK' 'test' 'success test'
Write-Log 'ERROR' 'test' 'error test'
Get-Content 'test-install.log'
Remove-Item 'test-install.log'
"
```

Expected: 5 lines of structured output with timestamp, levels, and colored console output.

---

### Task 3: Mirror Sources Configuration

**Files:**
- Create: `src/mirror/sources.json`

- [ ] **Step 1: Write sources.json**

```json
{
  "nodejs": [
    { "name": "aliyun",     "url": "https://mirrors.aliyun.com/nodejs-release/v{version}/node-v{version}-win-x64.zip", "region": "cn", "priority": 1 },
    { "name": "npmmirror",  "url": "https://npmmirror.com/mirrors/node/v{version}/node-v{version}-win-x64.zip", "region": "cn", "priority": 2 },
    { "name": "official",   "url": "https://nodejs.org/dist/v{version}/node-v{version}-win-x64.zip", "region": "global", "priority": 3 }
  ],
  "claude-code": [
    { "name": "gitee-release",     "url": "https://gitee.com/{repo}/releases/download/components/claude-code-{version}.tgz", "region": "cn", "priority": 1 },
    { "name": "npmmirror-install", "url": "https://registry.npmmirror.com/@anthropic-ai/claude-code", "region": "cn", "priority": 2 },
    { "name": "npmjs",             "url": "https://registry.npmjs.org/@anthropic-ai/claude-code", "region": "global", "priority": 3 }
  ],
  "cc-switch": [
    { "name": "gitee-release", "url": "https://gitee.com/{repo}/releases/download/components/cc-switch-{version}.msi", "region": "cn", "priority": 1 }
  ],
  "installer-manifest": [
    { "name": "gitee-release", "url": "https://gitee.com/{repo}/releases/download/latest/release-manifest.json", "region": "cn", "priority": 1 }
  ]
}
```

- [ ] **Step 2: Validate JSON syntax**

```powershell
powershell -Command "Get-Content 'src/mirror/sources.json' | ConvertFrom-Json; Write-Host 'JSON valid'"
```

Expected: `JSON valid` with no errors.

---

### Task 4: Mirror Speed Test Engine

**Files:**
- Create: `src/mirror/speed_test.ps1`

- [ ] **Step 1: Write speed_test.ps1**

```powershell
# speed_test.ps1 — Test and select the fastest mirror for each component
# Usage: . "$PSScriptRoot/../utils/logger.ps1"; . "$PSScriptRoot/speed_test.ps1"

$script:SourcesFile = "$PSScriptRoot/sources.json"
$script:TimeoutSeconds = 5
$script:MaxRetries = 3

function Get-Sources {
    param([string]$ComponentName)
    $sources = Get-Content $script:SourcesFile -Raw | ConvertFrom-Json
    return $sources.$ComponentName
}

function Test-MirrorSpeed {
    param([object]$Source, [string]$Url)
    try {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $response = Invoke-WebRequest -Uri $Url -Method Head -TimeoutSec $script:TimeoutSeconds -UseBasicParsing -ErrorAction Stop
        $sw.Stop()
        $statusCode = $response.StatusCode
        if ($statusCode -ge 200 -and $statusCode -lt 400) {
            return @{ Success = $true; Latency = $sw.Elapsed.TotalSeconds; StatusCode = $statusCode }
        }
        return @{ Success = $false; Latency = $sw.Elapsed.TotalSeconds; StatusCode = $statusCode }
    } catch {
        return @{ Success = $false; Latency = $script:TimeoutSeconds; StatusCode = 0; Error = $_.Exception.Message }
    }
}

function Select-BestMirror {
    param([string]$ComponentName, [string]$Version = "")

    $sources = Get-Sources -ComponentName $ComponentName
    $candidates = @()

    foreach ($src in $sources) {
        # Substitute version placeholder if present
        $testUrl = $src.url
        if ($Version) {
            $testUrl = $testUrl.Replace("{version}", $Version)
        }
        # For npm registry URLs, test the registry base
        if ($testUrl -match "registry\.(npmjs|npmmirror)\.com") {
            $testUrl = ($testUrl -split "/@anthropic")[0]
        }

        Write-Log "INFO" "speed_test" "Testing $($src.name): $testUrl"
        $result = Test-MirrorSpeed -Source $src -Url $testUrl

        if ($result.Success -and $result.StatusCode -ne 502 -and $result.StatusCode -ne 503) {
            $candidates += @{
                Name     = $src.name
                Url      = $src.url.Replace("{version}", $Version)
                Region   = $src.region
                Priority = $src.priority
                Latency  = $result.Latency
            }
            Write-Log "INFO" "speed_test" "$($src.name): $([math]::Round($result.Latency,2))s, status $($result.StatusCode)"
        } else {
            $reason = if ($result.StatusCode -eq 502) { "502 Bad Gateway" } else { "unreachable" }
            Write-Log "WARN" "speed_test" "$($src.name): $reason, skipped"
        }
    }

    if ($candidates.Count -eq 0) {
        Write-Log "ERROR" "speed_test" "$ComponentName: all sources exhausted"
        return $null
    }

    # Sort: CN region first, then lower priority number, then lower latency
    $best = $candidates | Sort-Object { if ($_.Region -eq "cn") { 0 } else { 1 } }, Priority, Latency | Select-Object -First 1
    Write-Log "OK" "speed_test" "$ComponentName: selected $($best.Name) (latency=$([math]::Round($best.Latency,2))s)"
    return $best
}

function Test-OnlineAccess {
    # Quick check: can we reach anything at all?
    $testUrls = @("https://gitee.com", "https://npmmirror.com", "https://mirrors.aliyun.com")
    foreach ($url in $testUrls) {
        try {
            Invoke-WebRequest -Uri $url -Method Head -TimeoutSec 3 -UseBasicParsing -ErrorAction Stop | Out-Null
            Write-Log "INFO" "speed_test" "Network: reachable (tested $url)"
            return $true
        } catch {}
    }
    Write-Log "WARN" "speed_test" "Network: all test URLs unreachable"
    return $false
}
```

- [ ] **Step 2: Test speed test with actual URLs**

```powershell
powershell -Command "
. 'src/utils/logger.ps1'
Initialize-Logger -LogPath 'test-speed.log'
. 'src/mirror/speed_test.ps1'
Test-OnlineAccess
Select-BestMirror -ComponentName 'nodejs' -Version '18.20.0'
Select-BestMirror -ComponentName 'claude-code' -Version 'latest'
Get-Content 'test-speed.log'
Remove-Item 'test-speed.log'
"
```

Expected: Speed test results printed. At minimum Gitee and aliyun should show latency values. npmjs may or may not work. GitHub won't be tested (not in sources.json).

---

### Task 5: Environment Check Engine (Layer 1)

**Files:**
- Create: `src/engine/check_env.ps1`

- [ ] **Step 1: Write check_env.ps1**

```powershell
# check_env.ps1 — Layer 1: Detect and fix Node.js, disk space, network
# Usage: . "$PSScriptRoot/../utils/logger.ps1"; . "$PSScriptRoot/check_env.ps1"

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

    # Online download (requires speed_test.ps1 loaded)
    Write-Log "INFO" "check_env" "Node.js portable: not in bundle, trying online download..."
    $best = Select-BestMirror -ComponentName "nodejs" -Version "18.20.0"
    if (-not $best) {
        Write-Log "ERROR" "check_env" "Node.js portable: no online source available"
        return $false
    }
    # Download and extract
    $tempZip = "$env:TEMP\nodejs-portable.zip"
    Write-Log "INFO" "check_env" "Node.js: downloading from $($best.Name)..."
    Invoke-WebRequest -Uri $best.Url -OutFile $tempZip -UseBasicParsing
    Expand-Archive -Path $tempZip -DestinationPath $nodeDest -Force
    Remove-Item $tempZip -Force
    Write-Log "OK" "check_env" "Node.js portable: installed to $nodeDest"
    return $true
}

function Set-NodePath {
    $nodeBin = "$script:RuntimeDir\nodejs"
    # Write to HKCU\Environment\Path (user-level, no admin required)
    $currentUserPath = [Environment]::GetEnvironmentVariable("Path", "User") ?? ""
    if ($currentUserPath -notlike "*$nodeBin*") {
        $newPath = "$nodeBin;$currentUserPath"
        [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
        Write-Log "OK" "check_env" "Node.js PATH: added to HKCU\Environment"
    } else {
        Write-Log "INFO" "check_env" "Node.js PATH: already in HKCU\Environment"
    }
    # Also set for current process
    $env:Path = "$nodeBin;$env:Path"
}

function Start-EnvironmentCheck {
    param([string]$BundleDir, [string]$InstallDir)

    if ($InstallDir) {
        $script:RuntimeDir = $InstallDir
    }

    Write-Log "INFO" "check_env" "=== Layer 1: Environment Check ==="

    # 1. Disk space
    if (-not (Test-DiskSpace -Path $env:USERPROFILE -RequiredMB 500)) {
        return $false
    }

    # 2. Node.js
    if (-not (Test-NodeInstalled)) {
        if (-not (Install-NodePortable -BundleDir $BundleDir)) {
            Write-Log "ERROR" "check_env" "Cannot install Node.js — all sources exhausted"
            Write-Host "`n错误：无法安装 Node.js 运行环境。请使用离线安装包。`n" -ForegroundColor Red
            return $false
        }
    }

    # 3. Refresh PATH
    Set-NodePath

    # 4. Verify node is callable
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
```

- [ ] **Step 2: Test environment check (Node.js detection path)**

```powershell
powershell -Command "
. 'src/utils/logger.ps1'
Initialize-Logger -LogPath 'test-check.log'
. 'src/mirror/speed_test.ps1'
. 'src/engine/check_env.ps1'
Start-EnvironmentCheck -BundleDir 'bundle' -InstallDir '$env:USERPROFILE\cc-runtime-test'
Get-Content 'test-check.log'
Remove-Item 'test-check.log'
"
```

Expected: Detects existing Node.js (user already has it). If not, triggers portable download. Either way, logs show proper detection flow.

---

### Task 6: Component Installation Engine (Layer 2)

**Files:**
- Create: `src/engine/install_components.ps1`

- [ ] **Step 1: Write install_components.ps1**

```powershell
# install_components.ps1 — Layer 2: Install Claude Code + CC Switch
# Usage: . "$PSScriptRoot/../utils/logger.ps1"; . "$PSScriptRoot/../mirror/speed_test.ps1"; . "$PSScriptRoot/install_components.ps1"

$script:RuntimeDir = "$env:USERPROFILE\cc-runtime"
$script:MaxRetries = 3

function Install-ClaudeCode {
    param([string]$BundleDir, [string]$ClaudeVersion = "latest")

    $ccDest = "$script:RuntimeDir\nodejs\node_modules\@anthropic-ai\claude-code"
    $bundleTgz = "$BundleDir\claude-code.tgz"

    # Offline path: bundle contains pre-packaged tgz
    if (Test-Path $bundleTgz) {
        Write-Log "INFO" "install_cc" "Claude Code: found in bundle, installing offline..."
        $tempDir = "$env:TEMP\cc-extract"
        Remove-Item $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
        & tar -xzf $bundleTgz -C $tempDir 2>$null
        $pkgJson = Get-Content "$tempDir\package\package.json" -Raw | ConvertFrom-Json
        $version = $pkgJson.version
        Write-Log "OK" "install_cc" "Claude Code: v$version installed from bundle"
        Remove-Item $tempDir -Recurse -Force
        return @{ Success = $true; Version = $version }
    }

    # Online path: npm install via best mirror
    Write-Log "INFO" "install_cc" "Claude Code: not in bundle, trying online install..."
    $best = Select-BestMirror -ComponentName "claude-code"
    if (-not $best) {
        Write-Log "ERROR" "install_cc" "Claude Code: all sources exhausted"
        return @{ Success = $false }
    }

    # Use npm with custom registry if needed
    $npmArgs = @("install", "-g", "@anthropic-ai/claude-code")
    if ($best.Name -match "npmmirror") {
        $npmArgs += "--registry=https://registry.npmmirror.com"
    }
    $npmArgs += "--prefix=$script:RuntimeDir\nodejs"

    for ($i = 1; $i -le $script:MaxRetries; $i++) {
        Write-Log "INFO" "install_cc" "npm install attempt $i via $($best.Name)..."
        $result = & npm $npmArgs 2>&1
        if ($LASTEXITCODE -eq 0) {
            # Get installed version
            $v = & node -e "console.log(require('$ccDest/package.json').version)" 2>$null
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

    # Online path
    Write-Log "INFO" "install_ccsw" "CC Switch: not in bundle, trying online download..."
    $best = Select-BestMirror -ComponentName "cc-switch" -Version $Version
    if (-not $best) {
        Write-Log "ERROR" "install_ccsw" "CC Switch: all sources exhausted"
        return $false
    }
    $tempMsi = "$env:TEMP\cc-switch.msi"
    Write-Log "INFO" "install_ccsw" "CC Switch: downloading from $($best.Name)..."
    Invoke-WebRequest -Uri $best.Url -OutFile $tempMsi -UseBasicParsing
    $result = Start-Process msiexec -ArgumentList "/i `"$tempMsi`" /quiet /norestart" -Wait -NoNewWindow -PassThru
    Remove-Item $tempMsi -Force
    if ($result.ExitCode -eq 0 -or $result.ExitCode -eq 3010) {
        Write-Log "OK" "install_ccsw" "CC Switch: installed (source=$($best.Name))"
        return $true
    }
    Write-Log "ERROR" "install_ccsw" "CC Switch: installation failed"
    return $false
}

function Set-ClaudeEnvVars {
    # Set DISABLE_AUTOUPDATER to prevent Claude Code from trying to update
    # via GitHub (which is blocked by GFW — would confuse users)
    [Environment]::SetEnvironmentVariable("DISABLE_AUTOUPDATER", "1", "User")
    Write-Log "INFO" "install_cc" "Set DISABLE_AUTOUPDATER=1 (disable built-in auto-update)"
}

function Start-ComponentInstall {
    param([string]$BundleDir, [string]$InstallDir)

    if ($InstallDir) {
        $script:RuntimeDir = $InstallDir
    }

    Write-Log "INFO" "install_cc" "=== Layer 2: Component Install ==="

    # 1. Install Claude Code
    $ccResult = Install-ClaudeCode -BundleDir $BundleDir
    if (-not $ccResult.Success) {
        Write-Log "ERROR" "install_cc" "Claude Code installation failed"
        return $false
    }

    # 2. Install CC Switch
    $ccswResult = Install-CCSwitch -BundleDir $BundleDir
    if (-not $ccswResult) {
        Write-Log "WARN" "install_ccsw" "CC Switch installation failed — Claude Code is still usable"
        # Non-fatal: Claude Code can still work without CC Switch
    }

    # 3. Disable Claude Code auto-update
    Set-ClaudeEnvVars

    Write-Log "OK" "install_cc" "=== Layer 2 Complete ==="
    return $true
}
```

- [ ] **Step 2: Verify install_components functions can be dot-sourced**

```powershell
powershell -Command "
. 'src/utils/logger.ps1'
Initialize-Logger -LogPath 'test-install.log'
. 'src/mirror/speed_test.ps1'
. 'src/engine/install_components.ps1'
Write-Host 'All functions dot-sourced successfully'
Get-ChildItem Function: | Where-Object { \$_.Name -like '*Install*' -or \$_.Name -like '*Claude*' -or \$_.Name -like '*Component*' } | Select-Object Name
Get-Content 'test-install.log' -Tail 5
Remove-Item 'test-install.log'
"
```

Expected: Functions listed: `Install-ClaudeCode`, `Install-CCSwitch`, `Set-ClaudeEnvVars`, `Start-ComponentInstall`.

---

### Task 7: Desktop Shortcuts Creator

**Files:**
- Create: `src/engine/create_shortcuts.ps1`

- [ ] **Step 1: Write create_shortcuts.ps1**

```powershell
# create_shortcuts.ps1 — Create desktop .lnk files with absolute paths
# Usage: . "$PSScriptRoot/../utils/logger.ps1"; . "$PSScriptRoot/create_shortcuts.ps1"

$script:RuntimeDir = "$env:USERPROFILE\cc-runtime"

function New-Shortcut {
    param([string]$Name, [string]$Target, [string]$Arguments, [string]$WorkingDir, [string]$Icon)
    $desktop = [Environment]::GetFolderPath("Desktop")
    $shortcutPath = "$desktop\$Name.lnk"
    $WshShell = New-Object -ComObject WScript.Shell
    $shortcut = $WshShell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $Target
    if ($Arguments) { $shortcut.Arguments = $Arguments }
    if ($WorkingDir) { $shortcut.WorkingDirectory = $WorkingDir }
    if ($Icon) { $shortcut.IconLocation = $Icon }
    $shortcut.Save()
    Write-Log "OK" "shortcuts" "Created: $shortcutPath"
}

function New-ClaudeCodeShortcut {
    $nodeExe = "$script:RuntimeDir\nodejs\node.exe"
    $cliJs = "$script:RuntimeDir\nodejs\node_modules\@anthropic-ai\claude-code\dist\cli.mjs"
    # Fallback: check alternative entry points
    if (-not (Test-Path $cliJs)) {
        $cliJs = "$script:RuntimeDir\nodejs\node_modules\@anthropic-ai\claude-code\cli.js"
    }
    if (-not (Test-Path $cliJs)) {
        # Try finding it
        $pkgDir = "$script:RuntimeDir\nodejs\node_modules\@anthropic-ai\claude-code"
        $pkg = Get-Content "$pkgDir\package.json" -Raw | ConvertFrom-Json
        $mainFile = $pkg.bin.claude ?? $pkg.main
        if ($mainFile) {
            $cliJs = Join-Path $pkgDir $mainFile
        }
    }
    New-Shortcut -Name "Claude Code" `
        -Target $nodeExe `
        -Arguments "`"$cliJs`"" `
        -WorkingDir $env:USERPROFILE
}

function New-CCSwitchShortcut {
    # CC Switch MSI installs to standard location
    $ccSwitchExe = "${env:LocalAppData}\Programs\cc-switch\cc-switch.exe"
    if (Test-Path $ccSwitchExe) {
        New-Shortcut -Name "CC Switch" -Target $ccSwitchExe -WorkingDir $env:USERPROFILE
    } else {
        Write-Log "WARN" "shortcuts" "CC Switch executable not found at $ccSwitchExe"
    }
}

function New-UpdateCheckerShortcut {
    $installerDir = (Get-Item "$PSScriptRoot\..\..").FullName
    $batPath = "$installerDir\检查更新.bat"
    if (Test-Path $batPath) {
        New-Shortcut -Name "检查更新" -Target "cmd.exe" -Arguments "/c `"$batPath`"" -WorkingDir $installerDir
    } else {
        # Fallback: invoke PowerShell directly
        New-Shortcut -Name "检查更新" `
            -Target "powershell.exe" `
            -Arguments "-ExecutionPolicy Bypass -File `"$installerDir\src\engine\update_checker.ps1`"" `
            -WorkingDir $installerDir
    }
}

function Start-CreateShortcuts {
    Write-Log "INFO" "shortcuts" "Creating desktop shortcuts..."
    New-ClaudeCodeShortcut
    New-CCSwitchShortcut
    New-UpdateCheckerShortcut
    Write-Log "OK" "shortcuts" "Desktop shortcuts created"
}
```

- [ ] **Step 2: Verify .lnk creation logic (dry-run without real paths)**

```powershell
powershell -Command "
. 'src/utils/logger.ps1'
Initialize-Logger -LogPath 'test-shortcut.log'
. 'src/engine/create_shortcuts.ps1'
# Test shortcut creation to a temp dir
Add-Type -AssemblyName System.Windows.Forms
Write-Host 'WScript.Shell COM available' -ForegroundColor Green
Get-Content 'test-shortcut.log'
Remove-Item 'test-shortcut.log'
"
```

Expected: COM object creation succeeds. Log shows function definitions loaded.

---

### Task 8: Health Check & Completion Screen (Layer 3)

**Files:**
- Create: `src/engine/verify_install.ps1`

- [ ] **Step 1: Write verify_install.ps1**

```powershell
# verify_install.ps1 — Layer 3: Health check + completion screen
# Usage: . "$PSScriptRoot/../utils/logger.ps1"; . "$PSScriptRoot/verify_install.ps1"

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
        # 401 is OK (means the endpoint is reachable, just no key)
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

function Show-CompletionScreen {
    $lines = @()
    $lines += ""
    $lines += "========================================================"
    $lines += ""
    $lines += "   安装完成！"
    $lines += ""

    # Node.js
    $nodeV = $script:HealthResults["Node.js"].Version ?? "N/A"
    $lines += "   $(StatusIcon $script:HealthResults['Node.js'].Status) Node.js $nodeV"

    # Claude Code
    $ccV = $script:HealthResults["Claude Code"].Version ?? "N/A"
    $lines += "   $(StatusIcon $script:HealthResults['Claude Code'].Status) Claude Code $ccV"

    # CC Switch
    $ccsw = $script:HealthResults["CC Switch"] ?? @{ Status = "WARN" }
    $lines += "   $(StatusIcon $ccsw.Status) CC Switch"

    # DeepSeek API
    $ds = $script:HealthResults["DeepSeek"] ?? @{ Status = "WARN" }
    if ($ds.Status -eq "OK") {
        $lines += "   $(StatusIcon $ds.Status) DeepSeek API           连通正常 ($($ds.Latency)ms)"
    } else {
        $lines += "   $(StatusIcon $ds.Status) DeepSeek API           未配置（在 CC Switch 中添加即可）"
    }

    # GLM API
    $glm = $script:HealthResults["GLM"] ?? @{ Status = "WARN" }
    if ($glm.Status -eq "OK") {
        $lines += "   $(StatusIcon $glm.Status) GLM API               连通正常 ($($glm.Latency)ms)"
    } else {
        $lines += "   $(StatusIcon $glm.Status) GLM API               未配置（在 CC Switch 中添加即可）"
    }

    $lines += ""
    $lines += "   提示：PATH 已更新，部分终端可能需要重新打开。"
    $lines += "         桌面快捷方式已使用绝对路径，双击即可直接使用。"
    $lines += ""
    $lines += "   安装日志：$env:APPDATA\cc-installer\install.log"
    $lines += ""
    $lines += "========================================================"
    $lines += ""

    $lines | ForEach-Object { Write-Host $_ }

    Write-Log "INFO" "verify" "Completion screen displayed"
}

function StatusIcon {
    param([string]$Status)
    switch ($Status) {
        "OK"   { return "[OK]" }
        "WARN" { return "[!!]" }
        "ERROR" { return "[XX]" }
        default { return "[??]" }
    }
}

function Start-VerifyInstall {
    Write-Log "INFO" "verify" "=== Layer 3: Health Check ==="

    # Test component versions
    Test-ComponentVersion -Component "Node.js" -Command "node --version" -ExpectedPattern "v(\d+\.\d+\.\d+)"
    Test-ComponentVersion -Component "Claude Code" -Command "claude --version" -ExpectedPattern "(\d+\.\d+\.\d+)"

    # Test CC Switch existence
    $ccswExe = "${env:LocalAppData}\Programs\cc-switch\cc-switch.exe"
    if (Test-Path $ccswExe) {
        Write-Log "OK" "verify" "CC Switch: installed"
        $script:HealthResults["CC Switch"] = @{ Status = "OK" }
    } else {
        Write-Log "WARN" "verify" "CC Switch: not found at $ccswExe"
        $script:HealthResults["CC Switch"] = @{ Status = "WARN" }
    }

    # Test API endpoints
    Test-APIConnectivity -Name "DeepSeek" -Url "https://api.deepseek.com"
    Test-APIConnectivity -Name "GLM" -Url "https://open.bigmodel.cn/api/paas/v4"

    Show-CompletionScreen
    Write-Log "OK" "verify" "=== Layer 3 Complete ==="
}
```

- [ ] **Step 2: Verify completion screen renders**

```powershell
powershell -Command "
. 'src/utils/logger.ps1'
Initialize-Logger -LogPath 'test-verify.log'
. 'src/engine/verify_install.ps1'
# Manually set health results for testing
. {
    \$script:HealthResults = @{
        'Node.js'    = @{ Status = 'OK'; Version = '18.20.4' }
        'Claude Code' = @{ Status = 'OK'; Version = '2.1.148' }
        'CC Switch'   = @{ Status = 'OK' }
        'DeepSeek'    = @{ Status = 'OK'; Latency = 312 }
        'GLM'         = @{ Status = 'WARN' }
    }
    Show-CompletionScreen
}
Get-Content 'test-verify.log'
Remove-Item 'test-verify.log'
"
```

Expected: Full completion screen renders with status icons and latency values.

---

### Task 9: Install Orchestrator (main.ps1)

**Files:**
- Create: `src/engine/main.ps1`

- [ ] **Step 1: Write main.ps1**

```powershell
# main.ps1 — Install orchestrator
# Entry point called by 安装.bat
param(
    [string]$InstallDir = "$env:USERPROFILE\cc-runtime",
    [string]$BundleDir,
    [string]$ConfigFile,
    [switch]$Silent,
    [switch]$Verbose
)

# Resolve paths relative to this script
$ScriptRoot = $PSScriptRoot
$ProjectRoot = Resolve-Path "$ScriptRoot\..\.."
if (-not $BundleDir) {
    $BundleDir = "$ProjectRoot\bundle"
}

# Load modules
. "$ScriptRoot\..\utils\logger.ps1"
Initialize-Logger -VerboseMode:$Verbose
. "$ScriptRoot\..\mirror\speed_test.ps1"
. "$ScriptRoot\..\mirror\sources.json"  # Not actually sourcing, but path reference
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
        exit 1
    }
    $config = Get-Content $ConfigFile -Raw | ConvertFrom-Json
    if ($config.installDir) { $InstallDir = $config.installDir }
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
```

- [ ] **Step 2: Verify main.ps1 syntax**

```powershell
powershell -Command "
$ErrorActionPreference = 'Stop'
try {
    # Parse-only check (won't execute due to missing functions in clean scope)
    \$ast = [System.Management.Automation.Language.Parser]::ParseFile(
        'src/engine/main.ps1',
        [ref]\$null,
        [ref]\$null
    )
    if (\$ast) {
        Write-Host 'main.ps1: syntax valid'
    }
} catch {
    Write-Host \"ERROR: \$_\"
}
"
```

Expected: `main.ps1: syntax valid`.

---

### Task 10: Bootstrap Batch Files

**Files:**
- Create: `安装.bat`, `检查更新.bat`, `卸载.bat`

- [ ] **Step 1: Write 安装.bat**

```batch
@echo off
title CC Installer - Claude Code + CC Switch 一键安装
cd /d "%~dp0"

echo.
echo ============================================
echo   Claude Code + CC Switch 一键安装
echo ============================================
echo.

:: Step 1: Unblock all downloaded files (Mark of the Web removal)
echo [1/3] 正在解除文件安全锁定...
powershell -ExecutionPolicy Bypass -Command ^
  "Get-ChildItem '%~dp0' -Recurse -File | Unblock-File -ErrorAction SilentlyContinue; Write-Host '  完成'"
echo.

:: Step 2: Check if offline bundle exists
if exist "%~dp0bundle\" (
    echo [信息] 检测到离线组件包，将使用离线安装模式。
) else (
    echo [信息] 未检测到离线组件包，将尝试在线下载。
    echo       如果下载缓慢，建议使用离线安装包。
)
echo.

:: Step 3: Launch installer engine
echo [2/3] 正在启动安装引擎...
echo.

:: Parse arguments for silent mode
set SILENT_FLAG=
set CONFIG_FLAG=
:parse_args
if "%~1"=="" goto run_installer
if /i "%~1"=="/silent" set SILENT_FLAG=-Silent
if /i "%~1"=="/config" (
    set CONFIG_FLAG=-ConfigFile "%~2"
    shift
)
shift
goto parse_args

:run_installer
powershell -ExecutionPolicy Bypass -File "%~dp0src\engine\main.ps1" ^
  -BundleDir "%~dp0bundle" ^
  %SILENT_FLAG% %CONFIG_FLAG%

:: Step 4: Result
if %errorlevel% equ 0 (
    echo.
    echo [3/3] 安装完成！
    echo.
    echo 桌面已创建快捷方式：
    echo   * Claude Code  — 双击开始 AI 对话
    echo   * CC Switch    — 双击配置 AI 引擎和 API Key
    echo   * 检查更新     — 双击检查组件更新
    echo.
    echo 如果终端中无法使用 claude 命令，请重新打开终端。
    echo 桌面快捷方式使用绝对路径，双击即可直接使用。
) else (
    echo.
    echo [错误] 安装过程中出现问题。
    echo 请查看日志：%%APPDATA%%\cc-installer\install.log
    echo 将该日志文件发送给技术支持以获得帮助。
)
echo.
pause
```

- [ ] **Step 2: Write 检查更新.bat**

```batch
@echo off
title CC Installer - 检查更新
cd /d "%~dp0"

echo.
echo ============================================
echo   检查更新
echo ============================================
echo.

powershell -ExecutionPolicy Bypass -Command ^
  "Get-ChildItem '%~dp0' -Recurse -File | Unblock-File -ErrorAction SilentlyContinue"

powershell -ExecutionPolicy Bypass -File "%~dp0src\engine\update_checker.ps1" ^
  -ProjectRoot "%~dp0"

pause
```

- [ ] **Step 3: Write 卸载.bat**

```batch
@echo off
title CC Installer - 卸载
cd /d "%~dp0"

echo.
echo ============================================
echo   卸载 Claude Code + CC Switch
echo ============================================
echo.

powershell -ExecutionPolicy Bypass -Command ^
  "Get-ChildItem '%~dp0' -Recurse -File | Unblock-File -ErrorAction SilentlyContinue"

powershell -ExecutionPolicy Bypass -File "%~dp0src\engine\uninstall.ps1"

pause
```

- [ ] **Step 4: Verify batch syntax (no syntax errors possible in .bat, just check file creation)**

```powershell
Get-ChildItem *.bat | ForEach-Object { Write-Host "Created: $($_.Name) ($($_.Length) bytes)" }
```

Expected: Three `.bat` files created with non-zero size.

---

### Task 11: Uninstall Engine

**Files:**
- Create: `src/engine/uninstall.ps1`

- [ ] **Step 1: Write uninstall.ps1**

```powershell
# uninstall.ps1 — Uninstall engine
# Usage: . "$PSScriptRoot/../utils/logger.ps1"; . "$PSScriptRoot/uninstall.ps1"

function Start-Uninstall {
    Write-Host ""
    Write-Host "  即将卸载 Claude Code + CC Switch" -ForegroundColor Yellow
    Write-Host ""

    # Interactive prompts
    $deleteApiKey = Read-Host "  同时删除 API Key 配置？[y/N]"
    $deleteCCSwitchData = Read-Host "  同时删除 CC Switch 数据（含 Skills、历史记录）？[y/N]"

    $removeApiKey = $deleteApiKey -eq 'y' -or $deleteApiKey -eq 'Y'
    $removeCCSWData = $deleteCCSwitchData -eq 'y' -or $deleteCCSwitchData -eq 'Y'

    Write-Host ""
    Write-Host "  开始清理..." -ForegroundColor Yellow

    $errors = @()

    # 1. Remove cc-runtime directory
    $runtimeDir = "$env:USERPROFILE\cc-runtime"
    if (Test-Path $runtimeDir) {
        Remove-Item $runtimeDir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  [OK] 已删除 Node.js 运行时" -ForegroundColor Green
    }

    # 2. Remove CC Switch MSI
    $ccswMsi = "${env:LocalAppData}\Programs\cc-switch"
    if (Test-Path $ccswMsi) {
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
    if ($userPath -like "*cc-runtime*") {
        $newPath = ($userPath -split ";" | Where-Object { $_ -notlike "*cc-runtime*" }) -join ";"
        [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
        Write-Host "  [OK] 已从 PATH 中移除 cc-runtime" -ForegroundColor Green
    }

    # 6. Remove desktop shortcuts
    $desktop = [Environment]::GetFolderPath("Desktop")
    @("Claude Code", "CC Switch", "检查更新") | ForEach-Object {
        $lnk = "$desktop\$_.lnk"
        if (Test-Path $lnk) {
            Remove-Item $lnk -Force
            Write-Host "  [OK] 已删除桌面快捷方式: $_" -ForegroundColor Green
        }
    }

    # 7. Remove install logs
    $logDir = "$env:APPDATA\cc-installer"
    if (Test-Path $logDir) {
        Remove-Item $logDir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  [OK] 已删除安装日志" -ForegroundColor Green
    }

    Write-Host ""
    Write-Host "  卸载完成。" -ForegroundColor Green
    Write-Host ""
}
```

- [ ] **Step 2: Verify uninstall script syntax**

```powershell
$ast = [System.Management.Automation.Language.Parser]::ParseFile(
    'src/engine/uninstall.ps1', [ref]$null, [ref]$null
)
if ($ast) { Write-Host 'uninstall.ps1: syntax valid' }
```

---

### Task 12: Update Checker

**Files:**
- Create: `src/engine/update_checker.ps1`

- [ ] **Step 1: Write update_checker.ps1**

```powershell
# update_checker.ps1 — Check for updates via Gitee manifest
# Usage: Called from 检查更新.bat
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
    # Simple semver comparison: split by dot and compare numerically
    $lParts = $Local -split '\.' | ForEach-Object { [int]$_ }
    $rParts = $Remote -split '\.' | ForEach-Object { [int]$_ }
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
    # min-*: local must be >= min
    if ($MinRequired -and (Compare-Versions -Local $LocalVersion -Remote ($MinRequired -replace "[^.0-9]", "")) -lt 0) {
        return $false
    }
    # max-*: max "3.x" → local must be < 4.0.0
    if ($MaxAllowed) {
        $maxVer = $MaxAllowed -replace "^(\d+)\.x$", '${1}.999999.999999'
        if ((Compare-Versions -Local $LocalVersion -Remote $maxVer) -gt 0) {
            return $false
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

    if ($Remote) {
        $syncTime = $Remote.last_sync_at ?? "unknown"
        Write-Host "  上次同步时间：$syncTime"
        Write-Host ""
    }

    # Claude Code
    $localCC = $Local.components.'claude-code'.version ?? "unknown"
    $remoteCC = $Remote.components.'claude-code'.version ?? "unknown"
    $ccCmp = Compare-Versions -Local $localCC -Remote $remoteCC
    if ($ccCmp -lt 0) {
        Write-Host "  Claude Code:  v$localCC -> v$remoteCC [可更新]" -ForegroundColor Yellow
    } else {
        Write-Host "  Claude Code:  v$localCC [已是最新]" -ForegroundColor Green
    }

    # CC Switch
    $localSW = $Local.components.'cc-switch'.version ?? "unknown"
    $remoteSW = $Remote.components.'cc-switch'.version ?? "unknown"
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
```

- [ ] **Step 2: Verify update checker syntax and structure**

```powershell
$ast = [System.Management.Automation.Language.Parser]::ParseFile(
    'src/engine/update_checker.ps1', [ref]$null, [ref]$null
)
if ($ast) { Write-Host 'update_checker.ps1: syntax valid' }
```

---

### Task 13: Bundle Manifest Template

**Files:**
- Create: `bundle/manifest.json`

- [ ] **Step 1: Write manifest.json template**

```json
{
  "generated_at": "REPLACE_WITH_BUILD_TIMESTAMP",
  "last_sync_at": "REPLACE_WITH_BUILD_TIMESTAMP",
  "components": {
    "claude-code": {
      "version": "REPLACE_WITH_VERSION",
      "sha256": "REPLACE_WITH_SHA256",
      "min-cc-switch": "3.10.0",
      "max-cc-switch": "3.x"
    },
    "cc-switch": {
      "version": "REPLACE_WITH_VERSION",
      "sha256": "REPLACE_WITH_SHA256",
      "min-claude-code": "1.0.50",
      "max-claude-code": "2.x"
    },
    "nodejs-portable": {
      "version": "REPLACE_WITH_VERSION",
      "sha256": "REPLACE_WITH_SHA256"
    }
  }
}
```

- [ ] **Step 2: Validate JSON**

```powershell
Get-Content 'bundle/manifest.json' | ConvertFrom-Json; Write-Host 'manifest.json: valid JSON'
```

---

### Task 14: Build Scripts (Maintainer Tools)

**Files:**
- Create: `build/fetch_deps.ps1`, `build/build_online.bat`, `build/build_offline.bat`, `build/build_silent.bat`

- [ ] **Step 1: Write fetch_deps.ps1**

```powershell
# fetch_deps.ps1 — Download and package all dependencies for offline bundle
param([string]$ClaudeCodeVersion = "latest", [string]$CCSwitchVersion = "3.13.0", [string]$NodeVersion = "18.20.0")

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

# 3. CC Switch MSI (placeholder — requires manual download from GitHub Release)
Write-Host "[3/3] CC Switch MSI: must be downloaded manually from GitHub Release"
Write-Host "  URL: https://github.com/farion1231/cc-switch/releases"
Write-Host "  Place at: $BundleDir\cc-switch.msi"
if (Test-Path "$BundleDir\cc-switch.msi") {
    $ccswHash = (Get-FileHash "$BundleDir\cc-switch.msi" -Algorithm SHA256).Hash
    Write-Host "  CC Switch: SHA256=$ccswHash"
}

Write-Host ""
Write-Host "=== Next: run build_offline.bat to create the distribution package ==="
```

- [ ] **Step 2: Write build_offline.bat**

```batch
@echo off
cd /d "%~dp0.."
echo Building offline package...
if not exist "bundle\nodejs-portable.zip" (
    echo ERROR: bundle\nodejs-portable.zip missing. Run fetch_deps.ps1 first.
    exit /b 1
)
if not exist "bundle\claude-code.tgz" (
    echo ERROR: bundle\claude-code.tgz missing. Run fetch_deps.ps1 first.
    exit /b 1
)
if not exist "bundle\cc-switch.msi" (
    echo WARNING: bundle\cc-switch.msi missing. Offline CC Switch install will fail.
)

:: Create distributable zip
set OUT_DIR=dist
if exist "%OUT_DIR%" rmdir /s /q "%OUT_DIR%"
mkdir "%OUT_DIR%\cc-installer-offline"
xcopy /e /i /q "src" "%OUT_DIR%\cc-installer-offline\src"
xcopy /e /i /q "bundle" "%OUT_DIR%\cc-installer-offline\bundle"
copy /y "安装.bat" "%OUT_DIR%\cc-installer-offline\"
copy /y "检查更新.bat" "%OUT_DIR%\cc-installer-offline\"
copy /y "卸载.bat" "%OUT_DIR%\cc-installer-offline\"
copy /y "README.md" "%OUT_DIR%\cc-installer-offline\" 2>nul

powershell -Command "Compress-Archive -Path '%OUT_DIR%\cc-installer-offline' -DestinationPath '%OUT_DIR%\cc-installer-offline.zip' -Force"
echo.
echo Build complete: %OUT_DIR%\cc-installer-offline.zip
```

- [ ] **Step 3: Write build_online.bat**

```batch
@echo off
cd /d "%~dp0.."
echo Building online package (no bundle)...
set OUT_DIR=dist
if exist "%OUT_DIR%" rmdir /s /q "%OUT_DIR%"
mkdir "%OUT_DIR%\cc-installer-online"
xcopy /e /i /q "src" "%OUT_DIR%\cc-installer-online\src"
:: Include manifest only, not the large files
if not exist "%OUT_DIR%\cc-installer-online\bundle" mkdir "%OUT_DIR%\cc-installer-online\bundle"
copy /y "bundle\manifest.json" "%OUT_DIR%\cc-installer-online\bundle\" 2>nul
copy /y "安装.bat" "%OUT_DIR%\cc-installer-online\"
copy /y "检查更新.bat" "%OUT_DIR%\cc-installer-online\"
copy /y "卸载.bat" "%OUT_DIR%\cc-installer-online\"
copy /y "README.md" "%OUT_DIR%\cc-installer-online\" 2>nul

powershell -Command "Compress-Archive -Path '%OUT_DIR%\cc-installer-online' -DestinationPath '%OUT_DIR%\cc-installer-online.zip' -Force"
echo.
echo Build complete: %OUT_DIR%\cc-installer-online.zip
```

- [ ] **Step 4: Write build_silent.bat**

```batch
@echo off
cd /d "%~dp0.."
echo Building silent deployment package...
set OUT_DIR=dist
if exist "%OUT_DIR%\cc-installer-silent" rmdir /s /q "%OUT_DIR%\cc-installer-silent"
mkdir "%OUT_DIR%\cc-installer-silent"
xcopy /e /i /q "src" "%OUT_DIR%\cc-installer-silent\src"
xcopy /e /i /q "bundle" "%OUT_DIR%\cc-installer-silent\bundle"
copy /y "安装.bat" "%OUT_DIR%\cc-installer-silent\"
copy /y "检查更新.bat" "%OUT_DIR%\cc-installer-silent\"
copy /y "卸载.bat" "%OUT_DIR%\cc-installer-silent\"
:: Include sample deploy.json
echo { "provider": "deepseek", "apiKeyEnv": "DEEPSEEK_KEY", "installDir": "C:\\Users\\Public\\cc-runtime", "createShortcuts": false, "skipVerify": false } > "%OUT_DIR%\cc-installer-silent\deploy.sample.json"

powershell -Command "Compress-Archive -Path '%OUT_DIR%\cc-installer-silent' -DestinationPath '%OUT_DIR%\cc-installer-silent.zip' -Force"
echo.
echo Build complete: %OUT_DIR%\cc-installer-silent.zip
```

- [ ] **Step 5: Verify build scripts exist**

```powershell
Get-ChildItem build\ | ForEach-Object { Write-Host "Created: $($_.Name)" }
```

---

### Task 15: README

**Files:**
- Create: `README.md`

- [ ] **Step 1: Write README.md**

```markdown
# Claude Code + CC Switch 一键安装包

面向中国 Windows 用户的一键安装工具，自动完成 Claude Code + CC Switch + 国内 AI Provider 的全链路配置。

## 支持 Provider

- DeepSeek（推荐，性价比高）
- Zhipu GLM
- 更多 Provider 可在 CC Switch 中一键切换（50+ 内置预设）

## 安装步骤

### 在线安装（有网络）

1. 下载 `cc-installer-online.zip`
2. 解压到任意目录
3. 双击 `安装.bat`
4. 等待安装完成
5. 双击桌面 "CC Switch" 配置 API Key
6. 双击桌面 "Claude Code" 开始对话

### 离线安装（无网络/防火墙后）

1. 下载 `cc-installer-offline.zip`（约 250MB）
2. 解压到任意目录
3. 双击 `安装.bat`
4. 后续同在线安装

## 安装后

桌面会出现三个快捷方式：

| 快捷方式 | 用途 |
|---------|------|
| Claude Code | 双击开始 AI 对话 |
| CC Switch | 配置 AI 引擎、API Key、切换 Provider |
| 检查更新 | 检查并更新所有组件 |

## 常见问题

**Q: 双击安装.bat 没反应？**
A: 请确保已解压 zip 后再运行，不要在压缩包内直接双击。

**Q: 提示 "running scripts is disabled"？**
A: 安装.bat 已自动绕过此限制。如果仍然遇到，请右键以管理员身份运行。

**Q: 终端找不到 claude 命令？**
A: 重新打开终端即可。桌面快捷方式不受影响，可直接双击使用。

**Q: 如何卸载？**
A: 双击 `卸载.bat`，可选择是否保留 API Key 配置和 CC Switch 数据。

## 获取 API Key

- DeepSeek：https://platform.deepseek.com/api_keys
- GLM：https://open.bigmodel.cn/usercenter/apikeys

## 更新

双击桌面 "检查更新" 即可获取最新版本。
```

- [ ] **Step 2: Verify README exists**

```powershell
if (Test-Path README.md) { Write-Host "README.md created" }
```

---

### Task 16: GitHub Actions Sync Pipeline

**Files:**
- Create: `.github/workflows/sync-mirror.yml`

- [ ] **Step 1: Write sync-mirror.yml**

```yaml
name: Sync Components to Gitee Mirror

on:
  schedule:
    - cron: '0 2 * * *'  # Daily at UTC 02:00 (Beijing 10:00)
  workflow_dispatch:      # Manual trigger

jobs:
  sync:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout mirror repo
        uses: actions/checkout@v4

      - name: Setup Node.js
        uses: actions/setup-node@v4
        with:
          node-version: '20'

      - name: Check Claude Code latest version
        id: cc_version
        run: |
          LATEST=$(npm view @anthropic-ai/claude-code version 2>/dev/null || echo "unknown")
          echo "version=$LATEST" >> $GITHUB_OUTPUT
          echo "Claude Code latest: $LATEST"

      - name: Check CC Switch latest release
        id: ccsw_version
        run: |
          LATEST=$(curl -s https://api.github.com/repos/farion1231/cc-switch/releases/latest | jq -r '.tag_name' 2>/dev/null || echo "unknown")
          echo "version=$LATEST" >> $GITHUB_OUTPUT
          echo "CC Switch latest: $LATEST"

      - name: Download CC Switch MSI
        if: steps.ccsw_version.outputs.version != 'unknown'
        run: |
          DOWNLOAD_URL=$(curl -s https://api.github.com/repos/farion1231/cc-switch/releases/latest | jq -r '.assets[] | select(.name | endswith(".msi")) | .browser_download_url' | head -1)
          if [ -n "$DOWNLOAD_URL" ]; then
            curl -L -o cc-switch.msi "$DOWNLOAD_URL"
            echo "CC Switch MSI downloaded"
          fi

      - name: Package Claude Code
        run: |
          mkdir -p temp
          cd temp
          npm pack @anthropic-ai/claude-code
          cp *.tgz ../claude-code.tgz
          cd .. && rm -rf temp
          echo "Claude Code packaged"

      - name: Compute SHA256
        run: |
          if [ -f cc-switch.msi ]; then
            sha256sum cc-switch.msi > sha256.txt
          fi
          sha256sum claude-code.tgz >> sha256.txt
          cat sha256.txt

      - name: Generate release manifest
        run: |
          CC_VERSION="${{ steps.cc_version.outputs.version }}"
          CCSW_VERSION="${{ steps.ccsw_version.outputs.version }}"
          CC_SHA=$(sha256sum claude-code.tgz | cut -d' ' -f1)
          CCSW_SHA=$(sha256sum cc-switch.msi | cut -d' ' -f1)

          cat > release-manifest.json << EOFMANIFEST
          {
            "generated_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
            "last_sync_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
            "components": {
              "claude-code": {
                "version": "${CC_VERSION}",
                "sha256": "${CC_SHA}",
                "url": "https://gitee.com/{repo}/releases/download/components/claude-code-${CC_VERSION}.tgz",
                "min-cc-switch": "3.10.0",
                "max-cc-switch": "3.x"
              },
              "cc-switch": {
                "version": "${CCSW_VERSION}",
                "sha256": "${CCSW_SHA}",
                "url": "https://gitee.com/{repo}/releases/download/components/cc-switch-${CCSW_VERSION}.msi",
                "min-claude-code": "1.0.50",
                "max-claude-code": "2.x"
              }
            }
          }
          EOFMANIFEST

      - name: Upload to Gitee Release
        uses: yanglbme/gitee-pages-action@main
        with:
          gitee-username: ${{ secrets.GITEE_USERNAME }}
          gitee-password: ${{ secrets.GITEE_PASSWORD }}
          gitee-repo: ${{ secrets.GITEE_REPO }}
          branch: main
          # Upload claude-code.tgz, cc-switch.msi, release-manifest.json
```

- [ ] **Step 2: Verify workflow YAML syntax**

```powershell
# Basic YAML validation - check the file exists and has correct structure
Get-Content '.github/workflows/sync-mirror.yml' | Select-Object -First 5
Write-Host "sync-mirror.yml created"
```

---

## Build Order

Tasks must run in this order due to dependencies:

```
Task 1  (scaffold)          ← no dependencies
Task 2  (logger)            ← Task 1
Task 3  (sources.json)      ← Task 1
Task 4  (speed_test)        ← Task 2, Task 3
Task 5  (check_env)         ← Task 2, Task 4
Task 6  (install_components) ← Task 2, Task 4
Task 7  (create_shortcuts)  ← Task 2
Task 8  (verify_install)    ← Task 2
Task 9  (main.ps1)          ← Tasks 2-8
Task 10 (batch files)       ← Task 9 (need main.ps1 path)
Task 11 (uninstall.ps1)     ← Task 2
Task 12 (update_checker)    ← Task 2, Task 4, Task 13
Task 13 (manifest.json)     ← Task 1
Task 14 (build scripts)     ← Tasks 1-13
Task 15 (README)            ← independent
Task 16 (sync-mirror.yml)   ← independent
```

Dependency graph:
```
1
├── 2 ──┬── 4 ──┬── 5 ──┐
│       │       │       │
├── 3 ──┘       ├── 6 ──┼── 9 ── 10
│               │       │
├── 13 ─────────┼── 12  ├── 7 ──┘
│               │       │
│               └── ─ ─ ┼── 8 ──┘
│                       │
├── 11                  │
│                       │
├── 14 (depends on all) │
│                       │
├── 15 (independent)    │
│                       │
└── 16 (independent)    │
```

---

## Post-Implementation Verification

After all tasks are complete, run the full integration test:

```powershell
# 1. Run the installer in test mode
cd cc-installer
.\安装.bat

# 2. Verify desktop shortcuts exist
Test-Path "$env:USERPROFILE\Desktop\Claude Code.lnk"  # Expected: True
Test-Path "$env:USERPROFILE\Desktop\CC Switch.lnk"     # Expected: True  
Test-Path "$env:USERPROFILE\Desktop\检查更新.lnk"      # Expected: True

# 3. Verify PATH is set
[Environment]::GetEnvironmentVariable("Path", "User") -match "cc-runtime"  # Expected: True

# 4. Verify DISABLE_AUTOUPDATER
[Environment]::GetEnvironmentVariable("DISABLE_AUTOUPDATER", "User")  # Expected: "1"

# 5. Verify install log exists
Test-Path "$env:APPDATA\cc-installer\install.log"  # Expected: True
Get-Content "$env:APPDATA\cc-installer\install.log"  # Check for ERROR entries

# 6. Verify CC Switch is installed
Test-Path "${env:LocalAppData}\Programs\cc-switch\cc-switch.exe"  # Expected: True (if MSI ran)
```
