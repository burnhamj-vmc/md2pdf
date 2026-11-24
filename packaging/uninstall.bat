@echo off
setlocal
title md2pdf Uninstaller

echo Removing md2pdf from your local user profile...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-Md2Pdf.ps1" -Uninstall
if errorlevel 1 (
    echo.
    echo [ERROR] Uninstall encountered an error.
    pause
    exit /b 1
)

pause
exit /b 0
