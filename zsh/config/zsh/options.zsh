# History, key bindings and the editor.

# Drop the older copy when a command is repeated.
setopt HIST_IGNORE_ALL_DUPS

# Emacs keys. Setting EDITOR to nvim would otherwise turn on vi mode.
bindkey -e

# Stop at slashes when moving or deleting by word.
WORDCHARS=${WORDCHARS//[\/]}

export EDITOR=nvim
export VISUAL=nvim
