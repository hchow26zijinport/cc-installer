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
echo { "provider": "deepseek", "apiKeyEnv": "DEEPSEEK_KEY", "installDir": "C:\\Users\\Public\\cc-runtime", "createShortcuts": false, "skipVerify": false } > "%OUT_DIR%\cc-installer-silent\deploy.sample.json"

powershell -Command "Compress-Archive -Path '%OUT_DIR%\cc-installer-silent' -DestinationPath '%OUT_DIR%\cc-installer-silent.zip' -Force"
echo.
echo Build complete: %OUT_DIR%\cc-installer-silent.zip
