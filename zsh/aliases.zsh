# Basic aliases
if [[ "$OSTYPE" == darwin* ]]; then
    alias ls='ls -G'
else
    alias ls='ls --color=auto'
fi
alias ll='ls -lh'
alias la='ls -lAh'
alias grep='grep --color=auto'
alias vi='nvim'
alias vim='nvim'
alias vi.='nvim .'
alias lg='lazygit'

# Remove Kitty pane padding while opencode is running, then restore it on exit
opencode() {
    if [[ -n "$KITTY_LISTEN_ON" ]]; then
        local match_args=()
        [[ -n "$KITTY_WINDOW_ID" ]] && match_args=(--match "id:$KITTY_WINDOW_ID")
        kitten @ set-spacing "${match_args[@]}" padding=0 >/dev/null 2>&1
        {
            command opencode "$@"
        } always {
            kitten @ set-spacing "${match_args[@]}" padding=default >/dev/null 2>&1
        }
    else
        command opencode "$@"
    fi
}
