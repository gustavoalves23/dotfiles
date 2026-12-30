# ~/.zshrc - minimal Zsh entrypoint

# Resolve dotfiles/zsh directory (follows symlink on ~/.zshrc)
ZSH_CONFIG_DIR="${${(%):-%x}:A:h}/zsh"

# Core PATH (deduplicated)
typeset -U path
path=("$HOME/.local/bin" $path)
if [[ -d /opt/homebrew/bin ]]; then
    path=(/opt/homebrew/opt/fnm/bin /opt/homebrew/bin /opt/homebrew/sbin $path)
fi

# Shared modules (completion before tools, syntax-highlighting last)
for _f in options completion aliases tools; do
    [[ -r "$ZSH_CONFIG_DIR/${_f}.zsh" ]] && source "$ZSH_CONFIG_DIR/${_f}.zsh"
done
unset _f

# Machine-specific overrides & local scripts
[[ -r "$HOME/.zshrc.local" ]] && source "$HOME/.zshrc.local"
for _f in "$HOME/.config/zsh"/*.zsh(N); do
    [[ -r "$_f" ]] && source "$_f"
done
unset _f

# Syntax highlighting (must be sourced last)
[[ -r "$ZSH_CONFIG_DIR/highlighting.zsh" ]] && source "$ZSH_CONFIG_DIR/highlighting.zsh"
