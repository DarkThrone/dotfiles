#!/bin/bash
# Installs the tools in Brewfile with Homebrew and links the configs with GNU
# Stow. Safe to run more than once. Works with the bash 3.2 that macOS ships.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CONFIG_HOME="$HOME/.config" # tmux.conf and TPM expect exactly this path
ZIM_LOCAL="$HOME/.zim-local"

DRY_RUN=0
BREW=1
APPS=1
WARNINGS=0

usage() {
  cat <<'USAGE'
Usage: ./install.sh [options]

  --dry-run     Show what would happen and change nothing
  --links-only  Link the configs, skip Homebrew packages
  --no-apps     Skip Ghostty, WezTerm and Karabiner-Elements
  --help        Show this help
USAGE
}

step() { printf '\n\033[1;35m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() {
  WARNINGS=$((WARNINGS + 1))
  printf '\033[1;33m    warning:\033[0m %s\n' "$*" >&2
}
die() {
  printf '\033[1;31merror:\033[0m %s\n' "$*" >&2
  exit 1
}

# Runs a command, or only prints it in a dry run.
run() {
  if [ "$DRY_RUN" = 1 ]; then
    info "would run: $*"
  else
    "$@"
  fi
}

load_brew() {
  local bin
  for bin in "$(command -v brew || true)" /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -n "$bin" ] && [ -x "$bin" ]; then
      eval "$("$bin" shellenv)"
      return 0
    fi
  done
  return 1
}

ensure_brew() {
  load_brew && return 0
  if [ "$DRY_RUN" = 1 ]; then
    info "would install Homebrew from https://brew.sh"
    return 0
  fi
  info "Homebrew is missing. Its installer will ask before it changes anything."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  load_brew || die "Homebrew was installed but brew is still not available"
}

# Casks fail when the same tool was installed another way (npm, its own
# installer, a dragged .app), so leave those copies alone.
casks_to_skip() {
  local entry cask probe skip="" installed
  installed=" $(brew list --cask 2>/dev/null | tr '\n' ' ') "
  for entry in \
    "claude-code claude" \
    "codex codex" \
    "grok-build grok" \
    "antigravity-cli agy" \
    "ghostty /Applications/Ghostty.app" \
    "wezterm /Applications/WezTerm.app" \
    "karabiner-elements /Applications/Karabiner-Elements.app"; do
    cask="${entry%% *}"
    probe="${entry#* }"
    case "$installed" in *" $cask "*) continue ;; esac
    if [ -e "$probe" ] || command -v "$probe" >/dev/null 2>&1; then
      info "$cask: already installed another way, leaving it alone" >&2
      skip="$skip $cask"
    fi
  done
  if [ "$APPS" = 0 ]; then
    skip="$skip ghostty wezterm karabiner-elements"
  fi
  printf '%s' "${skip# }"
}

install_packages() {
  local skip
  step "Homebrew packages"
  ensure_brew
  if ! command -v brew >/dev/null 2>&1; then
    info "would run: brew bundle --no-upgrade --file=$REPO/Brewfile"
    return 0
  fi
  skip="$(casks_to_skip)"
  export HOMEBREW_BUNDLE_CASK_SKIP="$skip"
  if ! run brew bundle --no-upgrade --file="$REPO/Brewfile"; then
    warn "some packages failed to install. Run ./install.sh again to retry them"
  fi
}

# Only fills in empty submodules. Updating one that is already checked out
# would move it off the branch you are working on.
fetch_submodule() {
  local name="$1"
  if [ -n "$(ls -A "$REPO/$name" 2>/dev/null)" ]; then
    return 0
  fi
  run git -C "$REPO" submodule update --init "$name" \
    || warn "could not fetch $name. It needs SSH access to its GitHub repo"
}

