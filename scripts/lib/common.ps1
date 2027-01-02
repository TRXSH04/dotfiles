# Shared pure-ASCII helpers for TRXSH04 dotfiles (install.ps1, export.ps1, sync.ps1)
# Compatible with Windows PowerShell 5.1 and PowerShell 7+.

if ($null -eq $Utf8NoBom) {
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
}
if ([string]::IsNullOrWhiteSpace($UserProfile)) {
    $UserProfile = $env:USERPROFILE.TrimEnd('\')
}
if ([string]::IsNullOrWhiteSpace($UserProfileSlash)) {
    $UserProfileSlash = $UserProfile -replace '\\', '/'
}
if ([string]::IsNullOrWhiteSpace($AppData)) {
    $AppData = $env:APPDATA.TrimEnd('\')
}
if ([string]::IsNullOrWhiteSpace($LocalAppData)) {
    $LocalAppData = $env:LOCALAPPDATA.TrimEnd('\')
}

function Write-Utf8NoBom {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )
    $dir = Split-Path -Path $Path -Parent
    if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)
}

function Read-Utf8Text {
    param([Parameter(Mandatory = $true)][string]$Path)
    return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
}

function ConvertFrom-JsonArray {
    param([Parameter(Mandatory = $true)][string]$JsonText)
    $parsed = $JsonText | ConvertFrom-Json
    if ($null -eq $parsed) { return @() }
    if ($parsed -is [System.Array]) {
        return $parsed
    }
    return ,@($parsed)
}

function Ensure-Dir {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Copy-DirContentsSafe {
    param(
        [Parameter(Mandatory = $true)][string]$SourceDir,
        [Parameter(Mandatory = $true)][string]$DestinationDir
    )
    Ensure-Dir -Path $DestinationDir
    foreach ($entry in @(Get-ChildItem -LiteralPath $SourceDir -Force -ErrorAction SilentlyContinue)) {
        Copy-Item -LiteralPath $entry.FullName -Destination $DestinationDir -Recurse -Force -ErrorAction Stop
    }
}

function Format-ByteSize {
    param([long]$Bytes)
    if ($Bytes -ge 1MB) {
        return ('{0:N1} MB' -f ($Bytes / 1MB))
    }
    return ('{0:N0} KB' -f [Math]::Max(0, [Math]::Round($Bytes / 1KB)))
}

function Test-IsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-ExcludedFlowPlugins {
    return @(
        'Flow.GeminiActions',
        'AI Assistant for Gemini',
        'Flow.Launcher.Plugin.Todos'
    )
}

function Get-FlowExplorerSettingsSpec {
    param([object]$EverythingInstalledPath = $null)
    return @(
        @{ Name = 'IndexSearchEngine'; Value = 0 },
        @{ Name = 'PathEnumerationEngine'; Value = 1 },
        @{ Name = 'ContentSearchEngine'; Value = 1 },
        @{ Name = 'EverythingEnabled'; Value = $true },
        @{ Name = 'WarnWindowsSearchServiceOff'; Value = $true },
        @{ Name = 'EverythingInstalledPath'; Value = $EverythingInstalledPath }
    )
}

function Replace-UserPathsSlash {
    param([Parameter(Mandatory = $true)][string]$Content)

    $pythonwPattern = '(?i)' + [regex]::Escape($UserProfileSlash) + '/AppData/Local/(?:Programs/)?Python/[^\r\n"''` ]*pythonw\.exe'
    $result = [regex]::Replace($Content, $pythonwPattern, '{{PYTHONW_PATH}}')

    $genericPythonwPattern = '(?i)[A-Za-z]:/Users/[^/\r\n"''`]+/AppData/Local/(?:Programs/)?Python/[^\r\n"''` ]*pythonw\.exe'
    $result = [regex]::Replace($result, $genericPythonwPattern, '{{PYTHONW_PATH}}')

    $profilePattern = '(?i)' + [regex]::Escape($UserProfileSlash)
    $result = [regex]::Replace($result, $profilePattern, '{{USERPROFILE_SLASH}}')

    $localAppDataSlash = $LocalAppData -replace '\\', '/'
    if ($localAppDataSlash -match '(?i)^[A-Za-z]:/Users/') {
        $localPattern = '(?i)' + [regex]::Escape($localAppDataSlash)
        $result = [regex]::Replace($result, $localPattern, '{{USERPROFILE_SLASH}}/AppData/Local')
    }

    return $result
}

function Replace-AppDataPaths {
    param([Parameter(Mandatory = $true)][string]$Content)

    $genericPattern = '(?i)[A-Za-z]:\\Users\\[^\\\r\n]+\\AppData\\Roaming'
    $result = [regex]::Replace($Content, $genericPattern, '{{APPDATA}}')

    $exactPattern = '(?i)' + [regex]::Escape($AppData)
    $result = [regex]::Replace($result, $exactPattern, '{{APPDATA}}')

    return $result
}

function Replace-UserPathsJson {
    param([Parameter(Mandatory = $true)][string]$Content)

    $userProfileJson = $UserProfile.Replace('\', '\\')
    $genericPattern = '(?i)[A-Za-z]:\\\\Users\\\\[^\\\\"\r\n]+'
    $result = [regex]::Replace($Content, $genericPattern, '{{USERPROFILE_JSON}}')

    $exactPattern = '(?i)' + [regex]::Escape($userProfileJson)
    $result = [regex]::Replace($result, $exactPattern, '{{USERPROFILE_JSON}}')

    return $result
}

function Replace-PwshPathJson {
    param([Parameter(Mandatory = $true)][string]$Content)
    $pwshCmdPattern = '(?i)("commandline"\s*:\s*")(?:\\")?[^"\r\n]*pwsh\.exe(?:\\")?([^"\r\n]*")'
    return [regex]::Replace($Content, $pwshCmdPattern, '${1}\"{{PWSH_PATH}}\"${2}')
}

function Expand-Placeholders {
    param(
        [Parameter(Mandatory = $true)][string]$Content,
        [Parameter(Mandatory = $true)][string]$PythonwPath,
        [string]$PwshPath = ''
    )
    $userProfileJson = $UserProfile.Replace('\', '\\')
    $pwshJson = if (-not [string]::IsNullOrWhiteSpace($PwshPath)) {
        $PwshPath.Replace('\', '\\')
    } else {
        'pwsh.exe'
    }
    $result = $Content.Replace('{{PYTHONW_PATH}}', $PythonwPath)
    $result = $result.Replace('{{USERPROFILE_SLASH}}', $UserProfileSlash)
    $result = $result.Replace('{{USERPROFILE_JSON}}', $userProfileJson)
    $result = $result.Replace('{{APPDATA}}', $AppData)
    $result = $result.Replace('{{PWSH_PATH}}', $pwshJson)
    return $result
}

function Backup-Path {
    param(
        [Parameter(Mandatory = $true)][string]$TargetPath,
        [Parameter(Mandatory = $true)][string]$RelativeName
    )
    if ($NoBackup) { return }
    if (-not (Test-Path -LiteralPath $TargetPath)) { return }

    $dest = Join-Path $BackupRoot $RelativeName
    $destParent = Split-Path -Path $dest -Parent
    Ensure-Dir -Path $destParent

    $isDir = Test-Path -LiteralPath $TargetPath -PathType Container
    if ($isDir) {
        if (Test-Path -LiteralPath $dest) {
            Remove-Item -LiteralPath $dest -Recurse -Force
        }
        Copy-Item -LiteralPath $TargetPath -Destination $dest -Recurse -Force
    } else {
        Copy-Item -LiteralPath $TargetPath -Destination $dest -Force
    }

    try {
        $manifestPath = Join-Path $BackupRoot 'manifest.json'
        $entries = New-Object System.Collections.Generic.List[object]
        if (Test-Path -LiteralPath $manifestPath) {
            $existing = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $manifestPath))
            foreach ($ex in $existing) {
                if ($null -ne $ex -and ([string]$ex.RelativeName) -ne $RelativeName) {
                    [void]$entries.Add($ex)
                }
            }
        }
        [void]$entries.Add([PSCustomObject]@{
            RelativeName = $RelativeName
            TargetPath   = $TargetPath
            IsDir        = [bool]$isDir
        })
        $json = ConvertTo-Json -InputObject @($entries.ToArray()) -Depth 5
        Write-Utf8NoBom -Path $manifestPath -Content $json
    } catch { }
}

function Record-StartupBackupEntry {
    param(
        [Parameter(Mandatory = $true)][ValidateSet('RunValue', 'Shortcut')][string]$Type,
        [Parameter(Mandatory = $true)][string]$Path,
        [string]$Name = '',
        [bool]$Existed = $false,
        [object]$Value = $null,
        [string]$ValueType = 'String'
    )
    if ($NoBackup) { return }
    if ([string]::IsNullOrWhiteSpace($BackupRoot)) { return }
    try {
        $snapPath = Join-Path $BackupRoot 'startup-backup.json'
        $entries = New-Object System.Collections.Generic.List[object]
        if (Test-Path -LiteralPath $snapPath) {
            $existing = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $snapPath))
            foreach ($ex in $existing) {
                if ($null -eq $ex) { continue }
                if (([string]$ex.Type -eq $Type) -and ([string]$ex.Path -ieq $Path) -and ([string]$ex.Name -ieq $Name)) {
                    continue
                }
                [void]$entries.Add($ex)
            }
        }
        [void]$entries.Add([PSCustomObject]@{
            Type      = $Type
            Path      = $Path
            Name      = $Name
            Existed   = [bool]$Existed
            Value     = $Value
            ValueType = $ValueType
        })
        Write-Utf8NoBom -Path $snapPath -Content (ConvertTo-Json -InputObject @($entries.ToArray()) -Depth 5)
    } catch { }
}

function Get-StartupCommandExePath {
    param([string]$Command)
    if ([string]::IsNullOrWhiteSpace($Command)) { return '' }
    $trimmed = $Command.Trim()
    if ($trimmed -match '^"([^"]+)"') {
        return $Matches[1].Trim()
    }
    if ($trimmed -match '(?i)^(.+?\.exe)(?:\s|$)') {
        return $Matches[1].Trim()
    }
    $first = ($trimmed -split '\s+')[0]
    return $first.Trim()
}

function Test-RunStartupCommandValid {
    param([string]$Command)
    $exe = Get-StartupCommandExePath -Command $Command
    if ([string]::IsNullOrWhiteSpace($exe)) { return $false }
    $expanded = [Environment]::ExpandEnvironmentVariables($exe)
    if (Test-Path -LiteralPath $expanded -PathType Leaf) {
        return $true
    }
    if ($expanded -notmatch '[\\/]') {
        return ($null -ne (Get-Command $expanded -ErrorAction SilentlyContinue | Select-Object -First 1))
    }
    return $false
}

function Test-RunStartupRegistered {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [string[]]$AltNames = @()
    )
    $namesToCheck = @($Name) + @($AltNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $keys = @(
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    )
    foreach ($n in $namesToCheck) {
        foreach ($rk in $keys) {
            try {
                $prop = Get-ItemProperty -Path $rk -Name $n -ErrorAction SilentlyContinue
                if ($null -ne $prop) {
                    $val = [string]$prop.$n
                    if (Test-RunStartupCommandValid -Command $val) {
                        return $true
                    }
                }
            } catch { }
        }
    }
    return $false
}

function Register-RunStartup {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Command,
        [string[]]$AltNames = @()
    )
    if (Test-RunStartupRegistered -Name $Name -AltNames $AltNames) {
        return $false
    }
    try {
        $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
        if (-not (Test-Path -LiteralPath $runKey)) {
            New-Item -Path $runKey -Force | Out-Null
        }
        $existed = $false
        $origVal = $null
        $origType = 'String'
        try {
            $item = Get-Item -LiteralPath $runKey -ErrorAction Stop
            if ($item.GetValueNames() -contains $Name) {
                $existed = $true
                $origVal = $item.GetValue($Name)
                $kind = $item.GetValueKind($Name)
                if ($null -ne $kind) { $origType = $kind.ToString() }
            }
        } catch { }
        Record-StartupBackupEntry -Type 'RunValue' -Path $runKey -Name $Name -Existed $existed -Value $origVal -ValueType $origType
        Set-ItemProperty -Path $runKey -Name $Name -Value $Command -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

function Find-PythonExe {
    $candidates = New-Object System.Collections.Generic.List[string]
    $cmd = Get-Command python.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        [void]$candidates.Add($cmd.Source)
    }
    $localPy = Join-Path $env:LOCALAPPDATA 'Python\bin\python.exe'
    if (Test-Path -LiteralPath $localPy) {
        [void]$candidates.Add($localPy)
    }
    $progPyDir = Join-Path $env:LOCALAPPDATA 'Programs\Python'
    if (Test-Path -LiteralPath $progPyDir) {
        $progPy = @(Get-ChildItem -LiteralPath $progPyDir -Directory -Filter 'Python3*' -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending)
        foreach ($d in $progPy) {
            $exe = Join-Path $d.FullName 'python.exe'
            if (Test-Path -LiteralPath $exe) {
                [void]$candidates.Add($exe)
            }
        }
    }

    foreach ($p in $candidates) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        if ($p -match '(?i)\\Microsoft\\WindowsApps\\python\.exe$') { continue }
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $p --version 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0) {
                return $p
            }
        } catch {
            continue
        } finally {
            $ErrorActionPreference = $prev
        }
    }
    return $null
}

