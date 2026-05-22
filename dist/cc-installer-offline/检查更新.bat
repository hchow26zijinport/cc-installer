@echo off
title CC Installer - 检查更新
cd /d "%~dp0"

echo.
echo ============================================
echo   检查更新
echo ============================================
echo.

powershell -ExecutionPolicy Bypass -Command "Get-ChildItem '%~dp0' -Recurse -File | Unblock-File -ErrorAction SilentlyContinue"

powershell -ExecutionPolicy Bypass -File "%~dp0src\engine\update_checker.ps1" -ProjectRoot "%~dp0"

pause
