#!/bin/bash
# Updates this repo and its submodules, then runs ./install.sh --upgrade, which
# upgrades the tools in the Brewfile and Rust. Also available as `dotup` in zsh.
# Extra options go to install.sh, for example ./update.sh --no-apps.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

step() { printf '\n\033[1;35m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
die() {
  printf '\033[1;31merror:\033[0m %s\n' "$*" >&2
  exit 1
}

# Moves a submodule to the commit pinned here, but never away from work that
# isn't in that commit.
update_submodule() {
  local repo="$1" name="$2" dir="$1/$2" pinned
  pinned="$(git -C "$repo" rev-parse "HEAD:$name")"
  if [ -z "$(ls -A "$dir" 2>/dev/null)" ]; then
    git -C "$repo" submodule update --init "$name"
    return 0
  fi
  if [ "$(git -C "$dir" rev-parse HEAD)" = "$pinned" ]; then
    info "$name: up to date"
    return 0
  fi
  if [ -n "$(git -C "$dir" status --porcelain)" ]; then
    info "$name: skipped, it has uncommitted changes"
    return 0
  fi
  git -C "$dir" cat-file -e "$pinned^{commit}" 2>/dev/null || git -C "$dir" fetch --quiet origin
  if ! git -C "$dir" merge-base --is-ancestor HEAD "$pinned"; then
    info "$name: skipped, it has commits that aren't pinned here yet"
    return 0
  fi
  # On a branch this moves the branch along. Otherwise it moves HEAD.
  git -C "$dir" merge --quiet --ff-only "$pinned"
  info "$name: updated to $(git -C "$dir" rev-parse --short HEAD)"
}

# The pull can replace this script while bash is still reading it, so the rest
# runs in the new copy.
if [ "${1:-}" != --pulled ]; then
  step "Dotfiles"
  git -C "$REPO" pull --ff-only --no-recurse-submodules \
    || die "could not pull. Commit or stash your changes in $REPO, then try again"
  exec "$REPO/update.sh" --pulled "$@"
fi
shift

step "Submodules"
update_submodule "$REPO" dot-config
update_submodule "$REPO" dot-zim
# The skills that live in other repos are submodules of dot-config.
if [ -f "$REPO/dot-config/.gitmodules" ]; then
  while read -r _ name; do
    update_submodule "$REPO/dot-config" "$name"
  done < <(git config --file "$REPO/dot-config/.gitmodules" --get-regexp '\.path$')
fi

exec "$REPO/install.sh" --upgrade "$@"
