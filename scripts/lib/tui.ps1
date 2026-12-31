# Interactive TUI and fallback menu for TRXSH04 dotfiles (pure ASCII, no BOM).
# Compatible with Windows PowerShell 5.1 and PowerShell 7+.

function Write-TuiLine {
    param(
        [string]$Text = '',
        [string]$ForegroundColor = 'Gray',
        [int]$Width = 76,
        [switch]$NoNewline
    )
    $out = $Text
    if ($out.Length -gt $Width) {
        $out = $out.Substring(0, $Width)
    } elseif ($out.Length -lt $Width) {
        $out = $out.PadRight($Width)
    }
    Write-Host $out -ForegroundColor $ForegroundColor -NoNewline:$NoNewline
}

function Render-InteractiveMenuFrame {
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][bool]$IncludeApps,
        [Parameter(Mandatory = $true)][int]$CursorIndex,
        [Parameter(Mandatory = $true)][int]$PacFrame,
        [string]$StatusMsg = '',
        [string]$PresetName = '',
        [int]$BoxWidth = 76,
        [bool]$UseGrouped = $true
    )
    $innerW = $BoxWidth - 4
    $trackW = 18
    $pos = $PacFrame % $trackW
    $eaten = if ($pos -gt 0) { '-' * $pos } else { '' }
    $pac = if (($PacFrame % 2) -eq 0) { 'C' } else { 'c' }
    $sbRem = New-Object System.Text.StringBuilder
    for ($col = $pos + 1; $col -lt $trackW; $col++) {
        if (($col % 3) -eq 0) {
            [void]$sbRem.Append('o')
        } else {
            [void]$sbRem.Append(' ')
        }
    }
    $remStr = $sbRem.ToString()

    $adminYes = Test-IsAdmin
    $adminText = if ($adminYes) { 'Admin: YES' } else { 'Admin: NO ' }
    $adminColor = if ($adminYes) { 'Green' } else { 'Yellow' }

    $titleLeft = '  TRXSH04 DOTFILES  ['
    $titleRight = "]  $adminText"
    $padGap = $BoxWidth - ($titleLeft.Length + $trackW + $titleRight.Length)
    if ($padGap -lt 0) { $padGap = 0 }
    Write-TuiLine -Text ('=' * $BoxWidth) -ForegroundColor Cyan -Width $BoxWidth
    Write-Host $titleLeft -NoNewline -ForegroundColor Cyan
    if ($eaten.Length -gt 0) {
        Write-Host $eaten -NoNewline -ForegroundColor DarkCyan
    }
    Write-Host $pac -NoNewline -ForegroundColor Yellow
    if ($remStr.Length -gt 0) {
        Write-Host $remStr -NoNewline -ForegroundColor White
    }
    Write-Host ']  ' -NoNewline -ForegroundColor Cyan
    Write-Host $adminText -NoNewline -ForegroundColor $adminColor
    if ($padGap -gt 0) { Write-Host (' ' * $padGap) -NoNewline }
    Write-Host ""
    Write-TuiLine -Text ('=' * $BoxWidth) -ForegroundColor Cyan -Width $BoxWidth

    $lastCat = ''
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $item = $Items[$i]
        if ($UseGrouped -and ($item.Category -ne $lastCat)) {
            $lastCat = $item.Category
            $catHeader = ('  -- ' + $lastCat.ToUpperInvariant() + ' ')
            $catPad = $BoxWidth - $catHeader.Length - 2
            if ($catPad -gt 0) { $catHeader += ('-' * $catPad) }
            Write-TuiLine -Text $catHeader -ForegroundColor DarkCyan -Width $BoxWidth
        }

        $isCur = ($i -eq $CursorIndex)
        $ptr = if ($isCur) { '>' } else { ' ' }
        $mark = if ($item.Selected) { 'x' } else { ' ' }
        $numStr = ('{0,2}' -f ($i + 1))
        $dlCount = @(Get-EffectiveItemDownloads -Item $item -Items $Items).Count
        $instState = if ($item.PSObject.Properties['InstalledState']) { [string]$item.InstalledState } else { 'new' }
        $badge = if ($instState -eq 'action') {
            '[action]'
        } elseif ($instState -eq 'installed') {
            '[installed]'
        } elseif ($dlCount -eq 0) {
            '[repo]'
        } elseif (-not $IncludeApps) {
            '[cfg only]'
        } elseif ($dlCount -eq 1) {
            '[new: 1 pkg]'
        } else {
            "[new: $dlCount pkgs]"
        }
        $tagPart = if ([string]::IsNullOrWhiteSpace($item.Tag)) { '' } else { " $($item.Tag)" }
        $leftText = ("  {0} [{1}] {2}. {3}{4}" -f $ptr, $mark, $numStr, $item.Name, $tagPart)
        $maxLeft = $BoxWidth - $badge.Length - 3
        if ($maxLeft -ge 10 -and $leftText.Length -gt $maxLeft) {
            $leftText = $leftText.Substring(0, $maxLeft - 3) + '...'
        }
        $gap = $BoxWidth - $leftText.Length - $badge.Length - 2
        if ($gap -lt 1) { $gap = 1 }
        $rowLine = $leftText + (' ' * $gap) + $badge

        $fg = if ($isCur) {
            'Yellow'
        } elseif ($item.Selected) {
            'Green'
        } else {
            'Gray'
        }
        Write-TuiLine -Text $rowLine -ForegroundColor $fg -Width $BoxWidth
    }

    $dlIdx = $Items.Count
    $isDlCur = ($CursorIndex -eq $dlIdx)
    $dlPtr = if ($isDlCur) { '>' } else { ' ' }
    $dlMark = if ($IncludeApps) { 'x' } else { ' ' }
    $dlState = if ($IncludeApps) { '[ON]' } else { '[OFF]' }
    $dlLeft = ("  {0} [{1}] {2,2}. Download & install missing apps, tools & fonts" -f $dlPtr, $dlMark, ($dlIdx + 1))
    $dlGap = $BoxWidth - $dlLeft.Length - $dlState.Length - 2
    if ($dlGap -lt 1) { $dlGap = 1 }
    $dlLine = $dlLeft + (' ' * $dlGap) + $dlState
    $dlFg = if ($isDlCur) {
        'Yellow'
    } elseif ($IncludeApps) {
        'Cyan'
    } else {
        'DarkGray'
    }
    Write-TuiLine -Text $dlLine -ForegroundColor $dlFg -Width $BoxWidth

    $borderH = '+' + ('-' * ($BoxWidth - 2)) + '+'
    Write-TuiLine -Text $borderH -ForegroundColor DarkCyan -Width $BoxWidth
    if ($CursorIndex -lt $Items.Count) {
        $cur = $Items[$CursorIndex]
        $curDlList = @(Get-EffectiveItemDownloads -Item $cur -Items $Items)
        $curState = if ($cur.PSObject.Properties['InstalledState']) { [string]$cur.InstalledState } else { 'new' }
        $stateWord = switch ($curState) {
            'installed' { 'installed' }
            'action'    { 'system action' }
            default     { 'not installed yet' }
        }
        $hdrTitle = "Inspecting: $($cur.Name) ($stateWord)"
        if ($hdrTitle.Length -gt $innerW) { $hdrTitle = $hdrTitle.Substring(0, $innerW - 3) + '...' }

        $doesText = "Does:       $($cur.Summary)"
        if ($doesText.Length -gt $innerW) { $doesText = $doesText.Substring(0, $innerW - 3) + '...' }

        $dlDesc = if ($curDlList.Count -eq 0) {
            'None (bundled directly in repo)'
        } elseif (-not $IncludeApps) {
            '(skipped - app downloads are OFF)'
        } else {
            ($curDlList -join ', ')
        }
        $dText = "Downloads:  $dlDesc"
        if ($dText.Length -gt $innerW) { $dText = $dText.Substring(0, $innerW - 3) + '...' }

        $depHint = Get-ComponentDependencyHint -Item $cur -Items $Items -IncludeApps $IncludeApps
        $noteContent = if (-not [string]::IsNullOrWhiteSpace($depHint)) { $depHint } else { "Configs:    $($cur.Configs)" }
        if ($noteContent.Length -gt $innerW) { $noteContent = $noteContent.Substring(0, $innerW - 3) + '...' }
        $noteColor = if (-not [string]::IsNullOrWhiteSpace($depHint)) { 'Yellow' } else { 'Gray' }

        Write-TuiLine -Text ('| ' + $hdrTitle.PadRight($innerW) + ' |') -ForegroundColor Cyan -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $doesText.PadRight($innerW) + ' |') -ForegroundColor White -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $dText.PadRight($innerW) + ' |') -ForegroundColor DarkCyan -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $noteContent.PadRight($innerW) + ' |') -ForegroundColor $noteColor -Width $BoxWidth
    } else {
        $hdrTitle = 'Inspecting: Download & install missing apps, tools & fonts'
        $doesText = 'Does:       Installs missing apps/fonts via winget, cargo, pip & GitHub'
        $dText = if ($IncludeApps) {
            'Mode:       ON  - installs missing packages automatically'
        } else {
            'Mode:       OFF - skips all downloads and deploys configs only'
        }
        $cText = 'Tip:        Press [Space] or [d] anytime to flip downloads ON/OFF'
        Write-TuiLine -Text ('| ' + $hdrTitle.PadRight($innerW) + ' |') -ForegroundColor Cyan -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $doesText.PadRight($innerW) + ' |') -ForegroundColor White -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $dText.PadRight($innerW) + ' |') -ForegroundColor DarkCyan -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $cText.PadRight($innerW) + ' |') -ForegroundColor Gray -Width $BoxWidth
    }
    Write-TuiLine -Text $borderH -ForegroundColor DarkCyan -Width $BoxWidth

    $selCount = @($Items | Where-Object { $_.Selected }).Count
    $plannedDownloads = @(Get-SelectedDownloadsList -Items $Items -IncludeApps $IncludeApps)
    if ($selCount -eq 0) {
        Write-TuiLine -Text '  Selected: 0 | Nothing will be installed.' -ForegroundColor Yellow -Width $BoxWidth
    } elseif (-not $IncludeApps) {
        Write-TuiLine -Text "  Selected: $selCount component(s) | App downloads: OFF (configs only)" -ForegroundColor Yellow -Width $BoxWidth
    } else {
        $dlSummary = if ($plannedDownloads.Count -eq 0) {
            "  Selected: $selCount | Downloads: none"
        } else {
            "  Selected: $selCount | Downloads ($($plannedDownloads.Count)): $($plannedDownloads -join ', ')"
        }
        if ($dlSummary.Length -gt $BoxWidth) {
            $dlSummary = $dlSummary.Substring(0, $BoxWidth - 3) + '...'
        }
        Write-TuiLine -Text $dlSummary -ForegroundColor Cyan -Width $BoxWidth
    }

    $toastLine = if (-not [string]::IsNullOrWhiteSpace($StatusMsg)) {
        "  >> $StatusMsg"
    } elseif (-not [string]::IsNullOrWhiteSpace($PresetName)) {
        "  Preset: $PresetName  ([1] Core [2] Full [3] Terminal [4] Configs)"
    } else {
        ''
    }
    $toastColor = if ($StatusMsg -match 'Select at least') { 'Red' } else { 'Magenta' }
    Write-TuiLine -Text $toastLine -ForegroundColor $toastColor -Width $BoxWidth
    Write-TuiLine -Text '  [Up/Dn] Move [Space] Toggle [1-4/p] Preset [d] DL [a/n] All [Enter] [q]' -ForegroundColor DarkGray -Width $BoxWidth -NoNewline
}

