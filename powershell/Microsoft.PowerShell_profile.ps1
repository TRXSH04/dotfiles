# 1. Moderne Befehle mit eza (nur wenn installiert)
if (Get-Command eza -ErrorAction SilentlyContinue) {
    function ls { eza --icons --group-directories-first $args }
    function ll { eza -la --icons --git --group-directories-first $args }
    function tree { eza --tree --icons $args }
}

# 2. Lazy-Load für PSFzf History-Suche (Strg + R, nur wenn installiert)
if (Get-Command Set-PSReadLineKeyHandler -ErrorAction SilentlyContinue) {
    Set-PSReadLineKeyHandler -Chord 'Ctrl+r' -ScriptBlock {
        if (Get-Module -ListAvailable -Name PSFzf) {
            Import-Module PSFzf
            Set-PsFzfOption -PSReadlineChordReverseHistory 'Ctrl+r'
            Invoke-FzfPsReadlineHandlerHistory
        } else {
            Write-Host "PSFzf is not installed. Run: Install-Module PSFzf -Scope CurrentUser" -ForegroundColor Yellow
        }
    }
}

# 3. TokyoNight Farbschema & UI für fzf
$env:FZF_DEFAULT_OPTS = @(
    '--color=fg:#c0caf5,bg:-1,hl:#ff9e64'
    '--color=fg+:#c0caf5,bg+:#292e42,hl+:#2ac3de'
    '--color=info:#7aa2f7,prompt:#7dcfff,pointer:#7dcfff'
    '--color=marker:#9ece6a,spinner:#9ece6a,header:#9aa5ce'
    '--color=border:#565f89'
    '--border=rounded'
    '--prompt="❯ "'
    '--pointer="▶"'
    '--marker="✓"'
    '--preview-window=hidden:right:50%:wrap'
    '--preview="if exist {}\* (eza --tree --level=2 --color=always --icons {}) else (eza -la --color=always --icons {})"'
    '--bind="ctrl-/:toggle-preview"'
) -join ' '

# 4. Oh My Posh (gecacht, nur wenn vorhanden)
if (Test-Path -LiteralPath "$HOME\.omp.ps1") {
    . "$HOME\.omp.ps1"
}

# 5. Dotfiles syncen (Export + Commit + Push)
function sync-dots {
    param([string]$Message)
    $syncScript = Join-Path $HOME 'dotfiles\sync.ps1'
    if (-not (Test-Path -LiteralPath $syncScript)) {
        Write-Host "Dotfiles repo not found at $HOME\dotfiles (missing sync.ps1)." -ForegroundColor Yellow
        return
    }
    if ($Message) {
        & $syncScript -Message $Message
    } else {
        & $syncScript
    }
}