function Detect-PythonwPath {
    $pyExe = Find-PythonExe
    if ($null -ne $pyExe) {
        $sibPyw = Join-Path (Split-Path -Path $pyExe -Parent) 'pythonw.exe'
        if (Test-Path -LiteralPath $sibPyw) {
            return ($sibPyw -replace '\\', '/')
        }
    }
    $localPy = Join-Path $env:LOCALAPPDATA 'Python\bin\pythonw.exe'
    if (Test-Path -LiteralPath $localPy) {
        return ($localPy -replace '\\', '/')
    }
    $cmd = Get-Command pythonw.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        if ($cmd.Source -notmatch '(?i)\\Microsoft\\WindowsApps\\pythonw\.exe$') {
            return ($cmd.Source -replace '\\', '/')
        }
    }
    return "$UserProfileSlash/AppData/Local/Python/bin/pythonw.exe"
}

function Find-CargoExe {
    $cmd = Get-Command cargo.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $fallback = Join-Path $UserProfile '.cargo\bin\cargo.exe'
    if (Test-Path -LiteralPath $fallback) {
        return $fallback
    }
    return $null
}

function Find-OhMyPoshExe {
    $cmd = Get-Command oh-my-posh -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\oh-my-posh\bin\oh-my-posh.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\oh-my-posh.exe')
    )
    foreach ($p in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) {
            return $p
        }
    }
    return $null
}

