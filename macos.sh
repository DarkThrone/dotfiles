#!/bin/bash
# Applies macOS settings for the keyboard, Finder, Dock and screenshots, and
# turns on Touch ID for sudo. The values it replaces are saved first, so
# ./macos.sh --undo can put them back. Safe to run more than once.

set -euo pipefail

STATE_DIR="$HOME/.local/state/dotfiles"
SAVED="$STATE_DIR/macos-defaults.tsv"
SCREENSHOTS="$HOME/Pictures/Screenshots"
SUDO_PAM="${SUDO_PAM:-/etc/pam.d/sudo_local}"
SUDO_LINE="auth       sufficient     pam_tid.so # added by dotfiles/macos.sh"

DRY_RUN=0
UNDO=0
TOUCH_ID=1

usage() {
  cat <<'USAGE'
Usage: ./macos.sh [options]

  --dry-run      Show what would change and change nothing
  --no-touch-id  Leave sudo alone, so no password is needed
  --undo         Put back the values from before the first run
  --help         Show this help
USAGE
}

step() { printf '\n\033[1;35m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
die() {
  printf '\033[1;31merror:\033[0m %s\n' "$*" >&2
  exit 1
}

# domain | key | type | value | what it does
settings() {
  cat <<SETTINGS
NSGlobalDomain|KeyRepeat|int|2|Keyboard: repeat keys fast
NSGlobalDomain|InitialKeyRepeat|int|15|Keyboard: start repeating sooner
NSGlobalDomain|ApplePressAndHoldEnabled|bool|false|Keyboard: hold a key to repeat it, not to pick an accent
NSGlobalDomain|NSAutomaticSpellingCorrectionEnabled|bool|false|Keyboard: no autocorrect
NSGlobalDomain|NSAutomaticCapitalizationEnabled|bool|false|Keyboard: no automatic capitals
NSGlobalDomain|NSAutomaticPeriodSubstitutionEnabled|bool|false|Keyboard: two spaces don't become a full stop
NSGlobalDomain|NSAutomaticQuoteSubstitutionEnabled|bool|false|Keyboard: no smart quotes
NSGlobalDomain|NSAutomaticDashSubstitutionEnabled|bool|false|Keyboard: no smart dashes
NSGlobalDomain|AppleShowAllExtensions|bool|true|Finder: show file extensions
com.apple.finder|AppleShowAllFiles|bool|true|Finder: show hidden files
com.apple.finder|ShowPathbar|bool|true|Finder: show the path bar
com.apple.finder|FXPreferredViewStyle|string|Nlsv|Finder: open folders as lists
com.apple.finder|_FXSortFoldersFirst|bool|true|Finder: folders first
com.apple.finder|FXDefaultSearchScope|string|SCcf|Finder: search the current folder
com.apple.desktopservices|DSDontWriteNetworkStores|bool|true|Finder: no .DS_Store files on network drives
com.apple.dock|autohide|bool|true|Dock: hide it
com.apple.dock|autohide-delay|float|0|Dock: show it without a delay
com.apple.dock|show-recents|bool|false|Dock: no recent apps
com.apple.dock|mru-spaces|bool|false|Dock: keep spaces in order
com.apple.screencapture|location|string|$SCREENSHOTS|Screenshots: save to ~/Pictures/Screenshots
com.apple.screencapture|disable-shadow|bool|true|Screenshots: no window shadows
SETTINGS
}

# Prints "type<TAB>value" for a setting, or "unset".
current() {
  local type
  if ! type="$(defaults read-type "$1" "$2" 2>/dev/null)"; then
    printf 'unset\t'
    return 0
  fi
  case "${type#Type is }" in
    boolean) type=bool ;;
    integer) type=int ;;
    float) type=float ;;
    string) type=string ;;
    *) type=other ;;
  esac
  printf '%s\t%s' "$type" "$(defaults read "$1" "$2")"
}

# defaults prints booleans as 1 and 0.
same() {
  local want="$2"
  case "$1:$want" in
    bool:true) want=1 ;;
    bool:false) want=0 ;;
  esac
  [ "$3" = "$1"$'\t'"$want" ]
}

