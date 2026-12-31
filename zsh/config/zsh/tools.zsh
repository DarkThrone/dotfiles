# Shell integration for command-line tools. After plugins.zsh, because Zim's
# input module sets key bindings that fzf replaces.

# Only in a real terminal. fzf prints errors when a script runs `zsh -i`.
[[ -t 0 ]] && (( ${+commands[fzf]} )) && source <(fzf --zsh)
(( ${+commands[zoxide]} )) && eval "$(zoxide init zsh)"
