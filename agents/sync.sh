#!/bin/bash
# Gives every coding agent the same skills, MCP servers and plugins:
#
#   skills       from dot-config/agents, linked one by one
#   mcp.json     added to Claude Code, Codex and Antigravity (Grok reads Claude's)
#   plugins.txt  installed in Claude Code, Codex and Antigravity (Grok loads Claude's)
#
# Anything you added to an agent yourself stays, even under the same name.
# install.sh runs this. Run it on its own after changing one of the lists.

set -euo pipefail

AGENTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
PRIVATE="$(dirname "$AGENTS")/dot-config/agents"
STATE="$HOME/.local/state/dotfiles" # the MCP servers this script added
CODEX_DIR="${CODEX_HOME:-$HOME/.codex}"
AGY_MCP="$HOME/.gemini/config/mcp_config.json"

DRY_RUN=0
UPGRADE=0
WARNINGS=0

info() { printf '    %s\n' "$*"; }
warn() {
  WARNINGS=$((WARNINGS + 1))
  printf '\033[1;33m    warning:\033[0m %s\n' "$*" >&2
}
die() {
  printf '\033[1;31merror:\033[0m %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'USAGE'
Usage: agents/sync.sh [options]

  --dry-run  Show what would happen and change nothing
  --upgrade  Also update the plugins that are already installed
  --help     Show this help
USAGE
}

# Runs a command quietly and shows its output only if it fails.
quiet() {
  local output
  if ! output="$("$@" </dev/null 2>&1)"; then
    printf '%s\n' "$output" | tail -n 5 >&2
    return 1
  fi
}

# --- Skills -----------------------------------------------------------------

