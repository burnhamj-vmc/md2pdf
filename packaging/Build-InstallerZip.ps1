#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$ProjectRoot = (Resolve-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath '..')).Path,

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$OutputZip = (Join-Path -Path (Resolve-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath '..')).Path -ChildPath 'dist\md2pdf-windows-installer.zip')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -ge 7) {
    $PSNativeCommandUseErrorActionPreference = $true
}

$packagingDir = Join-Path -Path $ProjectRoot -ChildPath 'packaging'
$buildDir = Join-Path -Path $ProjectRoot -ChildPath 'build\pyinstaller'
$stageParent = Join-Path -Path $ProjectRoot -ChildPath 'build\stage'
$stageDir = Join-Path -Path $stageParent -ChildPath 'md2pdf-installer'
$distDir = Split-Path -Parent $OutputZip

if ($PSCmdlet.ShouldProcess($OutputZip, 'Build standalone md2pdf.exe and create installer ZIP')) {
    if (Test-Path -LiteralPath $stageParent) {
        Remove-Item -LiteralPath $stageParent -Recurse -Force
    }
    $null = New-Item -ItemType Directory -Path $stageDir -Force
    $null = New-Item -ItemType Directory -Path $distDir -Force

    Push-Location -LiteralPath $ProjectRoot
    try {
        & uv run --with pyinstaller pyinstaller `
            --noconfirm `
            --clean `
            --onefile `
            --name md2pdf `
            --distpath $stageDir `
            --workpath $buildDir `
            --specpath $buildDir `
            --collect-submodules markdown `
            --collect-submodules pygments `
            (Join-Path -Path $packagingDir -ChildPath 'entry.py')
        if ($LASTEXITCODE -ne 0) {
            throw "PyInstaller exited with code $LASTEXITCODE"
        }
    }
    finally {
        Pop-Location
    }

    foreach ($asset in @('Install-Md2Pdf.ps1', 'install.bat', 'uninstall.bat', 'README-INSTALL.txt')) {
        Copy-Item -LiteralPath (Join-Path -Path $packagingDir -ChildPath $asset) -Destination $stageDir -Force
    }

    if (Test-Path -LiteralPath $OutputZip) {
        Remove-Item -LiteralPath $OutputZip -Force
    }

    Compress-Archive -Path $stageDir -DestinationPath $OutputZip -Force
    Write-Information -MessageData "[OK] Created installer ZIP: $OutputZip" -InformationAction Continue
}
