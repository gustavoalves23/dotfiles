# Syntax highlighting (must be sourced last)
for _zsh_highlight in \
    /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
    /usr/local/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
    /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh; do
    if [[ -r "$_zsh_highlight" ]]; then
        source "$_zsh_highlight"
        break
    fi
done
unset _zsh_highlight
