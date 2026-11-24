#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
    $script:PackagingDir = Resolve-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath '..\packaging')
    $script:InstallerScript = Join-Path -Path $script:PackagingDir -ChildPath 'Install-Md2Pdf.ps1'
    $script:InstallBat = Join-Path -Path $script:PackagingDir -ChildPath 'install.bat'
    $script:UninstallBat = Join-Path -Path $script:PackagingDir -ChildPath 'uninstall.bat'
    . $script:InstallerScript
}

Describe 'Install-Md2Pdf' {
    BeforeEach {
        $script:TestRoot = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:TestRoot -Force
        $script:BundleDir = Join-Path -Path $script:TestRoot -ChildPath 'bundle'
        $null = New-Item -ItemType Directory -Path $script:BundleDir -Force
        $script:FakeSourceExe = Join-Path -Path $script:BundleDir -ChildPath 'md2pdf.exe'
        # Copy cmd.exe as a tiny valid PE binary that returns 0 on arbitrary args when invoked with /c, or copy where.exe / findstr / a valid exe!
        # Better: copy powershell-free lightweight Windows exe 'whoami.exe'? No, md2pdf.exe --help is checked by install.bat!
        # Compile a tiny C# console stub exe so "%INSTALL_DIR%\md2pdf.exe" --help returns 0 deterministically!
        $csFile = Join-Path -Path $script:TestRoot -ChildPath 'stub.cs'
        Set-Content -LiteralPath $csFile -Value 'public class P { public static int Main(string[] a) { return 0; } }' -Encoding Ascii
        Add-Type -Path $csFile -OutputAssembly $script:FakeSourceExe -OutputType ConsoleApplication

        Copy-Item -LiteralPath $script:InstallerScript -Destination $script:BundleDir -Force
        Copy-Item -LiteralPath $script:InstallBat -Destination $script:BundleDir -Force
        Copy-Item -LiteralPath $script:UninstallBat -Destination $script:BundleDir -Force

        # Stamp Mark-of-the-Web (ZoneId=3) on all extracted files to simulate downloading from Teams/Slack/Browser
        foreach ($f in (Get-ChildItem -LiteralPath $script:BundleDir -File)) {
            Set-Content -LiteralPath $f.FullName -Stream 'Zone.Identifier' -Value "[ZoneTransfer]`r`nZoneId=3"
        }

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

    It 'handles empty or null existing PATH cleanly' {
        $added = Format-PathWithDirectory -CurrentPath '' -DirectoryToAdd 'C:\App\md2pdf'
        $added | Should -Be 'C:\App\md2pdf'
    }

    It 'removes a directory from PATH case-insensitively' {
        $initial = 'C:\Windows\System32;C:\App\md2pdf;C:\Tools'
        $cleaned = Format-PathWithoutDirectory -CurrentPath $initial -DirectoryToRemove 'c:\app\md2pdf\'
        $cleaned | Should -Be 'C:\Windows\System32;C:\Tools'
    }

    It 'runs Install-Md2Pdf.ps1 out-of-process via powershell.exe -File without crashing on default SourceExe' {
        $bundledPs1 = Join-Path -Path $script:BundleDir -ChildPath 'Install-Md2Pdf.ps1'
        $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bundledPs1 -InstallDir $script:TargetDir -PathScope None 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $out
        Test-Path -LiteralPath (Join-Path -Path $script:TargetDir -ChildPath 'md2pdf.exe') | Should -BeTrue
    }

    It 'runs install.bat and uninstall.bat out-of-process via cmd.exe with Mark-of-the-Web' {
        $bundledBat = Join-Path -Path $script:BundleDir -ChildPath 'install.bat'
        $bundledUninstall = Join-Path -Path $script:BundleDir -ChildPath 'uninstall.bat'

        $env:MD2PDF_INSTALL_DIR = $script:TargetDir
        $env:MD2PDF_PATH_SCOPE = 'None'
        $env:MD2PDF_NO_PAUSE = '1'
        try {
            $batOut = & cmd.exe /c "`"$bundledBat`"" 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $batOut
            $installedExe = Join-Path -Path $script:TargetDir -ChildPath 'md2pdf.exe'
            Test-Path -LiteralPath $installedExe | Should -BeTrue

            # Verify Zone.Identifier Mark-of-the-Web was stripped from installed md2pdf.exe
            $zone = Get-Item -LiteralPath $installedExe -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue
            $zone | Should -BeNullOrEmpty

            $unOut = & cmd.exe /c "`"$bundledUninstall`"" 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $unOut
            Test-Path -LiteralPath $installedExe | Should -BeFalse
        }
        finally {
            Remove-Item Env:\MD2PDF_INSTALL_DIR -ErrorAction SilentlyContinue
            Remove-Item Env:\MD2PDF_PATH_SCOPE -ErrorAction SilentlyContinue
            Remove-Item Env:\MD2PDF_NO_PAUSE -ErrorAction SilentlyContinue
        }
    }

    It 'fails with clear guidance when install.bat is double-clicked inside an unextracted ZIP' {
        $lonelyDir = Join-Path -Path $script:TestRoot -ChildPath 'unextracted-zip-temp'
        $null = New-Item -ItemType Directory -Path $lonelyDir -Force
        Copy-Item -LiteralPath $script:InstallBat -Destination $lonelyDir -Force

        $env:MD2PDF_NO_PAUSE = '1'
        try {
            $out = & cmd.exe /c "`"$lonelyDir\install.bat`"" 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 1
            $out | Should -Match 'Extract All'
        }
        finally {
            Remove-Item Env:\MD2PDF_NO_PAUSE -ErrorAction SilentlyContinue
        }
    }
}
