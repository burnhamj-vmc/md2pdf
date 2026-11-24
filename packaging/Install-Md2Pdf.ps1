#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$SourceExe = (Join-Path -Path $PSScriptRoot -ChildPath 'md2pdf.exe'),

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$InstallDir = (Join-Path -Path $env:LOCALAPPDATA -ChildPath 'Programs\md2pdf'),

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
            $existingPath = [Environment]::GetEnvironmentVariable('Path', $TargetPathScope)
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
        throw "Bundled executable not found at '$ResolvedSourceExe'. Make sure you extracted the entire ZIP folder before running install.bat."
    }

    if (-not (Test-Path -LiteralPath $TargetInstallDir -PathType Container)) {
        if ($PSCmdlet.ShouldProcess($TargetInstallDir, 'Create installation directory')) {
            $null = New-Item -ItemType Directory -Path $TargetInstallDir -Force
        }
    }

    if ($PSCmdlet.ShouldProcess($destExe, "Copy md2pdf.exe from '$ResolvedSourceExe'")) {
        Copy-Item -LiteralPath $ResolvedSourceExe -Destination $destExe -Force
    }

    if ($TargetPathScope -ne 'None') {
        $existingPath = [Environment]::GetEnvironmentVariable('Path', $TargetPathScope)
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
    Invoke-Md2PdfInstaller `
        -ResolvedSourceExe $SourceExe `
        -TargetInstallDir $InstallDir `
        -TargetPathScope $PathScope `
        -RemoveInstall:$Uninstall `
        -WhatIf:$WhatIfPreference
}