function Show-FallbackMenu {
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][ref]$InstallAppsFlag
    )
    $adminState = if (Test-IsAdmin) { 'Yes' } else { 'No' }
    $adminColor = if (Test-IsAdmin) { 'Green' } else { 'Yellow' }

    while ($true) {
        Write-Host ""
        Write-Host "==============================================================" -ForegroundColor Cyan
        Write-Host "             TRXSH04 Windows Dotfiles Installer               " -ForegroundColor Cyan
        Write-Host "==============================================================" -ForegroundColor Cyan
        Write-Host "  Running as Admin: " -NoNewline -ForegroundColor DarkGray
        Write-Host $adminState -ForegroundColor $adminColor
        Write-Host ""

        $lastCat = ''
        for ($i = 0; $i -lt $Items.Count; $i++) {
            $item = $Items[$i]
            if ($item.Category -ne $lastCat) {
                $lastCat = $item.Category
                Write-Host ("  -- {0} --" -f $lastCat.ToUpperInvariant()) -ForegroundColor DarkCyan
            }
            $mark = if ($item.Selected) { 'x' } else { ' ' }
            $numStr = ('{0,2}' -f ($i + 1))
            $titleColor = if ($item.Selected) { 'Green' } else { 'Gray' }
            $instState = if ($item.PSObject.Properties['InstalledState']) { " [$($item.InstalledState)]" } else { '' }

            Write-Host ("  [{0}] {1}. {2}{3}" -f $mark, $numStr, $item.Name, $instState) -NoNewline -ForegroundColor $titleColor
            if (-not [string]::IsNullOrWhiteSpace($item.Tag)) {
                $tagColor = if ($item.Tag -match 'UAC|Admin') { 'Yellow' } else { 'DarkCyan' }
                Write-Host "  $($item.Tag)" -ForegroundColor $tagColor
            } else {
                Write-Host ""
            }
            Write-Host "          $($item.Summary)" -ForegroundColor DarkGray
        }

        $appsMark = if ($InstallAppsFlag.Value) { 'x' } else { ' ' }
        $appsColor = if ($InstallAppsFlag.Value) { 'Yellow' } else { 'Gray' }
        Write-Host ""
        Write-Host ("  [{0}] {1,2}. Download & install missing apps, tools & fonts" -f $appsMark, ($Items.Count + 1)) -ForegroundColor $appsColor

        Write-Host ""
        Write-Host "--------------------------------------------------------------" -ForegroundColor DarkGray
        $selectedCount = @($Items | Where-Object { $_.Selected }).Count
        $plannedDownloads = @(Get-SelectedDownloadsList -Items $Items -IncludeApps $InstallAppsFlag.Value)
        if ($selectedCount -eq 0) {
            Write-Host "  Nothing selected." -ForegroundColor Yellow
        } elseif (-not $InstallAppsFlag.Value) {
            Write-Host "  Selected: $selectedCount component(s) | App downloads: OFF (configs only)" -ForegroundColor Yellow
        } else {
            Write-Host "  Will download ($($plannedDownloads.Count)): $($plannedDownloads -join ', ')" -ForegroundColor Cyan
        }
        Write-Host "--------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "Toggle numbers (e.g. 1 3 10), [a] All, [n] None, [d] Downloads, [Enter] Start, [q] Quit" -ForegroundColor DarkGray
        $choice = Read-Host "Selection"

        if ([string]::IsNullOrWhiteSpace($choice)) {
            return $true
        }

        $trimmed = $choice.Trim().ToLowerInvariant()
        if ($trimmed -eq 'q') {
            return $false
        } elseif ($trimmed -eq 'a') {
            foreach ($item in $Items) { $item.Selected = $true }
            $InstallAppsFlag.Value = $true
        } elseif ($trimmed -eq 'n') {
            foreach ($item in $Items) { $item.Selected = $false }
        } elseif ($trimmed -eq 'd') {
            $InstallAppsFlag.Value = -not $InstallAppsFlag.Value
        } else {
            $tokens = $trimmed -split '[\s,]+' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            foreach ($tok in $tokens) {
                $num = 0
                if ([int]::TryParse($tok, [ref]$num)) {
                    if ($num -ge 1 -and $num -le $Items.Count) {
                        $Items[$num - 1].Selected = -not $Items[$num - 1].Selected
                    } elseif ($num -eq ($Items.Count + 1)) {
                        $InstallAppsFlag.Value = -not $InstallAppsFlag.Value
                    }
                }
            }
        }
    }
}