function Find-PwshExe {
    $pfPwsh = Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'
    if (-not [string]::IsNullOrWhiteSpace($pfPwsh) -and (Test-Path -LiteralPath $pfPwsh)) {
        return $pfPwsh
    }
    $cmd = Get-Command pwsh.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\Microsoft.PowerShell_8wekyb3d8bbwe\pwsh.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe')
    )
    foreach ($p in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) {
            return $p
        }
    }
    return $null
}

function Find-ZenExe {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'Zen Browser\zen.exe'),
        (Join-Path $env:LOCALAPPDATA 'Zen Browser\zen.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Zen Browser\zen.exe')
    )
    if (-not [string]::IsNullOrWhiteSpace(${env:ProgramFiles(x86)})) {
        $candidates += (Join-Path ${env:ProgramFiles(x86)} 'Zen Browser\zen.exe')
    }
    foreach ($p in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) {
            return $p
        }
    }
    $cmd = Get-Command zen.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    return $null
}

function Find-ZenProfileDir {
    param([switch]$AllowFallback)

    $zenRoot = Join-Path $AppData 'zen'
    $profilesIni = Join-Path $zenRoot 'profiles.ini'
    if (Test-Path -LiteralPath $profilesIni) {
        $iniLines = [System.IO.File]::ReadAllLines($profilesIni, [System.Text.Encoding]::UTF8)
        $section = ''
        $installDefault = $null
        $profilePath = $null
        $profileIsRel = $true
        $profileIsDefault = $false
        $defaultProfilePath = $null
        $firstProfilePath = $null

        foreach ($rawLine in $iniLines) {
            $line = $rawLine.Trim()
            if ($line -match '^\[(.+)\]$') {
                if (-not [string]::IsNullOrWhiteSpace($profilePath)) {
                    $resolvedPath = if ($profileIsRel) {
                        Join-Path $zenRoot ($profilePath -replace '/', '\')
                    } else {
                        $profilePath
                    }
                    if ($null -eq $firstProfilePath) {
                        $firstProfilePath = $resolvedPath
                    }
                    if ($profileIsDefault -and $null -eq $defaultProfilePath) {
                        $defaultProfilePath = $resolvedPath
                    }
                }
                $section = $Matches[1]
                $profilePath = $null
                $profileIsRel = $true
                $profileIsDefault = $false
                continue
            }
            if ($section -like 'Install*' -and $line -match '^Default=(.+)$') {
                if ($null -eq $installDefault) {
                    $installDefault = Join-Path $zenRoot ($Matches[1].Trim() -replace '/', '\')
                }
            } elseif ($section -like 'Profile*') {
                if ($line -match '^Path=(.+)$') {
                    $profilePath = $Matches[1].Trim()
                } elseif ($line -match '^IsRelative=(\d+)$') {
                    $profileIsRel = ($Matches[1] -eq '1')
                } elseif ($line -match '^Default=1$') {
                    $profileIsDefault = $true
                }
            }
        }
        if (-not [string]::IsNullOrWhiteSpace($profilePath)) {
            $resolvedPath = if ($profileIsRel) {
                Join-Path $zenRoot ($profilePath -replace '/', '\')
            } else {
                $profilePath
            }
            if ($null -eq $firstProfilePath) {
                $firstProfilePath = $resolvedPath
            }
            if ($profileIsDefault -and $null -eq $defaultProfilePath) {
                $defaultProfilePath = $resolvedPath
            }
        }

        if ($null -ne $installDefault -and (Test-Path -LiteralPath $installDefault)) {
            return $installDefault
        }
        if ($null -ne $defaultProfilePath -and (Test-Path -LiteralPath (Join-Path $defaultProfilePath 'prefs.js'))) {
            return $defaultProfilePath
        }
        if ($null -ne $firstProfilePath -and (Test-Path -LiteralPath (Join-Path $firstProfilePath 'prefs.js'))) {
            return $firstProfilePath
        }
    }

    $profilesDir = Join-Path $zenRoot 'Profiles'
    if (Test-Path -LiteralPath $profilesDir) {
        $withPrefs = @(Get-ChildItem -LiteralPath $profilesDir -Directory -ErrorAction SilentlyContinue |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'prefs.js') } |
            Sort-Object { (Get-Item -LiteralPath (Join-Path $_.FullName 'prefs.js')).LastWriteTime } -Descending)
        if ($withPrefs.Count -gt 0) {
            return $withPrefs[0].FullName
        }
        if ($AllowFallback) {
            $fallback = Get-ChildItem -LiteralPath $profilesDir -Directory -Filter '*.Default*' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -ne $fallback) {
                return $fallback.FullName
            }
            $anyProfile = Get-ChildItem -LiteralPath $profilesDir -Directory -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -ne $anyProfile) {
                return $anyProfile.FullName
            }
        }
    }
    return $null
}

