# Open the Neovim config.
function vimcfg {
  nvim "${HOME}/.config/nvim"
}

# Open the zsh config.
function zcfg {
  nvim "${HOME}/.config/zsh"
}

# Restart the shell to pick up changes.
function uzsh {
  exec zsh
}

# Pick a project and open its tmux session. Also prefix + f inside tmux.
function proj {
  "${HOME}/.config/tmux/project.sh" "$@"
}

# Update the dotfiles and everything they install. ~/.zshrc links into the repo.
function dotup {
  "${${:-${HOME}/.zshrc}:A:h:h:h}/update.sh" "$@"
}

# Give every coding agent the skills, MCP servers and plugins in the dotfiles.
function agentsync {
  "${${:-${HOME}/.zshrc}:A:h:h:h}/agents/sync.sh" "$@"
}
