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
powershell -ExecutionPolicy Bypass -Command "Get-ChildItem '%~dp0' -Recurse -File | Unblock-File -ErrorAction SilentlyContinue; Write-Host '  完成'"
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
powershell -ExecutionPolicy Bypass -File "%~dp0src\engine\main.ps1" -BundleDir "%~dp0bundle" %SILENT_FLAG% %CONFIG_FLAG%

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
