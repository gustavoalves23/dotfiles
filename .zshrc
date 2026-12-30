# ~/.zshrc - minimal modern Zsh configuration

# Ensure ~/.local/bin is in PATH (deduplicated)
typeset -U path
path=("$HOME/.local/bin" $path)

# History
HISTFILE="$HOME/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt APPEND_HISTORY
setopt SHARE_HISTORY
setopt HIST_IGNORE_ALL_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_REDUCE_BLANKS
setopt HIST_VERIFY

# Shell options
setopt AUTO_CD
setopt INTERACTIVE_COMMENTS
setopt NO_BEEP

# Keybindings (Emacs mode + proper Home/End/Delete/Ctrl+Arrows/history search)
bindkey -e
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search

bindkey '^[[H'    beginning-of-line        # Home
bindkey '^[[F'    end-of-line              # End
bindkey '^[[3~'   delete-char              # Delete
bindkey '^[[1;5C' forward-word             # Ctrl+Right
bindkey '^[[1;5D' backward-word            # Ctrl+Left
bindkey '^[[A'    up-line-or-beginning-search
bindkey '^[[B'    down-line-or-beginning-search
bindkey '^[OA'    up-line-or-beginning-search
bindkey '^[OB'    down-line-or-beginning-search

# Completion system (includes /usr/share/zsh/site-functions from zsh-completions)
autoload -Uz compinit
compinit -d "${XDG_CACHE_HOME:-$HOME/.cache}/zcompdump"
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' menu select
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"

# Basic aliases
alias ls='ls --color=auto'
alias ll='ls -lh'
alias la='ls -lAh'
alias grep='grep --color=auto'
alias vi='nvim'
alias vim='nvim'
alias vi.='nvim .'
alias lg='lazygit'

# fzf keybindings & completion (Ctrl+R history, Ctrl+T files, Alt+C cd)
if command -v fzf >/dev/null 2>&1; then
    source <(fzf --zsh)
fi

# zoxide replacing cd (must be initialized after compinit)
if command -v zoxide >/dev/null 2>&1; then
    eval "$(zoxide init zsh --cmd cd)"
fi

# fnm (Fast Node Manager)
if command -v fnm >/dev/null 2>&1; then
    eval "$(fnm env --use-on-cd --shell zsh)"
fi

# Autosuggestions
if [[ -r /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh ]]; then
    source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
fi

# Starship prompt (skip on dumb terminals and Linux TTY where Nerd Font glyphs don't render)
if [[ "$TERM" != "dumb" && "$TERM" != "linux" ]] && command -v starship >/dev/null 2>&1; then
    eval "$(starship init zsh)"
elif [[ "$TERM" == "linux" ]]; then
    PROMPT='%F{white}%B%~%b%f %F{yellow}>%f '
fi

# Syntax highlighting (must be sourced last)
if [[ -r /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
    source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
fi
