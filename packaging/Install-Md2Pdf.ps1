#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter()]
    [string]$SourceExe = '',

    [Parameter()]
    [string]$InstallDir = '',

    [Parameter()]
    [ValidateSet('User', 'Process', 'None')]
    [string]$PathScope = 'User',

    [Parameter()]
    [switch]$Uninstall
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -ge 7) {
    $PSNativeCommandUseErrorActionPreference = $true
}

function ConvertTo-NormalizedPath {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$PathValue
    )

    return $PathValue.Trim().TrimEnd('\', '/').ToLowerInvariant()
}

function Get-SplitPathEntry {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$RawPath
    )

    if ([string]::IsNullOrWhiteSpace($RawPath)) {
        return
    }

    foreach ($part in ($RawPath -split ';')) {
        $trimmed = $part.Trim()
        if (-not [string]::IsNullOrWhiteSpace($trimmed)) {
            Write-Output $trimmed
        }
    }
}

function Format-PathWithDirectory {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$CurrentPath,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$DirectoryToAdd
    )

    $entries = [System.Collections.Generic.List[string]]::new()
    $targetNorm = ConvertTo-NormalizedPath -PathValue $DirectoryToAdd
    $alreadyPresent = $false

    foreach ($entry in (Get-SplitPathEntry -RawPath $CurrentPath)) {
        if ((ConvertTo-NormalizedPath -PathValue $entry) -eq $targetNorm) {
            $alreadyPresent = $true
        }
        $entries.Add($entry)
    }

    if (-not $alreadyPresent) {
        $entries.Add($DirectoryToAdd.Trim().TrimEnd('\'))
    }

    return ($entries -join ';')
}

function Format-PathWithoutDirectory {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$CurrentPath,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$DirectoryToRemove
    )

    $targetNorm = ConvertTo-NormalizedPath -PathValue $DirectoryToRemove
    $remaining = @(
        Get-SplitPathEntry -RawPath $CurrentPath |
            Where-Object { (ConvertTo-NormalizedPath -PathValue $_) -ne $targetNorm }
    )

    return ($remaining -join ';')
}

function Invoke-Md2PdfInstaller {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ResolvedSourceExe,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$TargetInstallDir,

        [Parameter(Mandatory)]
        [ValidateSet('User', 'Process', 'None')]
        [string]$TargetPathScope,

        [Parameter()]
        [switch]$RemoveInstall
    )

    $destExe = Join-Path -Path $TargetInstallDir -ChildPath 'md2pdf.exe'

    if ($RemoveInstall) {
        if (Test-Path -LiteralPath $TargetInstallDir) {
            if ($PSCmdlet.ShouldProcess($TargetInstallDir, 'Remove md2pdf installation directory')) {
                Remove-Item -LiteralPath $TargetInstallDir -Recurse -Force
            }
        }

        if ($TargetPathScope -ne 'None') {
            $existingPath = [string]([Environment]::GetEnvironmentVariable('Path', $TargetPathScope))
            $updatedPath = Format-PathWithoutDirectory -CurrentPath $existingPath -DirectoryToRemove $TargetInstallDir
            if ($updatedPath -ne $existingPath) {
                if ($PSCmdlet.ShouldProcess("$TargetPathScope PATH", "Remove '$TargetInstallDir'")) {
                    [Environment]::SetEnvironmentVariable('Path', $updatedPath, $TargetPathScope)
                }
            }
        }

        Write-Information -MessageData "[OK] Uninstalled md2pdf from $TargetInstallDir" -InformationAction Continue
        return
    }

    if (-not (Test-Path -LiteralPath $ResolvedSourceExe -PathType Leaf)) {
        throw "Bundled executable not found at '$ResolvedSourceExe'. Right-click the ZIP archive -> 'Extract All...' first, then run install.bat."
    }

    if (-not (Test-Path -LiteralPath $TargetInstallDir -PathType Container)) {
        if ($PSCmdlet.ShouldProcess($TargetInstallDir, 'Create installation directory')) {
            $null = New-Item -ItemType Directory -Path $TargetInstallDir -Force
        }
    }

    if ($PSCmdlet.ShouldProcess($destExe, "Copy md2pdf files from '$ResolvedSourceExe'")) {
        Copy-Item -LiteralPath $ResolvedSourceExe -Destination $destExe -Force
        $sourceInternalDir = Join-Path -Path (Split-Path -Parent $ResolvedSourceExe) -ChildPath '_internal'
        if (Test-Path -LiteralPath $sourceInternalDir -PathType Container) {
            $destInternalDir = Join-Path -Path $TargetInstallDir -ChildPath '_internal'
            if (Test-Path -LiteralPath $destInternalDir) {
                Remove-Item -LiteralPath $destInternalDir -Recurse -Force
            }
            Copy-Item -LiteralPath $sourceInternalDir -Destination $destInternalDir -Recurse -Force
        }
        Get-ChildItem -LiteralPath $TargetInstallDir -Recurse -File -ErrorAction SilentlyContinue |
            ForEach-Object {
                Remove-Item -LiteralPath $_.FullName -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue
            }
    }

    if ($TargetPathScope -ne 'None') {
        $existingPath = [string]([Environment]::GetEnvironmentVariable('Path', $TargetPathScope))
        $updatedPath = Format-PathWithDirectory -CurrentPath $existingPath -DirectoryToAdd $TargetInstallDir
        if ($updatedPath -ne $existingPath) {
            if ($PSCmdlet.ShouldProcess("$TargetPathScope PATH", "Add '$TargetInstallDir'")) {
                [Environment]::SetEnvironmentVariable('Path', $updatedPath, $TargetPathScope)
            }
        }
    }

    $summary = @(
        ''
        '===================================================='
        '  md2pdf installed successfully!'
        '===================================================='
        "  Location : $destExe"
        ''
        '  How to use (open a NEW PowerShell or Command Prompt):'
        '    md2pdf notes.md'
        '    md2pdf notes.md --open'
        '    md2pdf notes.md --toc -o report.pdf'
        ''
    ) -join [Environment]::NewLine
    Write-Information -MessageData $summary -InformationAction Continue
}

if ($MyInvocation.InvocationName -ne '.') {
    $scriptDir = if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        $PSScriptRoot
    }
    else {
        Split-Path -Parent $MyInvocation.MyCommand.Definition
    }

    $effectiveSourceExe = if ([string]::IsNullOrWhiteSpace($SourceExe)) {
        Join-Path -Path $scriptDir -ChildPath 'md2pdf.exe'
    }
    else {
        $SourceExe
    }

    $effectiveInstallDir = if ([string]::IsNullOrWhiteSpace($InstallDir)) {
        Join-Path -Path $env:LOCALAPPDATA -ChildPath 'Programs\md2pdf'
    }
    else {
        $InstallDir
    }

    Invoke-Md2PdfInstaller `
        -ResolvedSourceExe $effectiveSourceExe `
        -TargetInstallDir $effectiveInstallDir `
        -TargetPathScope $PathScope `
        -RemoveInstall:$Uninstall `
        -WhatIf:$WhatIfPreference
}
