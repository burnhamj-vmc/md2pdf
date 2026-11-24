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
$stageDir = Join-Path -Path $ProjectRoot -ChildPath 'build\stage'
$distDir = Split-Path -Parent $OutputZip

if ($PSCmdlet.ShouldProcess($OutputZip, 'Build standalone md2pdf.exe and create flat installer ZIP')) {
    if (Test-Path -LiteralPath $stageDir) {
        Remove-Item -LiteralPath $stageDir -Recurse -Force
    }
    $null = New-Item -ItemType Directory -Path $stageDir -Force
    $null = New-Item -ItemType Directory -Path $distDir -Force

    $pyinstallerDist = Join-Path -Path $buildDir -ChildPath 'dist'
    Push-Location -LiteralPath $ProjectRoot
    try {
        & uv run --with pyinstaller pyinstaller `
            --noconfirm `
            --clean `
            --onedir `
            --contents-directory _internal `
            --name md2pdf `
            --distpath $pyinstallerDist `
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

    Copy-Item -Path (Join-Path -Path $pyinstallerDist -ChildPath 'md2pdf\*') -Destination $stageDir -Recurse -Force
    foreach ($asset in @('Install-Md2Pdf.ps1', 'install.bat', 'uninstall.bat', 'README-INSTALL.txt')) {
        Copy-Item -LiteralPath (Join-Path -Path $packagingDir -ChildPath $asset) -Destination $stageDir -Force
    }

    if (Test-Path -LiteralPath $OutputZip) {
        Remove-Item -LiteralPath $OutputZip -Force
    }

    # Place files directly at the root of the ZIP so Windows Explorer 'Extract All...' creates a single clean folder
    Compress-Archive -Path (Join-Path -Path $stageDir -ChildPath '*') -DestinationPath $OutputZip -Force
    Write-Information -MessageData "[OK] Created installer ZIP: $OutputZip" -InformationAction Continue
}
