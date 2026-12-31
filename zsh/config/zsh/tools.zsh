# Shell integration and settings for command-line tools. After plugins.zsh, because Zim's
# input module sets key bindings that fzf replaces.

# Only in a real terminal. fzf prints errors when a script runs `zsh -i`.
[[ -t 0 ]] && (( ${+commands[fzf]} )) && source <(fzf --zsh)
(( ${+commands[zoxide]} )) && eval "$(zoxide init zsh)"

# Loads a project's .envrc, once you have run `direnv allow` in it.
(( ${+commands[direnv]} )) && eval "$(direnv hook zsh)"

# On macOS lazygit only looks in ~/Library unless this is set.
export LG_CONFIG_FILE="${HOME}/.config/lazygit/config.yml"
