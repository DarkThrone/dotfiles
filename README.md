# DarkThrone's dotfiles

A Mac setup built around Neovim, tmux and zsh. One chord moves between every pane, Caps Lock hides an arrow layer, and git takes spells.

These are my config files, for anyone that wants to use them. They might not work out of the box for you, but feel free to grab the bits and pieces that you need. You don't need to give me attribution, knowing they are useful to someone else is already good enough.

> [!NOTE]
> `dot-config` is a private repo, so cloning everything only works if you have access to it. `dot-zim` is public, and the site shows every Neovim keymap.

## The site

Every push to `main` publishes <https://darkthrone.github.io/dotfiles/>:

| Page | Source | What it has |
|---|---|---|
| [Overview](https://darkthrone.github.io/dotfiles/) | [`docs/index.html`](docs/index.html) | Setup snippets, a map of the repos, a pane movement demo, the Caps Lock layer and the git spells |
| [Neovim keymaps](https://darkthrone.github.io/dotfiles/nvim-keymaps.html) | Generated in CI | Every keymap in the config, searchable by key, action, mode and file |

## How it fits together

```mermaid
flowchart LR
  ROOT["dotfiles<br/>this repo"]
  CONFIG["dot-config<br/>submodule, private"]
  ZIM["dot-zim<br/>submodule, public"]
  CI["pages.yml<br/>runs on push to main"]
  HOME["~/.config<br/>one symlink per app"]
  ZIMRC["~/.zimrc<br/>two zmodule lines"]
  SITE["GitHub Pages<br/>overview + keymaps"]

  ROOT --> CONFIG -->|"stow"| HOME
  ROOT --> ZIM -->|"stow, then zimfw"| ZIMRC
  ROOT --> CI --> SITE
  CONFIG -.->|"keymaps read from the Lua source"| CI
```

## Setup

### Just the zsh helpers

This works for anyone who uses [Zimfw](https://zimfw.sh). Add the modules to `~/.zimrc`:

```zsh
zmodule DarkThrone/dot-zim --root modules/gitgud
zmodule DarkThrone/dot-zim --root modules/yarngud
```

Then run `zimfw install`. The helpers need `fzf`, `git` and `fd`.

### Everything

Clone with submodules, preview, then install. The submodules use SSH, so you need a key on your GitHub account:

```shell
git clone --recurse-submodules https://github.com/DarkThrone/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh --dry-run
./install.sh
```

[`install.sh`](install.sh) is macOS only and safe to run again. It:

1. Installs Homebrew if it's missing, then whatever is missing from the [`Brewfile`](Brewfile). It doesn't upgrade anything, and it leaves alone any agent or app you installed another way.
2. Renames configs that are in the way, so `~/.config/nvim` becomes `~/.config/nvim.pre-dotfiles`. Nothing is deleted.
3. Links every folder in `dot-config` into `~/.config`, and the zsh helpers into `~/.zim-local`, with [GNU Stow](https://www.gnu.org/software/stow/).
4. Restores the pinned Neovim plugins and downloads TPM, the tmux plugin manager.

| Option | What it does |
|---|---|
| `--dry-run` | Show every step and change nothing |
| `--links-only` | Skip Homebrew packages |
| `--no-apps` | Skip Ghostty, WezTerm and Karabiner-Elements |

It never edits your shell files. Do these yourself:

- Add the zsh helpers to `~/.zimrc`, then run `zimfw install`:

  ```zsh
  zmodule ${HOME}/.zim-local/gitgud
  zmodule ${HOME}/.zim-local/yarngud
  ```

- Turn on zoxide in `~/.zshrc`: `eval "$(zoxide init zsh)"`
- Start tmux, then press `Ctrl-A` and `Shift-I` to install its plugins.
- Put your own name and email in the `[user]` block of `dot-config/git/config`.

### Undo

From the repo, remove the links, then rename any `.pre-dotfiles` folder back:

```shell
stow -D -t ~/.config dot-config
stow -D -d dot-zim -t ~/.zim-local modules
```

## What's inside

| Folder | Goes to | Highlights |
|---|---|---|
| `dot-config/nvim` | `~/.config/nvim` | Neovim 0.12+, native LSP, blink completion, snacks pickers, harpoon, oil, debugging and tests. Plugin versions are pinned |
| `dot-config/tmux` | `~/.config/tmux` | `Ctrl-A` prefix, `\|` and `-` to split, pane movement shared with Neovim, plugins through TPM |
| `dot-config/git` | `~/.config/git` | `diff-so-fancy`, graph logs (`lg`), repo-wide grep (`gra`) and the spells below |
| `dot-config/karabiner` | `~/.config/karabiner` | Caps Lock layer |
| `dot-config/ghostty` | `~/.config/ghostty` | Catppuccin Frappe, blurred background, left Option as Alt |
| `dot-config/wezterm` | `~/.config/wezterm` | Tokyo Night, `Ctrl-Shift-E` renames the tab |
| `dot-zim/modules` | `~/.zim-local` | `gco`, `gadd` and `get_tests` |

### Tools in the Brewfile

| For | Tools |
|---|---|
| The configs | `stow`, `neovim`, `tree-sitter-cli`, `tmux`, `fzf`, `fd`, `ripgrep`, `diff-so-fancy`, JetBrainsMono Nerd Font |
| Git and files | `gh`, `lazygit`, `yazi` |
| Every day | `bat`, `eza`, `zoxide`, `btop`, `tealdeer` |
| Development | `jq`, `yq`, `xh`, `ast-grep`, `hyperfine`, `lazydocker`, `glow` |
| Disk space | `dust`, `duf` |
| Coding agents | `claude-code`, `codex`, `grok-build`, `antigravity-cli` |
| Apps | Ghostty, WezTerm, Karabiner-Elements |

`antigravity-cli` is there instead of `gemini-cli`, which Google retired and Homebrew disabled in December 2026.

## A quick tour

### Panes

| Keys | What it does |
|---|---|
| `Ctrl-Shift-H/J/K/L` | Move left, down, up or right across Neovim splits, terminals inside Neovim and tmux panes |
| `Ctrl-A` then `\|` or `-` | Split the tmux pane |
| `Ctrl-A` then `Shift-H/J/K/L` | Resize the tmux pane, repeatable |
| `Ctrl-A` then `r` | Reload `tmux.conf` |

Plain `Ctrl-L` is left alone, so it still clears the shell and Neovim's multicursors.

### Caps Lock layer

Tap Caps Lock for Escape. Hold it for:

| Keys | What it does |
|---|---|
| `H/J/K/L` | Arrow keys |
| `U`, `I` | Home, End |
| `F`, `G` | Move by word |
| `A/S/D/W` | Select left, down, right, up |
| `Q`, `E` | Select by word |
| `'` | The real Caps Lock |

### Neovim

The leader key is `Space`. These are the ones to learn first. The rest are in the [cheatsheet](https://darkthrone.github.io/dotfiles/nvim-keymaps.html).

| Keys | What it does |
|---|---|
| `<leader><space>` | Find files |
| `<leader>sg` | Grep the project |
| `<leader>sk` | Search the keymaps from inside Neovim |
| `<leader>a`, `<leader>1` to `4` | Add a file to Harpoon, jump to one |
| `-` | Open the parent directory in oil |
| `<leader>Bb` | Detect the build system and build |

### zsh

| Command | What it does |
|---|---|
| `gco` | Pick a branch, with its last 10 commits as a preview |
| `gadd` | Pick changed files to stage. `Shift-Tab` selects several |
| `get_tests` | Find test files. `Ctrl-T` switches between unit and integration |

### Git spells

| Spell | Command | | Spell | Command |
|---|---|---|---|---|
| `enchant` | `add` | | `brew` | `commit` |
| `smite` | `push --force-with-lease` | | `conjure` | `pull` |
| `curse` | `checkout` | | `mix` | `merge` |
| `banish` | `rm` | | `exorcise` | `rm --cached` |
| `obliterate` | `reset` | | `sacrifice` | `reset --hard` |
| `divine` | `log` | | `teleport` | `mv` |

## Maintenance

**Change a config.** Commit and push inside the submodule first, then move the pin here:

```shell
cd dot-config && git switch main     # edit, commit, push
cd .. && git add dot-config && git commit -m "Update dot-config"
```

**Add a tool.** Add it to the `Brewfile` and run `./install.sh` again.

**Add a config.** Create a folder in `dot-config` with the name it has in `~/.config`, then run `./install.sh --links-only`.

**Update Neovim plugins.** Run `:Lazy sync` and commit `lazy-lock.json`. On other machines run `nvim --headless "+Lazy! restore" +qa`.

**Preview the keymap page.** Run `:GenerateKeymapDoc` in Neovim. It writes `docs/keymaps.html` inside the Neovim config and opens it.

**Publishing.** [`pages.yml`](.github/workflows/pages.yml) checks out the pinned `dot-config` with a read-only deploy key, stored as the `CONFIG_DEPLOY_KEY` secret. Only the two HTML pages are published.

## Troubleshooting

- **`Ctrl-Shift-H` acts like `Ctrl-H`.** The terminal has to report them separately. Reload tmux with `Ctrl-A` then `r`, and check nothing else grabs the keys. `wezterm.lua` already frees the ones WezTerm uses.
- **Treesitter parsers don't build.** You need Neovim 0.12+ and the `tree-sitter` CLI, which is the `tree-sitter-cli` formula.
- **Icons show up as boxes.** Install JetBrainsMono Nerd Font.
- **Commits have the wrong author.** Edit the `[user]` block in `dot-config/git/config`.
