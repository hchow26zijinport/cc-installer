@echo off
title CC Installer - 卸载
cd /d "%~dp0"

echo.
echo ============================================
echo   卸载 Claude Code + CC Switch
echo ============================================
echo.

powershell -ExecutionPolicy Bypass -Command "Get-ChildItem '%~dp0' -Recurse -File | Unblock-File -ErrorAction SilentlyContinue"

powershell -ExecutionPolicy Bypass -File "%~dp0src\engine\uninstall.ps1"

pause
