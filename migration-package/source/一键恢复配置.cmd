@echo off
setlocal
chcp 65001 >nul
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Restore-DshSetup.ps1" %*
set "MIGRATION_EXIT=%ERRORLEVEL%"
echo.
if not "%MIGRATION_EXIT%"=="0" echo [FAILED] Migration did not complete. See the messages above.
pause
exit /b %MIGRATION_EXIT%
