#!/bin/bash
# Installs the tools in Brewfile with Homebrew, sets up the language toolchains
# and links the configs with GNU Stow. Safe to run more than once. Works with the bash 3.2 that macOS ships.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CONFIG_HOME="$HOME/.config" # tmux.conf and TPM expect exactly this path
ZIM_LOCAL="$HOME/.zim-local"

DRY_RUN=0
BREW=1
APPS=1
UPGRADE=0
SIGNING_KEY=""
WARNINGS=0

usage() {
  cat <<'USAGE'
Usage: ./install.sh [options]

  --dry-run     Show what would happen and change nothing
  --links-only  Link the configs, skip Homebrew packages and toolchains
  --no-apps     Skip Ghostty and Karabiner-Elements
  --upgrade     Also upgrade the Brewfile tools and Rust. ./update.sh uses this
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
    skip="$skip ghostty karabiner-elements"
  fi
  printf '%s' "${skip# }"
}

install_packages() {
  local skip upgrade=--no-upgrade
  [ "$UPGRADE" = 0 ] || upgrade=--upgrade
  step "Homebrew packages"
  ensure_brew
  if ! command -v brew >/dev/null 2>&1; then
    info "would run: brew bundle $upgrade --file=$REPO/Brewfile"
    return 0
  fi
  skip="$(casks_to_skip)"
  export HOMEBREW_BUNDLE_CASK_SKIP="$skip"
  if ! run brew bundle "$upgrade" --file="$REPO/Brewfile"; then
    warn "some packages failed to install. Run ./install.sh again to retry them"
  fi
}

# Only fills in empty submodules. Updating one that is already checked out
# would move it off the branch you are working on.
fetch_submodule() {
  local repo="$1" name="$2"
  if [ -n "$(ls -A "$repo/$name" 2>/dev/null)" ]; then
    return 0
  fi
  run git -C "$repo" submodule update --init "$name" \
    || warn "could not fetch $name. Check that you have access to its GitHub repo"
}

# dot-config has submodules of its own, for the skills that live in other repos.
fetch_skill_repos() {
  local name
  [ -f "$REPO/dot-config/.gitmodules" ] || return 0
  while read -r _ name; do
    fetch_submodule "$REPO/dot-config" "$name"
  done < <(git config --file "$REPO/dot-config/.gitmodules" --get-regexp '\.path$')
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
  if [ -n "$source" ] && [ "$target" -ef "$source" ]; then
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

# Lists what a package links, as "source<TAB>link" lines. A leading "dot-"
# stands for ".", which is stow's --dotfiles naming.
package_items() {
  local root="$1/$2" target="$3" path name
  for path in "$root"/*; do
    [ -e "$path" ] || continue
    name="${path##*/}"
    case "$name" in dot-*) name=".${name#dot-}" ;; esac
    printf '%s\t%s\n' "$path" "$target/$name"
  done
}