function Show-InteractiveMenu {
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][ref]$InstallAppsFlag
    )
    if (-not (Test-CanUseTui)) {
        return (Show-FallbackMenu -Items $Items -InstallAppsFlag $InstallAppsFlag)
    }

    $presets = @(
        @{ Name = 'Core Rice';       Keys = @('glazewm','yasb','flow-launcher','everything','windhawk','wallpapers','powershell','windows-terminal','fastfetch','btop','spicetify'); Apps = $true },
        @{ Name = 'Full Everything'; Keys = @($Items | ForEach-Object { $_.Key }); Apps = $true },
        @{ Name = 'Terminal Stack';  Keys = @('powershell','windows-terminal','fastfetch','btop'); Apps = $true },
        @{ Name = 'Configs Only';    Keys = $null; Apps = $false }
    )
    $presetIdx = 0
    $cursor = 0
    $maxIdx = $Items.Count
    $pacFrame = 0
    $statusMsg = ''
    $boxW = 76
    $useGrouped = $true
    try {
        $winW = [Console]::WindowWidth
        if ($winW -gt 0 -and $winW -lt 78) {
            $boxW = [Math]::Max(40, $winW - 2)
        }
        $winH = [Console]::WindowHeight
        if ($winH -gt 0 -and $winH -lt 36) {
            $useGrouped = $false
        }
    } catch {
        $boxW = 76
        $useGrouped = $true
    }

    $prevCursorVisible = $true
    try {
        $prevCursorVisible = [Console]::CursorVisible
        [Console]::CursorVisible = $false
    } catch {
        $prevCursorVisible = $true
    }

    try {
        try { Clear-Host } catch { }
        while ($true) {
            try {
                [Console]::SetCursorPosition(0, 0)
            } catch {
                try { Clear-Host } catch { }
            }

            Render-InteractiveMenuFrame `
                -Items $Items `
                -IncludeApps $InstallAppsFlag.Value `
                -CursorIndex $cursor `
                -PacFrame $pacFrame `
                -StatusMsg $statusMsg `
                -PresetName $presets[$presetIdx].Name `
                -BoxWidth $boxW `
                -UseGrouped $useGrouped

            $keyInfo = [Console]::ReadKey($true)
            $pacFrame++
            $statusMsg = ''

            $k = $keyInfo.Key
            $ch = [string]$keyInfo.KeyChar
            $chLower = $ch.ToLowerInvariant()

            if ($k -eq [ConsoleKey]::UpArrow -or $chLower -eq 'k' -or $chLower -eq 'w') {
                $cursor--
                if ($cursor -lt 0) { $cursor = $maxIdx }
            } elseif ($k -eq [ConsoleKey]::DownArrow -or $chLower -eq 'j' -or $chLower -eq 's') {
                $cursor++
                if ($cursor -gt $maxIdx) { $cursor = 0 }
            } elseif ($k -eq [ConsoleKey]::Spacebar) {
                if ($cursor -lt $Items.Count) {
                    $Items[$cursor].Selected = -not $Items[$cursor].Selected
                    $state = if ($Items[$cursor].Selected) { 'ON' } else { 'OFF' }
                    $statusMsg = "$($Items[$cursor].Name) -> $state"
                } else {
                    $InstallAppsFlag.Value = -not $InstallAppsFlag.Value
                    $state = if ($InstallAppsFlag.Value) { 'ON' } else { 'OFF' }
                    $statusMsg = "App downloads -> $state"
                }
            } elseif ($chLower -eq 'd') {
                $InstallAppsFlag.Value = -not $InstallAppsFlag.Value
                $state = if ($InstallAppsFlag.Value) { 'ON' } else { 'OFF' }
                $statusMsg = "App downloads -> $state"
            } elseif ($chLower -eq '1' -or $chLower -eq '2' -or $chLower -eq '3' -or $chLower -eq '4') {
                $presetIdx = ([int]$chLower) - 1
                $p = $presets[$presetIdx]
                if ($null -ne $p.Keys) {
                    foreach ($item in $Items) {
                        $item.Selected = ($p.Keys -contains $item.Key)
                    }
                }
                $InstallAppsFlag.Value = $p.Apps
                $statusMsg = "Preset [$chLower]: $($p.Name)"
            } elseif ($chLower -eq 'p') {
                $presetIdx = ($presetIdx + 1) % $presets.Count
                $p = $presets[$presetIdx]
                if ($null -ne $p.Keys) {
                    foreach ($item in $Items) {
                        $item.Selected = ($p.Keys -contains $item.Key)
                    }
                }
                $InstallAppsFlag.Value = $p.Apps
                $statusMsg = "Applied preset: $($p.Name)"
            } elseif ($chLower -eq 'a') {
                foreach ($item in $Items) { $item.Selected = $true }
                $InstallAppsFlag.Value = $true
                $presetIdx = 1
                $statusMsg = 'Selected all components + downloads ON'
            } elseif ($chLower -eq 'n') {
                foreach ($item in $Items) { $item.Selected = $false }
                $dlStateWord = if ($InstallAppsFlag.Value) { 'ON' } else { 'OFF' }
                $statusMsg = "Cleared all components (downloads: $dlStateWord; [d] to toggle)"
            } elseif ($k -eq [ConsoleKey]::Enter) {
                $selCount = @($Items | Where-Object { $_.Selected }).Count
                if ($selCount -eq 0) {
                    $statusMsg = 'Select at least 1 component first (or press q to quit).'
                } else {
                    Write-Host ""
                    return $true
                }
            } elseif ($chLower -eq 'q' -or $k -eq [ConsoleKey]::Escape) {
                Write-Host ""
                return $false
            }
        }
    } finally {
        try {
            [Console]::CursorVisible = $prevCursorVisible
        } catch { }
    }
}
