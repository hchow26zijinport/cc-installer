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
