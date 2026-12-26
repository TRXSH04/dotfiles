# 1. Moderne Befehle mit eza
function ls { eza --icons --group-directories-first $args }
function ll { eza -la --icons --git --group-directories-first $args }
function tree { eza --tree --icons $args }

# 2. Lazy-Load für PSFzf History-Suche (Strg + R)
Set-PSReadLineKeyHandler -Chord 'Ctrl+r' -ScriptBlock {
    Import-Module PSFzf
    Set-PsFzfOption -PSReadlineChordReverseHistory 'Ctrl+r'
    Invoke-FzfPsReadlineHandlerHistory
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

# 4. Oh My Posh (gecacht)
. "$HOME\.omp.ps1"

# 5. Dotfiles syncen (Export + Commit + Push)
function sync-dots {
    param([string]$Message)
    if ($Message) {
        & "$HOME\dotfiles\sync.ps1" -Message $Message
    } else {
        & "$HOME\dotfiles\sync.ps1"
    }
}