# Links the contents of $1/$2 into $3.
link_package() {
  local dir="$1" package="$2" target="$3" source link i
  local moved_from=() moved_to=() links=()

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
  if [ -L "$target" ] && [ "$target" != "$HOME" ]; then
    back_up "$target" ""
    if [ "$DRY_RUN" = 1 ]; then
      info "would link everything in $package into a new $target"
      return 0
    fi
    moved_from+=("$target")
    moved_to+=("$BACKUP")
  fi

  [ -d "$target" ] || run mkdir -p "$target"
  while IFS=$'\t' read -r source link; do
    links+=("$link")
    back_up "$link" "$source"
    if [ -n "$BACKUP" ]; then
      moved_from+=("$link")
      moved_to+=("$BACKUP")
    fi
  done < <(package_items "$dir" "$package" "$target")

  if [ "$DRY_RUN" = 1 ]; then
    for link in "${links[@]}"; do
      info "would link $link"
    done
    return 0
  fi

  if stow --dotfiles --dir="$dir" --target="$target" --restow "$package"; then
    for link in "${links[@]}"; do
      info "$link"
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

# These folders also hold logins and history, so a link to somewhere else stays
# as it is instead of being moved out of the way.
link_agent() {
  if [ -L "$2" ]; then
    warn "$2 is a symlink, so its instructions file was not linked"
    return 0
  fi
  link_package "$REPO/agents" "$1" "$2"
}

link_configs() {
  step "Links"
  if ! command -v stow >/dev/null 2>&1 && [ "$DRY_RUN" = 0 ]; then
    die "stow is not installed. Run ./install.sh without --links-only, or: brew install stow"
  fi
  if [ -L "$CONFIG_HOME" ]; then
    die "$CONFIG_HOME is a symlink to $(readlink "$CONFIG_HOME"). Replace it with a real folder first"
  fi
  # Without a real ~/.config, stow would link the whole folder into this repo.
  [ -d "$CONFIG_HOME" ] || run mkdir -p "$CONFIG_HOME"
  fetch_submodule "$REPO" dot-config
  fetch_submodule "$REPO" dot-zim
  fetch_skill_repos
  link_package "$REPO" dot-config "$CONFIG_HOME"
  link_package "$REPO/dot-zim" modules "$ZIM_LOCAL"
  # Two packages, because stow merges ~/.config into a single link when one
  # package reaches into it from ~ and only links to this repo are there.
  link_package "$REPO/zsh" config "$CONFIG_HOME"
  link_package "$REPO/zsh" home "$HOME"
  link_agent claude "$HOME/.claude"
  link_agent codex "$HOME/.codex"
  link_agent gemini "$HOME/.gemini"
}

sync_agents() {
  local options=()
  step "Coding agents"
  if ! command -v jq >/dev/null 2>&1; then
    [ "$DRY_RUN" = 1 ] || warn "jq is not installed, so skills, MCP servers and plugins were skipped"
    return 0
  fi
  [ "$DRY_RUN" = 0 ] || options+=(--dry-run)
  [ "$UPGRADE" = 0 ] || options+=(--upgrade)
  "$REPO/agents/sync.sh" ${options[@]+"${options[@]}"} \
    || warn "some agents are not fully set up. Run agents/sync.sh to try again"
}

ask() {
  local prompt="$1" default="$2" answer
  read -r -p "    $prompt${default:+ [$default]}: " answer || true
  printf '%s' "${answer:-$default}"
}

# Your name, email and signing key go in ~/.gitconfig.local, which the shared
# git config includes. Anything already set there is left alone.
setup_git() {
  local file="$HOME/.gitconfig.local" signers="$HOME/.ssh/allowed_signers"
  local name email key
  step "Git identity"
  name="$(git config --file "$file" user.name 2>/dev/null || true)"
  email="$(git config --file "$file" user.email 2>/dev/null || true)"
  if [ "$DRY_RUN" = 1 ]; then
    if [ -n "$name" ] && [ -n "$email" ]; then
      info "$name <$email>"
    else
      info "would ask for your name and email, and save them in $file"
    fi
    info "would sign commits with your SSH key, if you have one"
    return 0
  fi

  if [ -z "$name" ] || [ -z "$email" ]; then
    if [ ! -t 0 ]; then
      warn "git doesn't know who you are. Run ./install.sh --links-only in a terminal to set it"
      return 0
    fi
    [ -n "$name" ] || name="$(ask "Your name for commits" "$(git config --global user.name || true)")"
    [ -n "$email" ] || email="$(ask "Your email for commits" "$(git config --global user.email || true)")"
    if [ -z "$name" ] || [ -z "$email" ]; then
      warn "git needs a name and an email before you can commit. Run ./install.sh again to set them"
      return 0
    fi
    git config --file "$file" user.name "$name"
    git config --file "$file" user.email "$email"
  fi
  info "$name <$email>"

  if git config --file "$file" user.signingKey >/dev/null 2>&1; then
    return 0
  fi
  for key in id_ed25519 id_ecdsa id_rsa; do
    key="$HOME/.ssh/$key.pub"
    [ -f "$key" ] || continue
    git config --file "$file" gpg.format ssh
    git config --file "$file" user.signingKey "$key"
    git config --file "$file" commit.gpgSign true
    git config --file "$file" tag.gpgSign true
    # Lets `git log --show-signature` recognise your own commits.
    git config --file "$file" gpg.ssh.allowedSignersFile "$signers"
    if ! grep -qsF "$(cut -d' ' -f2 "$key")" "$signers"; then
      printf '%s namespaces="git" %s\n' "$email" "$(cut -d' ' -f1,2 "$key")" >> "$signers"
    fi
    SIGNING_KEY="$key"
    info "signing commits with $key"
    return 0
  done
  info "commits are not signed, because there is no SSH key in ~/.ssh"
}

# rustup and fnm are installed without a compiler or a Node version. Only fills
# in what's missing, so a version you picked stays the default.
setup_toolchains() {
  step "Toolchains"
  PATH="${HOMEBREW_PREFIX:-/opt/homebrew}/opt/rustup/bin:$PATH:$HOME/.cargo/bin"
  if [ "$DRY_RUN" = 1 ]; then
    info "would install stable Rust with clippy, rustfmt and rust-analyzer, if it's missing"
    info "would install the latest LTS Node with fnm, if fnm has no default yet"
    return 0
  fi
  if ! command -v rustup >/dev/null 2>&1; then
    warn "rustup is not installed, so Rust was skipped"
  else
    if ! rustup default >/dev/null 2>&1; then
      info "installing stable Rust"
      rustup default stable >/dev/null 2>&1 || warn "rustup could not install stable Rust"
    fi
    if [ "$UPGRADE" = 1 ]; then
      info "updating stable Rust"
      rustup update stable >/dev/null 2>&1 || warn "rustup could not update stable Rust"
    fi
    rustup component add clippy rustfmt rust-analyzer rust-src >/dev/null 2>&1 \
      || warn "rustup could not add clippy, rustfmt and rust-analyzer"
    info "Rust: $(rustc --version 2>/dev/null || echo missing)"
  fi
  if ! command -v fnm >/dev/null 2>&1; then
    warn "fnm is not installed, so Node was skipped"
  else
    if ! fnm default >/dev/null 2>&1; then
      info "installing the latest LTS Node"
      fnm install --lts >/dev/null 2>&1 || warn "fnm could not install Node"
    fi
    info "Node: $(fnm default 2>/dev/null || echo missing)"
  fi
}

# Uses a new login shell, so it tests the zsh config and not this script's PATH.
check_toolchains() {
  step "Toolchain check"
  if [ "$DRY_RUN" = 1 ]; then
    info "would build and run a small program in each language"
    return 0
  fi
  env -i HOME="$HOME" USER="${USER:-}" TERM="${TERM:-dumb}" PATH=/usr/bin:/bin \
    zsh -lic "$REPO/scripts/check-toolchains.sh" </dev/null \
    || warn "some toolchains don't work yet. Open a new terminal and run scripts/check-toolchains.sh"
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
  local tpm="$CONFIG_HOME/tmux/plugins/tpm" zim="$HOME/.zim"
  step "Plugins"
  # The shell would do this when it starts, but only if ~/.zimrc is newer than
  # the last build, which isn't true when an older setup was here before.
  if [ ! -e "$zim/zimfw.zsh" ]; then
    run curl -fsSL --create-dirs -o "$zim/zimfw.zsh" \
      https://github.com/zimfw/zimfw/releases/latest/download/zimfw.zsh \
      || warn "could not download Zim, the zsh plugin manager"
  fi
  info "installing the zsh modules in ~/.zimrc"
  # shellcheck disable=SC2016 # zsh expands ZIM_HOME, not this script
  run env ZIM_HOME="$zim" zsh -fc 'source "$ZIM_HOME/zimfw.zsh" install -q' \
    || warn "Zim could not install its modules. Run zimfw install to see why"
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
  local old
  step "Left for you"
  for old in "$HOME"/.zshrc.pre-dotfiles*; do
    if [ -e "$old" ] || [ -L "$old" ]; then
      info "Move anything you still need from $old to ~/.zshrc.local"
    fi
  done
  info "Open a new terminal, or run: exec zsh"
  info "Start tmux and press Ctrl-A, then Shift-I, to install its plugins"
  if [ -n "$SIGNING_KEY" ]; then
    info "Add your key to GitHub as a signing key, so commits show as verified:"
    info "  gh auth refresh -h github.com -s admin:ssh_signing_key"
    info "  gh ssh-key add $SIGNING_KEY --type signing"
  fi
  if [ ! -e "$HOME/.local/state/dotfiles/macos-defaults.tsv" ]; then
    info "Set up the keyboard, Finder, Dock and Touch ID: ./macos.sh --dry-run"
  fi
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
      --upgrade) UPGRADE=1 ;;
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
  sync_agents
  setup_git
  [ "$BREW" = 0 ] || setup_toolchains
  install_plugins
  [ "$BREW" = 0 ] || check_toolchains
  next_steps
}

main "$@"
