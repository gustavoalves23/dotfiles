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

# Autosuggestions (Linux & macOS Homebrew paths)
for _zsh_autosuggest in \
    /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh \
    /usr/local/share/zsh-autosuggestions/zsh-autosuggestions.zsh \
    /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh; do
    if [[ -r "$_zsh_autosuggest" ]]; then
        source "$_zsh_autosuggest"
        break
    fi
done
unset _zsh_autosuggest

# Starship prompt (skip on dumb terminals and Linux TTY where Nerd Font glyphs don't render)
if [[ "$TERM" != "dumb" && "$TERM" != "linux" ]] && command -v starship >/dev/null 2>&1; then
    eval "$(starship init zsh)"
elif [[ "$TERM" == "linux" ]]; then
    PROMPT='%F{white}%B%~%b%f %F{yellow}>%f '
fi
