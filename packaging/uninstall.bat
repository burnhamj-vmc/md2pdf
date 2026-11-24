@echo off
setlocal EnableExtensions
title md2pdf Uninstaller

if defined MD2PDF_INSTALL_DIR (
    set "INSTALL_DIR=%MD2PDF_INSTALL_DIR%"
) else (
    set "INSTALL_DIR=%LOCALAPPDATA%\Programs\md2pdf"
)
if not defined MD2PDF_PATH_SCOPE set "MD2PDF_PATH_SCOPE=User"

echo Removing md2pdf from "%INSTALL_DIR%"...

if /i not "%MD2PDF_PATH_SCOPE%"=="None" (
    powershell.exe -NoProfile -Command "$dir = $env:INSTALL_DIR.TrimEnd('\'); $scope = $env:MD2PDF_PATH_SCOPE; $cur = [string][Environment]::GetEnvironmentVariable('Path', $scope); $kept = @($cur -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' -and ($_.TrimEnd('\') -ine $dir) }); [Environment]::SetEnvironmentVariable('Path', ($kept -join ';'), $scope)"
)

if exist "%INSTALL_DIR%\_internal" (
    rmdir /s /q "%INSTALL_DIR%\_internal" >nul 2>&1
)
if exist "%INSTALL_DIR%\md2pdf.exe" (
    del /f /q "%INSTALL_DIR%\md2pdf.exe" >nul 2>&1
)

echo.
echo [OK] md2pdf has been removed from your PATH and user profile.
if not defined MD2PDF_NO_PAUSE pause
exit /b 0