function Find-BtopConfigDir {
    $lhmDir = Join-Path $env:LOCALAPPDATA 'Programs\btop4win'
    if (Test-Path -LiteralPath $lhmDir) {
        return $lhmDir
    }
    $scoopPersist = Join-Path $UserProfile 'scoop\persist\btop'
    if (Test-Path -LiteralPath $scoopPersist) {
        return $scoopPersist
    }
    $scoopCurrent = Join-Path $UserProfile 'scoop\apps\btop\current'
    if (Test-Path -LiteralPath $scoopCurrent) {
        return $scoopCurrent
    }
    $wingetRoots = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'),
        (Join-Path $env:ProgramFiles 'WinGet\Packages')
    )
    foreach ($wingetPkgs in $wingetRoots) {
        if (-not [string]::IsNullOrWhiteSpace($wingetPkgs) -and (Test-Path -LiteralPath $wingetPkgs)) {
            $exe = Get-ChildItem -LiteralPath $wingetPkgs -Directory -Filter 'aristocratos.btop4win*' -ErrorAction SilentlyContinue |
                ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Include 'btop4win.exe', 'btop.exe' -ErrorAction SilentlyContinue } |
                Select-Object -First 1
            if ($null -ne $exe) {
                return $exe.DirectoryName
            }
        }
    }
    foreach ($cmdName in @('btop4win.exe', 'btop.exe')) {
        $cmd = Get-Command $cmdName -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
            $dir = Split-Path -Path $cmd.Source -Parent
            if ($dir -notmatch '(?i)(scoop\\shims|WinGet\\Links)$') {
                return $dir
            }
            try {
                $item = Get-Item -LiteralPath $cmd.Source -ErrorAction Stop
                if ($null -ne $item.Target -and @($item.Target).Count -gt 0) {
                    $resolved = [string](@($item.Target)[0])
                    if (Test-Path -LiteralPath $resolved) {
                        return (Split-Path -Path $resolved -Parent)
                    }
                }
            } catch {
                continue
            }
        }
    }
    return $null
}

