@echo off
cd /d "%~dp0.."
echo Building online package (no bundle)...
set OUT_DIR=dist
if exist "%OUT_DIR%" rmdir /s /q "%OUT_DIR%"
mkdir "%OUT_DIR%\cc-installer-online"
xcopy /e /i /q "src" "%OUT_DIR%\cc-installer-online\src"
if not exist "%OUT_DIR%\cc-installer-online\bundle" mkdir "%OUT_DIR%\cc-installer-online\bundle"
copy /y "bundle\manifest.json" "%OUT_DIR%\cc-installer-online\bundle\" 2>nul
copy /y "安装.bat" "%OUT_DIR%\cc-installer-online\"
copy /y "检查更新.bat" "%OUT_DIR%\cc-installer-online\"
copy /y "卸载.bat" "%OUT_DIR%\cc-installer-online\"
copy /y "README.md" "%OUT_DIR%\cc-installer-online\" 2>nul

powershell -Command "Compress-Archive -Path '%OUT_DIR%\cc-installer-online' -DestinationPath '%OUT_DIR%\cc-installer-online.zip' -Force"
echo.
echo Build complete: %OUT_DIR%\cc-installer-online.zip
