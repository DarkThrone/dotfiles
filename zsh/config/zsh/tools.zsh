# Shell integration for command-line tools. After plugins.zsh, because Zim's
# input module sets key bindings that fzf replaces.

(( ${+commands[fzf]} )) && source <(fzf --zsh)
(( ${+commands[zoxide]} )) && eval "$(zoxide init zsh)"