function Find-BtopConfigFile {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\btop4win\btop.conf'),
        (Join-Path $UserProfile 'scoop\persist\btop\btop.conf'),
        (Join-Path $UserProfile 'scoop\apps\btop\current\btop.conf'),
        (Join-Path $UserProfile '.config\btop\btop.conf')
    )
    foreach ($p in $candidates) {
        if (Test-Path -LiteralPath $p) {
            return $p
        }
    }
    $dir = Find-BtopConfigDir
    if ($null -ne $dir) {
        $cfg = Join-Path $dir 'btop.conf'
        if (Test-Path -LiteralPath $cfg) {
            return $cfg
        }
    }
    return $null
}

function Find-SpicetifyExe {
    $cmd = Get-Command spicetify -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'spicetify\spicetify.exe'),
        (Join-Path $UserProfile 'spicetify-cli\spicetify.exe')
    )
    foreach ($p in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) {
            return $p
        }
    }
    return $null
}

function Find-EverythingExe {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'Everything\Everything.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Everything\Everything.exe')
    )
    foreach ($p in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) {
            return $p
        }
    }
    $cmd = Get-Command Everything.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    return $null
}

function Find-FlowLauncherExe {
    $flRoot = Join-Path $env:LOCALAPPDATA 'FlowLauncher'
    $direct = Join-Path $flRoot 'Flow.Launcher.exe'
    if (Test-Path -LiteralPath $direct) {
        return $direct
    }
    if (Test-Path -LiteralPath $flRoot) {
        $appDirs = @(Get-ChildItem -LiteralPath $flRoot -Directory -Filter 'app-*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
        foreach ($d in $appDirs) {
            $exe = Join-Path $d.FullName 'Flow.Launcher.exe'
            if (Test-Path -LiteralPath $exe) {
                return $exe
            }
        }
    }
    $cmd = Get-Command Flow.Launcher.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    return $null
}

function Test-AntigravityInstalled {
    return (
        (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\Antigravity\Antigravity.exe')) -or
        (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'agy\bin\agy.exe')) -or
        ($null -ne (Get-Command agy -ErrorAction SilentlyContinue | Select-Object -First 1))
    )
}

function Get-AntigravityThemePluginDirs {
    param([Parameter(Mandatory = $true)][string]$RootDir)
    if (-not (Test-Path -LiteralPath $RootDir)) { return @() }
    $result = New-Object System.Collections.Generic.List[object]
    $dirs = @(Get-ChildItem -LiteralPath $RootDir -Directory -ErrorAction SilentlyContinue | Sort-Object Name)
    foreach ($d in $dirs) {
        $manifestPath = Join-Path $d.FullName 'plugin.json'
        $themesDir = Join-Path $d.FullName 'themes'
        if ((Test-Path -LiteralPath $manifestPath) -and (Test-Path -LiteralPath $themesDir)) {
            $themeFiles = @(Get-ChildItem -LiteralPath $themesDir -File -Filter '*.json' -ErrorAction SilentlyContinue)
            if ($themeFiles.Count -gt 0) {
                [void]$result.Add($d)
            }
        }
    }
    return @($result.ToArray())
}

function Copy-AntigravityThemePlugin {
    param(
        [Parameter(Mandatory = $true)][string]$SrcDir,
        [Parameter(Mandatory = $true)][string]$DstDir
    )
    if (Test-Path -LiteralPath $DstDir) {
        Remove-Item -LiteralPath $DstDir -Recurse -Force
    }
    Ensure-Dir -Path $DstDir

    $manifestSrc = Join-Path $SrcDir 'plugin.json'
    if (Test-Path -LiteralPath $manifestSrc) {
        Write-Utf8NoBom -Path (Join-Path $DstDir 'plugin.json') -Content (Read-Utf8Text -Path $manifestSrc)
    }

    $themesSrc = Join-Path $SrcDir 'themes'
    if (Test-Path -LiteralPath $themesSrc) {
        $themesDst = Join-Path $DstDir 'themes'
        Ensure-Dir -Path $themesDst
        $themeFiles = @(Get-ChildItem -LiteralPath $themesSrc -File -Filter '*.json' -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike '*.bak' } | Sort-Object Name)
        foreach ($tf in $themeFiles) {
            Write-Utf8NoBom -Path (Join-Path $themesDst $tf.Name) -Content (Read-Utf8Text -Path $tf.FullName)
        }
    }

    $assetsSrc = Join-Path $SrcDir 'assets'
    if (Test-Path -LiteralPath $assetsSrc) {
        $assetsDst = Join-Path $DstDir 'assets'
        Ensure-Dir -Path $assetsDst
        $assetPrefix = $assetsSrc.TrimEnd('\') + '\'
        $assetFiles = @(Get-ChildItem -LiteralPath $assetsSrc -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike '*.bak' } | Sort-Object FullName)
        foreach ($af in $assetFiles) {
            $rel = $af.FullName.Substring($assetPrefix.Length)
            $dstFile = Join-Path $assetsDst $rel
            Ensure-Dir -Path (Split-Path -Path $dstFile -Parent)
            if ($af.Extension.ToLowerInvariant() -eq '.svg') {
                Write-Utf8NoBom -Path $dstFile -Content (Read-Utf8Text -Path $af.FullName)
            } else {
                Copy-Item -LiteralPath $af.FullName -Destination $dstFile -Force
            }
        }
    }
}

