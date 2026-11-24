@echo off
setlocal EnableExtensions
title md2pdf Installer

set "SRC_DIR=%~dp0"
set "SRC_EXE=%SRC_DIR%md2pdf.exe"
if defined MD2PDF_INSTALL_DIR (
    set "INSTALL_DIR=%MD2PDF_INSTALL_DIR%"
) else (
    set "INSTALL_DIR=%LOCALAPPDATA%\Programs\md2pdf"
)
if not defined MD2PDF_PATH_SCOPE set "MD2PDF_PATH_SCOPE=User"

echo ====================================================
echo   md2pdf Windows Installer (No Admin Required)
echo ====================================================
echo.

if not exist "%SRC_EXE%" (
    echo [ERROR] Could not find "md2pdf.exe" next to install.bat!
    echo.
    echo   It looks like you double-clicked install.bat from INSIDE the .zip window.
    echo   1. Close this window.
    echo   2. Right-click "md2pdf-windows-installer.zip" and click "Extract All..."
    echo   3. Open the extracted folder and double-click "install.bat".
    echo.
    if not defined MD2PDF_NO_PAUSE pause
    exit /b 1
)

if not exist "%INSTALL_DIR%" (
    mkdir "%INSTALL_DIR%"
    if errorlevel 1 (
        echo [ERROR] Failed to create install folder: "%INSTALL_DIR%"
        if not defined MD2PDF_NO_PAUSE pause
        exit /b 1
    )
)

echo [1/3] Copying md2pdf files to "%INSTALL_DIR%"...
copy /y "%SRC_EXE%" "%INSTALL_DIR%\md2pdf.exe" >nul
if errorlevel 1 (
    echo [ERROR] Failed to copy md2pdf.exe. Close any running md2pdf processes and try again.
    if not defined MD2PDF_NO_PAUSE pause
    exit /b 1
)
if exist "%SRC_DIR%_internal" (
    robocopy "%SRC_DIR%_internal" "%INSTALL_DIR%\_internal" /MIR /NFL /NDL /NJH /NJS /NC /NS >nul
    if errorlevel 8 (
        echo [ERROR] Failed to copy runtime folder "_internal".
        if not defined MD2PDF_NO_PAUSE pause
        exit /b 1
    )
)
if exist "%SRC_DIR%uninstall.bat" (
    copy /y "%SRC_DIR%uninstall.bat" "%INSTALL_DIR%\uninstall.bat" >nul
)

REM Strip Mark-of-the-Web (Zone.Identifier) from installed files using inline PowerShell -Command (GPO-safe, no .ps1 file execution)
powershell.exe -NoProfile -Command "Get-ChildItem -LiteralPath $env:INSTALL_DIR -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue }" >nul 2>&1

echo [2/3] Adding "%INSTALL_DIR%" to your %MD2PDF_PATH_SCOPE% PATH...
if /i not "%MD2PDF_PATH_SCOPE%"=="None" (
    powershell.exe -NoProfile -Command "$dir = $env:INSTALL_DIR.TrimEnd('\'); $scope = $env:MD2PDF_PATH_SCOPE; $cur = [string][Environment]::GetEnvironmentVariable('Path', $scope); $parts = @($cur -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }); $exists = $false; foreach ($p in $parts) { if ($p.TrimEnd('\') -ieq $dir) { $exists = $true } }; if (-not $exists) { $newPath = (@($parts) + $dir) -join ';'; [Environment]::SetEnvironmentVariable('Path', $newPath, $scope) }"
    if errorlevel 1 (
        echo [ERROR] Failed to update %MD2PDF_PATH_SCOPE% PATH environment variable.
        if not defined MD2PDF_NO_PAUSE pause
        exit /b 1
    )
)

echo [3/3] Verifying md2pdf.exe startup...
"%INSTALL_DIR%\md2pdf.exe" --help >nul 2>&1
if errorlevel 1 (
    echo [ERROR] md2pdf.exe was copied, but Windows blocked it from starting ^(SmartScreen / Antivirus^).
    echo         Try running "%INSTALL_DIR%\md2pdf.exe --help" once to approve it.
    if not defined MD2PDF_NO_PAUSE pause
    exit /b 1
)

echo.
echo ====================================================
echo   SUCCESS! md2pdf is installed and ready to use.
echo ====================================================
echo   Installed to : %INSTALL_DIR%\md2pdf.exe
echo.
echo   Open a NEW PowerShell or Command Prompt and run:
echo     md2pdf notes.md
echo     md2pdf notes.md --open
echo     md2pdf notes.md --toc -o report.pdf
echo.
if not defined MD2PDF_NO_PAUSE pause
exit /b 0
