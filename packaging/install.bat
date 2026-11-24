@echo off
setlocal
title md2pdf Installer

echo Installing md2pdf to your local user profile (no admin required)...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-Md2Pdf.ps1"
if errorlevel 1 (
    echo.
    echo [ERROR] Installation failed. Make sure you extracted the ZIP archive first.
    pause
    exit /b 1
)

pause
exit /b 0
