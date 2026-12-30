# ~/.zprofile - executed for login shells

typeset -U path
path=(
    "$HOME/.local/bin"
    "$HOME/.local/share/fnm/aliases/default/bin"
    $path
)
export PATH
