#!/bin/bash
# Builds the site and pushes it to the gh-pages branch, which GitHub Pages
# publishes. Uses the committed version of docs/ and dot-config.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
OUT="$(mktemp -d)"

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}
cleanup() {
  cd "$REPO"
  git -C "$REPO" worktree remove --force "$OUT/site" 2>/dev/null || true
  rm -rf "$OUT"
}
trap cleanup EXIT

[ -z "$(git -C "$REPO" status --porcelain docs dot-config)" ] || die "commit your changes to docs and dot-config first"

git -C "$REPO" fetch --quiet origin gh-pages
git -C "$REPO" worktree add --quiet --detach "$OUT/site" FETCH_HEAD

XDG_CONFIG_HOME="$REPO/dot-config" nvim -l "$REPO/dot-config/nvim/scripts/generate-keymaps.lua"
cp "$REPO/docs/index.html" "$OUT/site/index.html"
cp "$REPO/dot-config/nvim/docs/keymaps.html" "$OUT/site/nvim-keymaps.html"

cd "$OUT/site"
git add -A
if git diff --cached --quiet; then
  echo "The site is already up to date"
  exit 0
fi
git commit --quiet -m "Publish the site from $(git -C "$REPO" rev-parse --short HEAD)"
git push --quiet origin HEAD:gh-pages
echo "Pushed. https://darkthrone.github.io/dotfiles/ updates in about a minute"