# Codex, Grok and Antigravity read ~/.agents/skills. Claude Code only reads its
# own folder.
sync_skills() {
  local dir path name link linked kept new
  for dir in "$HOME/.agents/skills" "$HOME/.claude/skills"; do
    if [ -L "$dir" ] || [ -L "$(dirname "$dir")" ]; then
      warn "$dir is managed by another setup, so no skills were linked there"
      continue
    fi
    linked=0
    kept=""
    new=""
    [ "$DRY_RUN" = 1 ] || mkdir -p "$dir"
    for path in "$PRIVATE"/skills/*/ "$PRIVATE"/*/skills/*/; do
      path="${path%/}"
      [ -f "$path/SKILL.md" ] || continue
      name="${path##*/}"
      link="$dir/$name"
      if [ "$link" -ef "$path" ]; then
        linked=$((linked + 1))
        continue
      fi
      # A link that leads nowhere fails this test, so it gets replaced.
      if [ -e "$link" ]; then
        kept="$kept $name"
        continue
      fi
      linked=$((linked + 1))
      new="$new $name"
      [ "$DRY_RUN" = 1 ] || ln -sfn "$path" "$link"
    done
    # Skills that were renamed or removed here.
    for link in "$dir"/*; do
      if [ -L "$link" ] && [ ! -e "$link" ] && is_ours "$link"; then
        if [ "$DRY_RUN" = 1 ]; then
          info "would remove the old link $link"
        else
          rm "$link"
          info "removed the old link $link"
        fi
      fi
    done
    if [ "$DRY_RUN" = 0 ]; then
      info "$dir: $linked skills linked"
    elif [ -n "$new" ]; then
      info "$dir: would link$new"
    fi
    [ -z "$kept" ] || info "$dir: kept your own$kept"
  done
}

is_ours() {
  case "$(readlink "$1")" in
    "$PRIVATE"/*) return 0 ;;
    *) return 1 ;;
  esac
}

# --- MCP servers ------------------------------------------------------------

# Servers as {name: {command, args, env} or {url}}, without empty fields, so the
# three config formats can be compared.
CLEAN='with_entries(.value |= (del(.type)
  | with_entries(select(.value != null and .value != [] and .value != {}))))'

list_claude() {
  if [ -s "$HOME/.claude.json" ]; then
    jq -Sc ".mcpServers // {} | $CLEAN" "$HOME/.claude.json"
  else
    echo '{}'
  fi
}
remove_claude() { quiet claude mcp remove --scope user "$1"; }
add_claude() {
  # Claude Code wants a type on remote servers, which the other agents don't.
  quiet claude mcp add-json --scope user "$1" \
    "$(jq -c 'if .url then .type = "http" else . end' <<<"$2")"
}

list_codex() {
  codex mcp list --json </dev/null 2>/dev/null \
    | jq -Sc "map({key: .name, value: .transport}) | from_entries | $CLEAN"
}
remove_codex() { quiet codex mcp remove "$1"; }
add_codex() {
  local name="$1" server="$2" url part args=()
  url="$(jq -r '.url // empty' <<<"$server")"
  if [ -n "$url" ]; then
    # `codex mcp add --url` opens a browser to sign in, so write the entry here.
    # Sign in later with `codex mcp login`.
    printf '\n[mcp_servers.%s]\nurl = %s\n' "$name" "$(jq .url <<<"$server")" >> "$CODEX_DIR/config.toml"
    return 0
  fi
  while IFS= read -r -d '' part; do
    args+=("$part")
  done < <(jq -j '((.env // {}) | to_entries[] | "--env\u0000\(.key)=\(.value)\u0000"),
    "--\u0000", (.command, (.args // [])[]) + "\u0000"' <<<"$server")
  quiet codex mcp add "$name" "${args[@]}"
}

list_agy() {
  if [ -s "$AGY_MCP" ]; then
    jq -Sc ".mcpServers // {} | $CLEAN" "$AGY_MCP"
  else
    echo '{}'
  fi
}
edit_agy() {
  local new
  mkdir -p "$(dirname "$AGY_MCP")"
  [ -s "$AGY_MCP" ] || echo '{}' > "$AGY_MCP"
  new="$(jq "$@" "$AGY_MCP")" && printf '%s\n' "$new" > "$AGY_MCP"
}
# shellcheck disable=SC2016 # jq expands these, not bash
remove_agy() { edit_agy --arg name "$1" 'del(.mcpServers[$name])'; }
# shellcheck disable=SC2016
add_agy() { edit_agy --arg name "$1" --argjson server "$2" '.mcpServers[$name] = $server'; }

# Adds, updates and removes servers in one agent. Only touches a server that is
# missing or still exactly as this script left it last time.
sync_mcp() {
  local agent="$1" label="$2" wanted="$3" state="$STATE/mcp-$1.json"
  local current last name want have was ours='{}' ready="" kept=""
  if ! current="$("list_$agent")" || [ -z "$current" ]; then
    warn "could not read the MCP servers of $label, so they were left alone"
    return 0
  fi
  last="$(cat "$state" 2>/dev/null || echo '{}')"
  while IFS= read -r name; do
    want="$(jq -Sc --arg n "$name" '.[$n] // empty' <<<"$wanted")"
    have="$(jq -Sc --arg n "$name" '.[$n] // empty' <<<"$current")"
    was="$(jq -Sc --arg n "$name" '.[$n] // empty' <<<"$last")"
    if [ "$have" != "$want" ]; then
      if [ -n "$have" ] && [ "$have" != "$was" ]; then
        kept="$kept $name"
        continue
      fi
      if [ "$DRY_RUN" = 1 ]; then
        if [ -n "$want" ]; then
          info "$label: would add or update $name"
        else
          info "$label: would remove $name"
        fi
        continue
      fi
      if [ -n "$have" ] && ! "remove_$agent" "$name"; then
        warn "$label: could not remove the MCP server $name"
        ours="$(jq -Sc --arg n "$name" --argjson s "$was" '.[$n] = $s' <<<"$ours")"
        continue
      fi
      if [ -n "$want" ] && ! "add_$agent" "$name" "$want"; then
        warn "$label: could not add the MCP server $name"
        continue
      fi
    fi
    [ -n "$want" ] || continue
    ready="$ready $name"
    ours="$(jq -Sc --arg n "$name" --argjson s "$want" '.[$n] = $s' <<<"$ours")"
  done < <(jq -rn --argjson a "$wanted" --argjson b "$last" '$a + $b | keys[]')
  [ -z "$ready" ] || info "$label:$ready"
  [ -z "$kept" ] || info "$label: kept your own$kept"
  if [ "$DRY_RUN" = 0 ]; then
    mkdir -p "$STATE"
    printf '%s\n' "$ours" > "$state"
  fi
}

# --- Plugins ----------------------------------------------------------------

list_plugins_claude() { claude plugin list --json </dev/null | jq -r '.[].id'; }
list_marketplaces_claude() { claude plugin marketplace list --json </dev/null | jq -r '.[].name'; }
install_claude() { quiet claude plugin install --scope user "$1"; }
upgrade_claude() { quiet claude plugin update --scope user "$1"; }
refresh_claude() { quiet claude plugin marketplace update "$1"; }

list_plugins_codex() { codex plugin list --json </dev/null | jq -r '.installed[].pluginId'; }
list_marketplaces_codex() { codex plugin marketplace list --json </dev/null | jq -r '.marketplaces[].name'; }
install_codex() { quiet codex plugin add "$1"; }
upgrade_codex() { quiet codex plugin add "$1"; }
refresh_codex() { quiet codex plugin marketplace upgrade "$1"; }

sync_plugins() {
  local agent="$1" label="$2" installed marketplaces first second third count=0
  if ! installed="$("list_plugins_$agent" 2>/dev/null)" \
    || ! marketplaces="$("list_marketplaces_$agent" 2>/dev/null)"; then
    warn "could not list the plugins of $label, so they were left alone"
    return 0
  fi
  while read -r first second third; do
    case "$first" in
      '' | '#'*) continue ;;
      marketplace)
        if ! grep -qxF "$second" <<<"$marketplaces"; then
          if [ "$DRY_RUN" = 1 ]; then
            info "$label: would add the marketplace $second"
          else
            quiet "$agent" plugin marketplace add "$third" \
              || warn "$label: could not add the marketplace $second"
          fi
        elif [ "$UPGRADE" = 1 ] && [ "$DRY_RUN" = 0 ]; then
          "refresh_$agent" "$second" || warn "$label: could not update the marketplace $second"
        fi
        continue
        ;;
    esac
    count=$((count + 1))
    if ! grep -qxF "$first" <<<"$installed"; then
      if [ "$DRY_RUN" = 1 ]; then
        info "$label: would install $first"
      else
        "install_$agent" "$first" || warn "$label: could not install $first"
      fi
    elif [ "$UPGRADE" = 1 ] && [ "$DRY_RUN" = 0 ]; then
      "upgrade_$agent" "$first" || warn "$label: could not update $first"
    fi
  done < "$AGENTS/plugins.txt"
  [ "$DRY_RUN" = 1 ] || info "$label: $count plugins checked"
}

# Antigravity can't add Claude's marketplaces, but it converts a Claude plugin
# from its folder, so this uses the copies Claude Code downloaded.
# `agy plugin import claude` would bring every plugin, not only the listed ones.
sync_plugins_agy() {
  local copies='[]' installed plugin _ name folder source count=0
  if ! installed="$(agy plugin list --json </dev/null 2>/dev/null | jq -c 'map({(.name): .source}) | add // {}')" \
    || [ -z "$installed" ]; then
    warn "could not list the plugins of Antigravity, so they were left alone"
    return 0
  fi
  if command -v claude >/dev/null 2>&1; then
    copies="$(claude plugin list --json </dev/null 2>/dev/null)" || copies='[]'
  fi
  while read -r plugin _; do
    case "$plugin" in '' | '#'* | marketplace) continue ;; esac
    count=$((count + 1))
    name="${plugin%@*}"
    source="$(jq -r --arg n "$name" '.[$n] // empty' <<<"$installed")"
    case "$source" in
      '') ;;
      antigravity-plugins-*) continue ;; # yours, from Google's marketplace
      *) [ "$UPGRADE" = 1 ] || continue ;;
    esac
    if [ "$DRY_RUN" = 1 ]; then
      [ -n "$source" ] || info "Antigravity: would install $name"
      continue
    fi
    folder="$(jq -r --arg p "$plugin" 'map(select(.id == $p))[0].installPath // empty' <<<"$copies")"
    if [ -z "$folder" ]; then
      warn "Antigravity: could not install $name, because Claude Code doesn't have it"
    else
      quiet agy plugin install "$folder" || warn "Antigravity: could not install $name"
    fi
  done < "$AGENTS/plugins.txt"
  [ "$DRY_RUN" = 1 ] || info "Antigravity: $count plugins checked"
}

# ----------------------------------------------------------------------------

main() {
  local wanted agent label
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1 ;;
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
  command -v jq >/dev/null 2>&1 || die "jq is not installed. Run ./install.sh first"
  wanted="$(jq -Sc ".mcpServers | $CLEAN" "$AGENTS/mcp.json")" || die "agents/mcp.json is not valid JSON"

  sync_skills
  for agent in claude codex agy; do
    case "$agent" in
      claude) label="Claude Code" ;;
      codex) label="Codex" ;;
      agy) label="Antigravity" ;;
    esac
    if ! command -v "$agent" >/dev/null 2>&1; then
      info "$label is not installed, skipped"
      continue
    fi
    sync_mcp "$agent" "$label" "$wanted"
    case "$agent" in
      agy) sync_plugins_agy ;;
      *) sync_plugins "$agent" "$label" ;;
    esac
  done
  [ "$WARNINGS" = 0 ]
}

main "$@"
