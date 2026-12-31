# Homebrew and personal binaries. Language paths are in toolchains.zsh.

# Keep the first copy of each entry, so nested shells don't grow PATH.
typeset -gU path fpath

# Must run before plugins.zsh, so Homebrew's completions get picked up.
for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  if [[ -x ${_brew} ]]; then
    eval "$(${_brew} shellenv)"
    break
  fi
done
unset _brew

path=("${HOME}/.local/bin" $path)
export PATH
