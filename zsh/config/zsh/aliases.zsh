alias v=nvim
alias n=nvim
alias g=git

# eza replaces Zim's ls aliases.
if (( ${+commands[eza]} )); then
  alias ls='eza --group-directories-first'
  alias ll='ls --long --git'
  alias la='ll --all'
  alias lt='ls --tree --level=2'
fi

alias gfa='git fetch origin main'
alias gma='git merge origin/main'
alias gfom='git fetch origin master'
alias gmom='git merge origin/master'
