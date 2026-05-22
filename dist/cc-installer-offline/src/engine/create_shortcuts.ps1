# create_shortcuts.ps1 — Create desktop .lnk files with absolute paths

$script:RuntimeDir = "$env:USERPROFILE\cc-runtime"

function New-Shortcut {
    param([string]$Name, [string]$Target, [string]$Arguments, [string]$WorkingDir)
    $desktop = [Environment]::GetFolderPath("Desktop")
    $shortcutPath = "$desktop\$Name.lnk"
    $WshShell = New-Object -ComObject WScript.Shell
    $shortcut = $WshShell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $Target
    if ($Arguments) { $shortcut.Arguments = $Arguments }
    if ($WorkingDir) { $shortcut.WorkingDirectory = $WorkingDir }
    $shortcut.Save()
    Write-Log "OK" "shortcuts" "Created: $shortcutPath"
}

function New-ClaudeCodeShortcut {
    $nodeExe = "$script:RuntimeDir\nodejs\node.exe"
    $pkgDir = "$script:RuntimeDir\nodejs\node_modules\@anthropic-ai\claude-code"
    $cliJs = "$pkgDir\dist\cli.mjs"

    if (-not (Test-Path $cliJs)) {
        if (Test-Path "$pkgDir\cli.js") {
            $cliJs = "$pkgDir\cli.js"
        } elseif (Test-Path "$pkgDir\package.json") {
            $pkg = Get-Content "$pkgDir\package.json" -Raw | ConvertFrom-Json
            $mainFile = if ($pkg.bin) { $pkg.bin.claude } else { $null }
            if (-not $mainFile) { $mainFile = $pkg.main }
            if ($mainFile) {
                $cliJs = Join-Path $pkgDir $mainFile
            }
        }
    }

    if (Test-Path $nodeExe) {
        New-Shortcut -Name "Claude Code" `
            -Target $nodeExe `
            -Arguments "`"$cliJs`"" `
            -WorkingDir $env:USERPROFILE
    } else {
        Write-Log "WARN" "shortcuts" "Node.js not found, skipping Claude Code shortcut"
    }
}

function New-CCSwitchShortcut {
    $ccSwitchExe = "${env:LocalAppData}\Programs\cc-switch\cc-switch.exe"
    if (Test-Path $ccSwitchExe) {
        New-Shortcut -Name "CC Switch" -Target $ccSwitchExe -WorkingDir $env:USERPROFILE
    } else {
        # Try alternate location
        $altPath = "${env:ProgramFiles}\cc-switch\cc-switch.exe"
        if (Test-Path $altPath) {
            New-Shortcut -Name "CC Switch" -Target $altPath -WorkingDir $env:USERPROFILE
        } else {
            Write-Log "WARN" "shortcuts" "CC Switch executable not found"
        }
    }
}

function New-UpdateCheckerShortcut {
    $installerDir = (Resolve-Path "$PSScriptRoot\..\..").Path
    $batPath = "$installerDir\检查更新.bat"
    if (Test-Path $batPath) {
        New-Shortcut -Name "检查更新" -Target "cmd.exe" -Arguments "/c `"$batPath`"" -WorkingDir $installerDir
    }
}

function Start-CreateShortcuts {
    Write-Log "INFO" "shortcuts" "Creating desktop shortcuts..."
    New-ClaudeCodeShortcut
    New-CCSwitchShortcut
    New-UpdateCheckerShortcut
    Write-Log "OK" "shortcuts" "Desktop shortcuts created"
}
