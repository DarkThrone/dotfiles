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