function Test-ZapFastInstalled {
    return (
        (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\ZapFast\zapfast.exe')) -or
        (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'ZapFast\zapfast.exe')) -or
        ($null -ne (Get-Command zapfast.exe -ErrorAction SilentlyContinue | Select-Object -First 1))
    )
}

function Get-MissingFlowLauncherPlugins {
    param(
        [Parameter(Mandatory = $true)][string]$PluginsManifestPath,
        [Parameter(Mandatory = $true)][string]$FlowDstDir
    )
    if (-not (Test-Path -LiteralPath $PluginsManifestPath)) { return @() }
    $pluginList = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $PluginsManifestPath))
    if ($pluginList.Count -eq 0) { return @() }

    $dstPluginsRoot = Join-Path $FlowDstDir 'Plugins'
    $installedIds = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    if (Test-Path -LiteralPath $dstPluginsRoot) {
        foreach ($pDir in @(Get-ChildItem -LiteralPath $dstPluginsRoot -Directory -ErrorAction SilentlyContinue)) {
            $metaPath = Join-Path $pDir.FullName 'plugin.json'
            if (Test-Path -LiteralPath $metaPath) {
                try {
                    $meta = (Read-Utf8Text -Path $metaPath) | ConvertFrom-Json
                    if (-not [string]::IsNullOrWhiteSpace($meta.ID)) {
                        [void]$installedIds.Add([string]$meta.ID)
                    }
                } catch { }
            }
        }
    }

    return @($pluginList | Where-Object { -not $installedIds.Contains([string]$_.ID) })
}