# Moves whatever is at $1 out of the way unless it already points at $2.
# Sets BACKUP to the new path, or to nothing when no move was needed.
BACKUP=""
back_up() {
  local target="$1" source="$2" backup
  BACKUP=""
  if [ ! -e "$target" ] && [ ! -L "$target" ]; then
    return 0
  fi
  if [ -d "$target" ] && [ "$(cd "$target" && pwd -P)" = "$source" ]; then
    # Already linked here. Stow only accepts relative links as its own, so
    # drop an absolute one and let stow make it again.
    case "$(readlink "$target" || true)" in
      /*) run rm "$target" ;;
    esac
    return 0
  fi
  backup="$target.pre-dotfiles"
  if [ -e "$backup" ] || [ -L "$backup" ]; then
    backup="$backup-$(date +%Y%m%d%H%M%S)"
  fi
  if [ "$DRY_RUN" = 1 ]; then
    info "would rename $target to $backup"
    return 0
  fi
  mv "$target" "$backup"
  BACKUP="$backup"
  info "kept your old $(basename "$target") as $backup"
}

# Links every folder in $1/$2 into $3.
link_package() {
  local dir="$1" package="$2" target="$3" path name i
  local moved_from=() moved_to=()

  if [ -z "$(ls -A "$dir/$package" 2>/dev/null)" ]; then
    if [ "$DRY_RUN" = 1 ]; then
      info "$package is not downloaded yet, so its links and backups can't be listed"
      info "to see them, run: git submodule update --init"
      return 0
    fi
    warn "$package is empty, so there is nothing to link"
    return 0
  fi

  # A symlinked target belongs to some other setup. Working inside it would
  # rename files over there.
  if [ -L "$target" ]; then
    if [ "$target" = "$CONFIG_HOME" ]; then
      die "$target is a symlink to $(readlink "$target"). Replace it with a real folder first"
    fi
    back_up "$target" ""
    if [ "$DRY_RUN" = 1 ]; then
      info "would link everything in $package into a new $target"
      return 0
    fi
    moved_from+=("$target")
    moved_to+=("$BACKUP")
  fi

  run mkdir -p "$target"
  for path in "$dir/$package"/*/; do
    path="${path%/}"
    name="$(basename "$path")"
    back_up "$target/$name" "$path"
    if [ -n "$BACKUP" ]; then
      moved_from+=("$target/$name")
      moved_to+=("$BACKUP")
    fi
  done

  if [ "$DRY_RUN" = 1 ]; then
    for path in "$dir/$package"/*/; do
      info "would link $target/$(basename "$path")"
    done
    return 0
  fi

  if stow --dir="$dir" --target="$target" --restow "$package"; then
    for path in "$dir/$package"/*/; do
      name="$(basename "$path")"
      info "$target/$name"
    done
    return 0
  fi

  # Put everything back so a failed run leaves the old configs in place.
  for ((i = 0; i < ${#moved_from[@]}; i++)); do
    rmdir "${moved_from[$i]}" 2>/dev/null || true
    if [ ! -e "${moved_from[$i]}" ] && [ ! -L "${moved_from[$i]}" ]; then
      mv "${moved_to[$i]}" "${moved_from[$i]}"
    fi
  done
  die "stow could not link $package. Your old configs are back where they were"
}

link_configs() {
  step "Links"
  if ! command -v stow >/dev/null 2>&1 && [ "$DRY_RUN" = 0 ]; then
    die "stow is not installed. Run ./install.sh without --links-only, or: brew install stow"
  fi
  fetch_submodule dot-config
  fetch_submodule dot-zim
  link_package "$REPO" dot-config "$CONFIG_HOME"
  link_package "$REPO/dot-zim" modules "$ZIM_LOCAL"
}

# On a clean machine lazy.nvim installs the missing plugins first and rewrites
# lazy-lock.json while doing it. Put the pinned file back and restore again.
restore_nvim() {
  local lock="$CONFIG_HOME/nvim/lazy-lock.json" pinned rc=0
  if [ "$DRY_RUN" = 1 ]; then
    run nvim --headless "+Lazy! restore" +qa
    return 0
  fi
  pinned="$(mktemp)"
  cp "$lock" "$pinned"
  nvim --headless "+Lazy! restore" +qa >/dev/null 2>&1 || rc=$?
  if ! cmp -s "$pinned" "$lock"; then
    cat "$pinned" > "$lock"
    rc=0
    nvim --headless "+Lazy! restore" +qa >/dev/null 2>&1 || rc=$?
    cat "$pinned" > "$lock"
  fi
  rm -f "$pinned"
  return "$rc"
}

install_plugins() {
  local tpm="$CONFIG_HOME/tmux/plugins/tpm"
  step "Plugins"
  if [ -e "$CONFIG_HOME/tmux/tmux.conf" ] && [ ! -d "$tpm" ]; then
    run git clone --quiet --depth 1 https://github.com/tmux-plugins/tpm "$tpm" \
      || warn "could not clone TPM, the tmux plugin manager"
  fi
  if [ -e "$CONFIG_HOME/nvim/init.lua" ] && command -v nvim >/dev/null 2>&1; then
    info "restoring Neovim plugins to the versions in lazy-lock.json"
    restore_nvim \
      || warn "Neovim could not restore its plugins. Open nvim to see why"
  fi
}

next_steps() {
  local zimrc="$HOME/.zimrc" zshrc="$HOME/.zshrc"
  step "Left for you"
  if ! grep -qs 'gitgud' "$zimrc"; then
    info "Add the fzf helpers to ~/.zimrc, then run: zimfw install"
    info "  zmodule \${HOME}/.zim-local/gitgud"
    info "  zmodule \${HOME}/.zim-local/yarngud"
  fi
  if ! grep -qs 'zoxide init' "$zshrc"; then
    info "Turn on zoxide by adding this to ~/.zshrc:"
    info "  eval \"\$(zoxide init zsh)\""
  fi
  info "Start tmux and press Ctrl-A, then Shift-I, to install its plugins"
  info "Check the [user] name and email in ~/.config/git/config"
  if [ "$WARNINGS" -gt 0 ]; then
    printf '\nFinished with %s warning(s), listed above.\n' "$WARNINGS"
    return 1
  fi
  printf '\nDone.\n'
}

main() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1 ;;
      --links-only) BREW=0 ;;
      --no-apps) APPS=0 ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        usage >&2
        die "unknown option: $1"
        ;;
    esac
    shift
  done

  [ "$(uname -s)" = Darwin ] || die "this installer only supports macOS"
  [ "$(id -u)" != 0 ] || die "run this as yourself, not with sudo"

  if [ "$BREW" = 1 ]; then
    install_packages
  else
    load_brew || true
  fi
  link_configs
  install_plugins
  next_steps
}

main "$@"