saved() { [ -f "$SAVED" ] && cut -f1,2 "$SAVED" | grep -qxF "$1"$'\t'"$2"; }

restart_apps() {
  local app
  for app in Finder Dock SystemUIServer; do
    killall "$app" >/dev/null 2>&1 || true
  done
  info "Log out and back in for the keyboard settings to reach every app"
}

apply() {
  local domain key type value label old changed=0
  step "macOS settings"
  if [ "$DRY_RUN" = 0 ]; then
    mkdir -p "$STATE_DIR" "$SCREENSHOTS"
  fi
  while IFS='|' read -r domain key type value label; do
    old="$(current "$domain" "$key")"
    if same "$type" "$value" "$old"; then
      continue
    fi
    changed=$((changed + 1))
    if [ "$DRY_RUN" = 1 ]; then
      info "would set   $label"
      continue
    fi
    # Only the first value is saved, so running twice doesn't lose it.
    if ! saved "$domain" "$key"; then
      printf '%s\t%s\t%s\n' "$domain" "$key" "$old" >> "$SAVED"
    fi
    defaults write "$domain" "$key" "-$type" "$value"
    info "$label"
  done < <(settings)
  if [ "$changed" = 0 ]; then
    info "already set"
  elif [ "$DRY_RUN" = 0 ]; then
    restart_apps
  fi
}

undo() {
  local domain key type value
  step "Undo macOS settings"
  if [ ! -f "$SAVED" ]; then
    info "no saved settings in $SAVED"
    return 0
  fi
  while IFS=$'\t' read -r domain key type value; do
    if [ "$DRY_RUN" = 1 ]; then
      info "would restore $domain $key: ${value:-not set}"
      continue
    fi
    case "$type" in
      unset) defaults delete "$domain" "$key" 2>/dev/null || true ;;
      bool)
        if [ "$value" = 1 ]; then value=true; else value=false; fi
        defaults write "$domain" "$key" -bool "$value"
        ;;
      int | float | string) defaults write "$domain" "$key" "-$type" "$value" ;;
      *)
        info "can't restore $domain $key by itself. It was: $value"
        continue
        ;;
    esac
    info "$domain $key: ${value:-not set}"
  done < "$SAVED"
  if [ "$DRY_RUN" = 0 ]; then
    rm "$SAVED"
    restart_apps
  fi
}

touch_id() {
  step "Touch ID for sudo"
  if grep -qsE '^auth.*pam_tid\.so' "$SUDO_PAM"; then
    info "already on"
  elif ! bioutil -rs 2>/dev/null | grep -q 'Biometrics functionality: 1'; then
    info "skipped, because this Mac has no Touch ID turned on"
  elif [ "$DRY_RUN" = 1 ]; then
    info "would add pam_tid.so to $SUDO_PAM"
  else
    info "sudo needs your password for this"
    printf '%s\n' "$SUDO_LINE" | sudo tee -a "$SUDO_PAM" >/dev/null \
      || die "could not change $SUDO_PAM"
    info "on. sudo may still ask for a password inside tmux"
  fi
}

undo_touch_id() {
  grep -qsF "$SUDO_LINE" "$SUDO_PAM" || return 0
  step "Undo Touch ID for sudo"
  if [ "$DRY_RUN" = 1 ]; then
    info "would remove pam_tid.so from $SUDO_PAM"
    return 0
  fi
  info "sudo needs your permission for this"
  sudo sed -i '' '/# added by dotfiles\/macos.sh$/d' "$SUDO_PAM" \
    || die "could not change $SUDO_PAM"
  info "off"
}

main() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1 ;;
      --no-touch-id) TOUCH_ID=0 ;;
      --undo) UNDO=1 ;;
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

  [ "$(uname -s)" = Darwin ] || die "this script only supports macOS"
  [ "$(id -u)" != 0 ] || die "run this as yourself, not with sudo"

  if [ "$UNDO" = 1 ]; then
    undo
    [ "$TOUCH_ID" = 0 ] || undo_touch_id
  else
    apply
    [ "$TOUCH_ID" = 0 ] || touch_id
  fi
  printf '\nDone.\n'
}

main "$@"