function Test-JetBrainsNerdFontInstalled {
    $fontDirs = @(
        (Join-Path $env:WINDIR 'Fonts'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts')
    )
    foreach ($dir in $fontDirs) {
        if (Test-Path -LiteralPath $dir) {
            $match = Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '(?i)JetBrainsMono.*Nerd' } |
                Select-Object -First 1
            if ($null -ne $match) { return $true }
        }
    }
    return $false
}

function Test-PyQt6Installed {
    $pyExe = Find-PythonExe
    if ($null -eq $pyExe) {
        return $false
    }
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $pyExe -c 'import PyQt6' 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Test-WingetPackageInstalled {
    param([Parameter(Mandatory = $true)][string]$Id)
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { return $false }
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = winget list --id $Id -e --accept-source-agreements 2>$null
        return ($LASTEXITCODE -eq 0 -and ($output -join "`n") -match [regex]::Escape($Id))
    } catch {
        return $false
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Refresh-SessionPath {
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $parts = New-Object System.Collections.Generic.List[string]
    $rawSources = @(
        [Environment]::GetEnvironmentVariable('Path', 'Machine'),
        [Environment]::GetEnvironmentVariable('Path', 'User'),
        $env:PATH,
        (Join-Path $UserProfile '.cargo\bin'),
        (Join-Path $env:LOCALAPPDATA 'Python\bin'),
        (Join-Path $env:LOCALAPPDATA 'Programs\oh-my-posh\bin'),
        (Join-Path $env:LOCALAPPDATA 'Programs\btop4win'),
        (Join-Path $env:LOCALAPPDATA 'spicetify'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'),
        (Join-Path $env:ProgramFiles 'WinGet\Links')
    )
    foreach ($src in $rawSources) {
        if ([string]::IsNullOrWhiteSpace($src)) { continue }
        foreach ($entry in ($src -split ';')) {
            $trimmed = $entry.Trim().TrimEnd('\')
            if ([string]::IsNullOrWhiteSpace($trimmed)) { continue }
            if ($seen.Add($trimmed)) {
                [void]$parts.Add($trimmed)
            }
        }
    }
    $env:PATH = $parts -join ';'
}

function Get-MachineProfile {
    $hasBattery = $false
    $totalRamGB = 16
    $monitorCount = 1
    try {
        $bat = Get-CimInstance -ClassName Win32_Battery -ErrorAction Stop
        $hasBattery = ($null -ne $bat -and @($bat).Count -gt 0)
    } catch { }
    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ($null -ne $cs -and $cs.TotalPhysicalMemory -gt 0) {
            $totalRamGB = [int][Math]::Round($cs.TotalPhysicalMemory / 1GB)
        }
    } catch { }
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $screens = [System.Windows.Forms.Screen]::AllScreens
        if ($null -ne $screens -and $screens.Count -gt 0) {
            $monitorCount = $screens.Count
        }
    } catch { }
    return [PSCustomObject]@{
        HasBattery   = $hasBattery
        TotalRamGB   = $totalRamGB
        MonitorCount = $monitorCount
    }
}

function Test-CanAnimate {
    if ($script:SkipAnimations) { return $false }
    try {
        return (-not [Console]::IsOutputRedirected)
    } catch {
        return $false
    }
}

function Test-CanUseTui {
    try {
        return ((-not [Console]::IsOutputRedirected) -and (-not [Console]::IsInputRedirected))
    } catch {
        return $false
    }
}

function Show-PacmanBar {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [int]$Percent = 0,
        [int]$Frame = 0,
        [string]$Suffix = '',
        [switch]$Indeterminate,
        [switch]$Done
    )
    if ($Percent -lt 0) { $Percent = 0 }
    if ($Percent -gt 100) { $Percent = 100 }

    $canAnimate = Test-CanAnimate
    if (-not $canAnimate) {
        if ($Done) {
            if ([string]::IsNullOrWhiteSpace($Suffix)) {
                Write-Host "  $Label ... 100%" -ForegroundColor Green
            } else {
                Write-Host "  $Label ... $Suffix" -ForegroundColor Green
            }
        }
        return
    }

    $width = 28
    try {
        $winW = [Console]::WindowWidth
        if ($winW -gt 0 -and $winW -lt 76) {
            $width = [Math]::Max(12, $winW - 48)
        }
    } catch {
        $width = 28
    }

    $lbl = $Label
    if ($lbl.Length -gt 24) {
        $lbl = $lbl.Substring(0, 24)
    } else {
        $lbl = $lbl.PadRight(24)
    }

    $statusText = if ([string]::IsNullOrWhiteSpace($Suffix)) {
        ('{0,3}%' -f $Percent)
    } else {
        $Suffix
    }

    if ($Done -or ($Percent -ge 100 -and -not $Indeterminate)) {
        $doneTrack = '-' * $width
        Write-Host "`r  $lbl [" -NoNewline -ForegroundColor Cyan
        Write-Host $doneTrack -NoNewline -ForegroundColor Green
        Write-Host "] $statusText        " -ForegroundColor Green
        return
    }

    $pos = if ($Indeterminate) {
        $Frame % $width
    } else {
        [Math]::Min($width - 1, [Math]::Max(0, [int][Math]::Floor(($Percent / 100.0) * $width)))
    }

    $eaten = if ($pos -gt 0) { '-' * $pos } else { '' }
    $pacman = if (($Frame % 2) -eq 0) { 'C' } else { 'c' }
    $sb = New-Object System.Text.StringBuilder
    for ($col = $pos + 1; $col -lt $width; $col++) {
        if (($col % 3) -eq 0) {
            [void]$sb.Append('o')
        } else {
            [void]$sb.Append(' ')
        }
    }
    $remaining = $sb.ToString()

    Write-Host "`r  $lbl [" -NoNewline -ForegroundColor Cyan
    if ($eaten.Length -gt 0) {
        Write-Host $eaten -NoNewline -ForegroundColor DarkCyan
    }
    Write-Host $pacman -NoNewline -ForegroundColor Yellow
    if ($remaining.Length -gt 0) {
        Write-Host $remaining -NoNewline -ForegroundColor White
    }
    Write-Host "] $statusText        " -NoNewline -ForegroundColor Cyan
}

function Show-PacmanSweep {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [int]$FromPercent = 0,
        [int]$ToPercent = 100,
        [int]$Steps = 12,
        [int]$DelayMs = 35,
        [switch]$FinishLine
    )
    if ($script:SkipAnimations) {
        if ($FinishLine) {
            Write-Host "  $Label ... done" -ForegroundColor Green
        }
        return
    }
    if ($Steps -lt 1) { $Steps = 1 }
    if (Test-CanAnimate) {
        for ($i = 0; $i -le $Steps; $i++) {
            $pct = [int][Math]::Round($FromPercent + (($ToPercent - $FromPercent) * ($i / [double]$Steps)))
            if ($FinishLine -and $pct -ge 100) {
                $pct = 99
            }
            Show-PacmanBar -Label $Label -Percent $pct -Frame $i
            if ($i -lt $Steps) {
                Start-Sleep -Milliseconds $DelayMs
            }
        }
        if ($FinishLine) {
            Show-PacmanBar -Label $Label -Percent $ToPercent -Done
        } else {
            Write-Host ""
        }
    } elseif ($FinishLine) {
        Write-Host "  $Label ... done" -ForegroundColor Green
    }
}
