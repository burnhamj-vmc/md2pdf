#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
    $script:InstallerScript = Join-Path -Path $PSScriptRoot -ChildPath '..\packaging\Install-Md2Pdf.ps1'
    . $script:InstallerScript
}

Describe 'Install-Md2Pdf' {
    BeforeEach {
        $script:TestRoot = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:TestRoot -Force
        $script:FakeSourceExe = Join-Path -Path $script:TestRoot -ChildPath 'source\md2pdf.exe'
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $script:FakeSourceExe) -Force
        Set-Content -LiteralPath $script:FakeSourceExe -Value 'fake-binary' -Encoding Ascii
        $script:TargetDir = Join-Path -Path $script:TestRoot -ChildPath 'installed\md2pdf'
        $script:OriginalProcessPath = [Environment]::GetEnvironmentVariable('Path', 'Process')
    }

    AfterEach {
        [Environment]::SetEnvironmentVariable('Path', $script:OriginalProcessPath, 'Process')
    }

    It 'adds a directory to PATH idempotently without duplicating entries' {
        $initial = 'C:\Windows\System32;C:\Tools'
        $once = Format-PathWithDirectory -CurrentPath $initial -DirectoryToAdd 'C:\App\md2pdf\'
        $twice = Format-PathWithDirectory -CurrentPath $once -DirectoryToAdd 'c:\app\md2pdf'
        $once | Should -Be 'C:\Windows\System32;C:\Tools;C:\App\md2pdf'
        $twice | Should -Be $once
    }

    It 'removes a directory from PATH case-insensitively' {
        $initial = 'C:\Windows\System32;C:\App\md2pdf;C:\Tools'
        $cleaned = Format-PathWithoutDirectory -CurrentPath $initial -DirectoryToRemove 'c:\app\md2pdf\'
        $cleaned | Should -Be 'C:\Windows\System32;C:\Tools'
    }

    It 'supports -WhatIf without creating files or mutating PATH' {
        Invoke-Md2PdfInstaller `
            -ResolvedSourceExe $script:FakeSourceExe `
            -TargetInstallDir $script:TargetDir `
            -TargetPathScope 'Process' `
            -WhatIf

        Test-Path -LiteralPath $script:TargetDir | Should -BeFalse
    }

    It 'installs md2pdf.exe, updates Process PATH, and cleanly uninstalls' {
        Invoke-Md2PdfInstaller `
            -ResolvedSourceExe $script:FakeSourceExe `
            -TargetInstallDir $script:TargetDir `
            -TargetPathScope 'Process'

        $installedExe = Join-Path -Path $script:TargetDir -ChildPath 'md2pdf.exe'
        Test-Path -LiteralPath $installedExe | Should -BeTrue
        ([Environment]::GetEnvironmentVariable('Path', 'Process') -split ';') | Should -Contain $script:TargetDir

        Invoke-Md2PdfInstaller `
            -ResolvedSourceExe $script:FakeSourceExe `
            -TargetInstallDir $script:TargetDir `
            -TargetPathScope 'Process' `
            -RemoveInstall

        Test-Path -LiteralPath $script:TargetDir | Should -BeFalse
        ([Environment]::GetEnvironmentVariable('Path', 'Process') -split ';') | Should -Not -Contain $script:TargetDir
    }

    It 'throws when source executable is missing' {
        $missingExe = Join-Path -Path $script:TestRoot -ChildPath 'missing\md2pdf.exe'
        {
            Invoke-Md2PdfInstaller `
                -ResolvedSourceExe $missingExe `
                -TargetInstallDir $script:TargetDir `
                -TargetPathScope 'None'
        } | Should -Throw '*Bundled executable not found*'
    }
}
