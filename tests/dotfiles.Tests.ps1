# Pester 5 test suite for TRXSH04 dotfiles PowerShell modules.

BeforeAll {
    $script:RepoRoot = Split-Path -Path $PSScriptRoot -Parent
    $script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $script:UserProfile = $env:USERPROFILE.TrimEnd('\')
    $script:UserProfileSlash = $script:UserProfile -replace '\\', '/'
    $script:AppData = $env:APPDATA.TrimEnd('\')
    $script:LocalAppData = $env:LOCALAPPDATA.TrimEnd('\')
    $script:NoBackup = $false
    $script:Timestamp = '20990101-000000'
    $script:BackupRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("trxsh04-pester-bk-" + [guid]::NewGuid().ToString('N'))

    . (Join-Path $script:RepoRoot 'scripts\lib\common.ps1')
    . (Join-Path $script:RepoRoot 'scripts\lib\registry.ps1')
    . (Join-Path $script:RepoRoot 'scripts\lib\rollback.ps1')
}

Describe 'Component Registry' {
    It 'returns 17 unique components' {
        $items = @(Get-DotfilesComponents)
        $keys = @(Get-ValidComponentKeys)
        $items.Count | Should -Be 17
        ($keys | Select-Object -Unique).Count | Should -Be 17
    }
}

Describe 'Placeholder & Path Templating' {
    It 'expands all placeholders including PWSH_PATH' {
        $inputTxt = '{{PYTHONW_PATH}}|{{USERPROFILE_SLASH}}|{{APPDATA}}|{{PWSH_PATH}}'
        $out = Expand-Placeholders -Content $inputTxt -PythonwPath 'C:/Py/pythonw.exe' -PwshPath 'C:\Program Files\PowerShell\7\pwsh.exe'
        $out | Should -Match '^C:/Py/pythonw\.exe\|'
        $out | Should -Match 'C:\\\\Program Files\\\\PowerShell\\\\7\\\\pwsh\.exe$'
    }

    It 'sanitizes both quoted and unquoted pwsh.exe commandlines' {
        $a = '"commandline": "C:\\Program Files\\PowerShell\\7\\pwsh.exe -NoLogo"'
        $b = '"commandline": "\"C:\\Program Files\\PowerShell\\7\\pwsh.exe\" -NoLogo"'
        Replace-PwshPathJson -Content $a | Should -Be '"commandline": "\"{{PWSH_PATH}}\" -NoLogo"'
        Replace-PwshPathJson -Content $b | Should -Be '"commandline": "\"{{PWSH_PATH}}\" -NoLogo"'
    }

    It 'detects valid and stale startup command paths' {
        Get-StartupCommandExePath -Command '"C:\Foo Bar\app.exe" -startup' | Should -Be 'C:\Foo Bar\app.exe'
        Get-StartupCommandExePath -Command 'C:\Foo\app.exe --flag' | Should -Be 'C:\Foo\app.exe'
        Test-RunStartupCommandValid -Command 'C:\DefinitelyMissingDir\nope.exe -arg' | Should -Be $false
    }
}

Describe 'Theme Palettes Schema' {
    It 'validates all themes/*.json files have required keys' {
        $files = @(Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot 'themes') -Filter '*.json')
        $files.Count | Should -BeGreaterOrEqual 5
        (Join-Path $script:RepoRoot 'themes\liquid-glass.json') | Should -Exist
        foreach ($f in $files) {
            $obj = (Read-Utf8Text -Path $f.FullName) | ConvertFrom-Json
            $obj.name | Should -Not -BeNullOrEmpty
            $obj.borderFocused | Should -Match '^#[0-9a-fA-F]{6}$'
            $obj.yasbAccent | Should -Match '^#[0-9a-fA-F]{6}$'
            $obj.terminal.background | Should -Match '^#[0-9a-fA-F]{6}$'
            $obj.fzf.fg | Should -Not -BeNullOrEmpty
            $obj.omp.'terminal-blue' | Should -Match '^#[0-9a-fA-F]{6}$'
        }
    }
}

Describe 'Backup and Rollback Round-Trip' {
    It 'restores a backed-up file and removes a newly created shortcut entry' {
        $tmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("trxsh04-rt-" + [guid]::NewGuid().ToString('N'))
        $bkBase = Join-Path $tmpRoot '.dotfiles-backup'
        $stamp = '20990101-120000'
        $script:BackupRoot = Join-Path $bkBase $stamp
        $oldProfile = $script:UserProfile
        $script:UserProfile = $tmpRoot
        try {
            New-Item -ItemType Directory -Path $tmpRoot -Force | Out-Null
            $targetFile = Join-Path $tmpRoot 'sample.conf'
            [System.IO.File]::WriteAllText($targetFile, 'ORIGINAL_CONTENT', $script:Utf8NoBom)

            Backup-Path -TargetPath $targetFile -RelativeName 'sample.conf'
            [System.IO.File]::WriteAllText($targetFile, 'MODIFIED_CONTENT', $script:Utf8NoBom)

            $fakeShortcut = Join-Path $tmpRoot 'created.lnk'
            [System.IO.File]::WriteAllText($fakeShortcut, 'FAKE_LNK', $script:Utf8NoBom)
            Record-StartupBackupEntry -Type 'Shortcut' -Path $fakeShortcut -Name 'created.lnk' -Existed $false

            Invoke-DotfilesRollback -BackupId $stamp

            [System.IO.File]::ReadAllText($targetFile, [System.Text.Encoding]::UTF8) | Should -Be 'ORIGINAL_CONTENT'
            Test-Path -LiteralPath $fakeShortcut | Should -Be $false
        } finally {
            $script:UserProfile = $oldProfile
            if (Test-Path -LiteralPath $tmpRoot) {
                Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

Describe 'Antigravity Theme Plugins' {
    It 'discovers valid theme plugins with contained assets within size caps' {
        $pluginsRoot = Join-Path $script:RepoRoot 'antigravity\plugins'
        $pluginDirs = @(Get-AntigravityThemePluginDirs -RootDir $pluginsRoot)
        $pluginDirs.Count | Should -BeGreaterOrEqual 1
        ($pluginDirs | ForEach-Object { $_.Name }) | Should -Contain 'liquid-glass'

        foreach ($pDir in $pluginDirs) {
            $manifestPath = Join-Path $pDir.FullName 'plugin.json'
            $manifestPath | Should -Exist
            $manifest = (Read-Utf8Text -Path $manifestPath) | ConvertFrom-Json
            $manifest.name | Should -Not -BeNullOrEmpty

            $pluginRootFull = [System.IO.Path]::GetFullPath($pDir.FullName).TrimEnd('\') + '\'
            $themeFiles = @(Get-ChildItem -LiteralPath (Join-Path $pDir.FullName 'themes') -File -Filter '*.json')
            $themeFiles.Count | Should -BeGreaterOrEqual 1

            foreach ($tf in $themeFiles) {
                $tObj = (Read-Utf8Text -Path $tf.FullName) | ConvertFrom-Json
                $tObj.id | Should -Not -BeNullOrEmpty
                $tObj.label | Should -Not -BeNullOrEmpty
                $tObj.mode | Should -Match '^(dark|light)$'
                $tObj.seeds.background | Should -Match '^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$'
                $tObj.seeds.foreground | Should -Match '^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$'
                $tObj.seeds.primary | Should -Match '^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$'

                if ($null -ne $tObj.wallpapers) {
                    foreach ($surface in @('home', 'chat', 'chatColumn')) {
                        if ($tObj.wallpapers.PSObject.Properties[$surface] -and $null -ne $tObj.wallpapers.$surface) {
                            $srcRel = [string]$tObj.wallpapers.$surface.src
                            $srcRel | Should -Not -BeNullOrEmpty
                            $srcRel | Should -Not -Match '(^|[\\/])\.\.([\\/]|$)'
                            $srcRel | Should -Not -Match '^[a-zA-Z]:'
                            $resolved = [System.IO.Path]::GetFullPath((Join-Path $pDir.FullName ($srcRel.Replace('/', '\'))))
                            $resolved.StartsWith($pluginRootFull, [System.StringComparison]::OrdinalIgnoreCase) | Should -Be $true
                            $resolved | Should -Exist
                            $item = Get-Item -LiteralPath $resolved
                            if ($item.Extension.ToLowerInvariant() -eq '.svg') {
                                $item.Length | Should -BeLessOrEqual 524288
                                $null = [xml](Read-Utf8Text -Path $resolved)
                            } else {
                                $item.Length | Should -BeLessOrEqual 4194304
                            }
                        }
                    }
                }
            }
        }
    }
}
