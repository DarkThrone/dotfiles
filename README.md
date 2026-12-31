# DarkThrone's dotfiles

A Mac setup built around Neovim, tmux and zsh. One chord moves between every pane, Caps Lock hides an arrow layer, and git takes spells.

These are my config files, for anyone that wants to use them. They might not work out of the box for you, but feel free to grab the bits and pieces that you need. You don't need to give me attribution, knowing they are useful to someone else is already good enough.

> [!NOTE]
> The configs are in [`dot-config`](https://github.com/DarkThrone/config) and the zsh helpers in [`dot-zim`](https://github.com/DarkThrone/dot-zim). Both are separate repos, added here as submodules.

## The site

It lives at <https://darkthrone.github.io/dotfiles/>:

| Page | Source | What it has |
|---|---|---|
| [Overview](https://darkthrone.github.io/dotfiles/) | [`docs/index.html`](docs/index.html) | Setup snippets, a map of the repos, a pane movement demo, the Caps Lock layer and the git spells |
| [Neovim keymaps](https://darkthrone.github.io/dotfiles/nvim-keymaps.html) | Generated from the config | Every keymap in the config, searchable by key, action, mode and file |

## How it fits together

```mermaid
flowchart LR
  ROOT["dotfiles<br/>this repo"]
  CONFIG["dot-config<br/>submodule"]
  ZIM["dot-zim<br/>submodule"]
  CI["publish-site.sh"]
  HOME["~/.config<br/>one symlink per app"]
  ZSH["zsh<br/>in this repo"]
  HOMEZSH["~/.zshrc, ~/.zimrc<br/>and ~/.config/zsh"]
  ZIMLOCAL["~/.zim-local<br/>loaded by ~/.zimrc"]
  SITE["GitHub Pages<br/>overview + keymaps"]
  AGENTS["Claude Code, Codex,<br/>Grok, Antigravity"]

  ROOT --> CONFIG -->|"stow"| HOME
  ROOT --> ZIM -->|"stow"| ZIMLOCAL
  ROOT --> ZSH -->|"stow"| HOMEZSH
  ROOT -->|"agents/sync.sh"| AGENTS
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

### Let an agent do it

Paste this into Claude Code, Codex or any agent that can run commands on your Mac:

```text
Set up this Mac with the dotfiles at https://github.com/DarkThrone/dotfiles.

1. Check that this is macOS and that git works. If Homebrew is missing, stop
   and give me the install command from https://brew.sh to run in my own
   terminal, because it asks for my password. Continue when I say it's done.
2. Clone the repo with its submodules into ~/dotfiles:
   git clone --recurse-submodules https://github.com/DarkThrone/dotfiles.git ~/dotfiles
   If ~/dotfiles already exists, don't overwrite it. If it's this repo, use it
   as it is. If it's something else, ask me where to clone.
3. Read README.md and install.sh, then run ./install.sh --dry-run.
4. Tell me in a few lines what will be installed, which of my files will be
   renamed to .pre-dotfiles, and what will be added to my coding agents.
   In the same message, ask for the name and email I want on my git commits,
   unless ~/.gitconfig.local already has them. Wait for my OK.
5. Save the name and email:
   git config --file ~/.gitconfig.local user.name "..."
   git config --file ~/.gitconfig.local user.email "..."
6. Run ./install.sh. It can take a long time, so run it in the background, send
   its output to a log file and check on it. If something needs my password,
   give me the command to run myself. It's safe to run again after a failure.
7. If it ends with warnings, fix what you can and run it again. Don't delete
   any .pre-dotfiles file, and don't edit files inside ~/dotfiles to get past
   an error. Tell me instead.
8. Compare ~/.zshrc.pre-dotfiles with the new setup, if it exists. List the
   lines I may still need and offer to move them to ~/.zshrc.local. Don't print
   tokens or passwords you find there.
9. Finish with what worked, what didn't, and the steps left for me from the end
   of the installer's output. Don't run ./macos.sh, but tell me what it does.
```

### Everything, by hand

Clone with submodules, preview, then install:

```shell
git clone --recurse-submodules https://github.com/DarkThrone/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh --dry-run
./install.sh
```

[`install.sh`](install.sh) is macOS only and safe to run again. It:

1. Installs Homebrew if it's missing, then whatever is missing from the [`Brewfile`](Brewfile). It doesn't upgrade anything, and it leaves alone any agent or app you installed another way.
2. Renames configs that are in the way, so `~/.config/nvim` becomes `~/.config/nvim.pre-dotfiles`. Nothing is deleted.
3. Links every folder in `dot-config` into `~/.config`, the zsh config and agent instructions into place, and the zsh helpers into `~/.zim-local`, with [GNU Stow](https://www.gnu.org/software/stow/).
4. Gives every coding agent the same [skills, MCP servers and plugins](#coding-agents).
5. Asks for your git name and email the first time, and signs your commits with your SSH key.
6. Installs stable Rust and the latest LTS Node, unless you already have a default.
7. Installs the Zim modules, restores the pinned Neovim plugins and downloads TPM, the tmux plugin manager.
8. Builds and runs a small program in every language from a new shell, so a wrong path shows up right away.

| Option | What it does |
|---|---|
| `--dry-run` | Show every step and change nothing |
| `--links-only` | Skip Homebrew packages and toolchains |
| `--no-apps` | Skip Ghostty and Karabiner-Elements |
| `--upgrade` | Also upgrade the Brewfile tools and Rust. `./update.sh` uses this |

It replaces `~/.zshrc` and `~/.zimrc`, and keeps the old ones as `.pre-dotfiles`. Do these yourself:

- Move anything you still need from `~/.zshrc.pre-dotfiles` to `~/.zshrc.local`.
- Start tmux, then press `Ctrl-A` and `Shift-I` to install its plugins.
- Add your SSH key to GitHub as a signing key, so your commits show as verified. The installer prints the commands.
- Set up the Mac itself with `./macos.sh`, described below.

### macOS settings

```shell
./macos.sh --dry-run
./macos.sh
```

| Area | What it sets |
|---|---|
| Keyboard | Fast key repeat with a short delay, and holding a key repeats it instead of offering accents. No autocorrect, automatic capitals, smart quotes or smart dashes |
| Finder | File extensions, hidden files and the path bar are visible. List view, folders first, search in the current folder, no `.DS_Store` files on network drives |
| Dock | Hides, comes back without a delay, shows no recent apps, and keeps spaces in order |
| Screenshots | Saved to `~/Pictures/Screenshots`, without window shadows |
| `sudo` | Accepts Touch ID. It needs your password once, or skip it with `--no-touch-id` |

It saves the old values first, and `./macos.sh --undo` puts them back.

### Undo

From the repo, remove the links, then rename anything ending in `.pre-dotfiles` back:

```shell
stow -D -t ~/.config dot-config
stow -D -d dot-zim -t ~/.zim-local modules
stow -D -d zsh -t ~/.config config
stow -D --dotfiles -d zsh -t ~ home
stow -D -d agents -t ~/.claude claude
stow -D -d agents -t ~/.codex codex
stow -D -d agents -t ~/.gemini gemini
find ~/.agents/skills ~/.claude/skills -type l -lname "$PWD/dot-config/agents/*" -delete
```

MCP servers and plugins stay installed. Remove them with `claude mcp remove`, `codex mcp remove` and each agent's `plugin` command.

For the macOS settings, run `./macos.sh --undo`.

## What's inside

| Folder | Goes to | Highlights |
|---|---|---|
| `dot-config/nvim` | `~/.config/nvim` | Neovim 0.12+, native LSP, blink completion, snacks pickers, harpoon, oil, debugging and tests. Plugin versions are pinned |
| `dot-config/tmux` | `~/.config/tmux` | `Ctrl-A` prefix, `\|` and `-` to split, pane movement shared with Neovim, plugins through TPM |
| `dot-config/git` | `~/.config/git` | `diff-so-fancy`, graph logs (`lg`), repo-wide grep (`gra`) and the spells below |
| `dot-config/karabiner` | `~/.config/karabiner` | Caps Lock layer |
| `dot-config/lazygit`, `yazi`, `bat`, `btop` | `~/.config` | The Catppuccin Frappe theme, to match Ghostty. lazygit shows diffs with `diff-so-fancy` |
| `dot-config/ghostty` | `~/.config/ghostty` | Catppuccin Frappe, blurred background, left Option as Alt |
| `agents` | `~/.claude`, `~/.codex`, `~/.gemini`, `~/.agents` | One set of instructions, skills, MCP servers and plugins for [every coding agent](#coding-agents) |
| `zsh/home` | `~/.zshrc`, `~/.zimrc` | A short loader and the Zim module list |
| `zsh/config/zsh` | `~/.config/zsh` | The zsh config, [split by topic](#zsh) |
| `dot-zim/modules` | `~/.zim-local` | `gco`, `gadd` and `get_tests` |

### Tools in the Brewfile

| For | Tools |
|---|---|
| The configs | `stow`, `neovim`, `tree-sitter-cli`, `tmux`, `fzf`, `fd`, `ripgrep`, `diff-so-fancy`, JetBrainsMono Nerd Font |
| Git and files | `gh`, `lazygit`, `yazi` |
| Every day | `bat`, `eza`, `zoxide`, `btop`, `tealdeer`, `direnv` |
| Development | `jq`, `yq`, `xh`, `ast-grep`, `hyperfine`, `lazydocker`, `glow` |
| Languages | `rustup`, `go`, `fnm`, `pnpm`, `yarn`, `bun`, `odin`, `ols`, `llvm`, `cmake`, `ninja` |
| Disk space | `dust`, `duf` |
| Coding agents | `claude-code`, `codex`, `grok-build`, `antigravity-cli`, `github-mcp-server`, `typescript-language-server` |
| Apps | Ghostty, Karabiner-Elements |

`antigravity-cli` is there instead of `gemini-cli`, which Google retired and Homebrew disabled in December 2026.

## Languages

| Language | Comes from | Good to know |
|---|---|---|
| Rust | `rustup` | Follows `rust-toolchain.toml`. Has clippy, rustfmt and rust-analyzer |
| Go | `go` | `go install` puts tools in `~/go/bin`, which is on `PATH` |
| Node | `fnm` | Switches on `cd`, from `.nvmrc` or `.node-version`. Run `fnm install --use` in a project to get its version |
| Bun | `bun` | `bun add -g` puts tools in `~/.bun/bin`, which is on `PATH` |
| Odin | `odin`, `ols` | `ols` is the language server and brings `odinfmt` |
| C and C++ | `llvm`, `cmake`, `ninja` | `CC` and `CXX` are Homebrew's clang. The SDK and `lldb-dap` come from Apple's Command Line Tools |

Test all of them from any terminal:

```shell
./scripts/check-toolchains.sh
```

Neovim installs its own language servers with Mason.

## Coding agents

Claude Code, Codex, Grok and Antigravity get the same setup from one place:

| What | Where it lives | How it gets there |
|---|---|---|
| Instructions | `agents/AGENTS.md` | Linked for Claude Code, Codex and Antigravity. Grok reads Claude's |
| Skills | `dot-config/agents` | Each skill is linked into `~/.agents/skills` and `~/.claude/skills` |
| MCP servers | [`agents/mcp.json`](agents/mcp.json) | Added to Claude Code, Codex and Antigravity. Grok reads Claude's |
| Plugins | [`agents/plugins.txt`](agents/plugins.txt) | Installed in Claude Code and Codex. Antigravity gets a converted copy of Claude's, and Grok loads Claude's |

After changing any of them, run `agentsync`, or `agents/sync.sh` here. `install.sh` and `dotup` run it too. `--dry-run` shows what it would do.

- **Your own additions stay.** A skill or MCP server you added yourself is left alone, even if one here has the same name. The script lists those as "kept your own".
- **Taking something off the list.** An MCP server is removed from every agent, unless you changed it there. A skill's links are removed. A plugin stays installed until you remove it.
- **No tokens in git.** The GitHub server gets its token from `gh`, so run `gh auth login` once. It can do whatever that login can do.
- **Playwright** opens Google Chrome, which the `Brewfile` doesn't install.

A server in `mcp.json` has a `command`, `args` and `env`, or a `url`. If a remote server needs a login, sign in from each agent, for example with `codex mcp login`.

## A quick tour

### Panes

| Keys | What it does |
|---|---|
| `Ctrl-Shift-H/J/K/L` | Move left, down, up or right across Neovim splits, terminals inside Neovim and tmux panes |
| `Ctrl-A` then `\|` or `-` | Split the tmux pane |
| `Ctrl-A` then `Shift-H/J/K/L` | Resize the tmux pane, repeatable |
| `Ctrl-A` then `f` | Pick a project from `~/personal` and jump to its session |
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

`~/.zshrc` loads these files from `~/.config/zsh`, in this order:

| File | What goes there |
|---|---|
| `options.zsh` | History, key bindings, editor |
| `path.zsh` | Homebrew and `~/.local/bin` |
| `toolchains.zsh` | Rust, Go, Node, Bun, Odin, C and C++ |
| `plugins.zsh` | Zim. The modules are listed in `~/.zimrc` |
| `tools.zsh` | fzf, zoxide, direnv and lazygit |
| `aliases.zsh` | Aliases. `ls`, `ll`, `la` and `lt` (a tree) use eza |
| `functions.zsh` | `vimcfg` and `zcfg` open the configs, `uzsh` restarts the shell, `proj` picks a project, `dotup` updates everything |

Anything for one machine only goes in `~/.zshrc.local`. It loads last and isn't in git.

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

**Update everything.** Run `dotup` from anywhere, or `./update.sh` here. It pulls this repo, moves the submodules to their pinned commits, upgrades the Brewfile tools and Rust, then runs the toolchain check. A submodule with work that isn't pinned yet is left alone. Node stays on your default version.

**Look for projects in more folders.** Set `PROJECT_DIRS` in `~/.zshrc.local`, for example `export PROJECT_DIRS="$HOME/personal:$HOME/work"`, then restart tmux.

**Change what the coding agents are told.** Edit `agents/AGENTS.md`. Logins, settings and history stay in each agent's own folder, outside git.

**Add a skill.** Create `dot-config/agents/skills/<name>/SKILL.md` and run `agentsync`. Skills that have their own repo are submodules in `dot-config/agents`.

**Change a config.** Commit and push inside the submodule first, then move the pin here:

```shell
cd dot-config && git switch main     # edit, commit, push
cd .. && git add dot-config && git commit -m "Update dot-config"
```

**Add a tool.** Add it to the `Brewfile` and run `./install.sh` again.

**Add a config.** Create a folder in `dot-config` with the name it has in `~/.config`, then run `./install.sh --links-only`.

**Add a zsh file.** Create it in `zsh/config/zsh`, then add its name to the list in `zsh/home/dot-zshrc`.

**Update Neovim plugins.** Run `:Lazy sync` and commit `lazy-lock.json`. On other machines run `nvim --headless "+Lazy! restore" +qa`.

**Preview the keymap page.** Run `:GenerateKeymapDoc` in Neovim. It writes `docs/keymaps.html` inside the Neovim config and opens it.

**Publish the site.** Run `scripts/publish-site.sh` after a change to `docs/` or the Neovim keymaps. It builds both pages and pushes them to the `gh-pages` branch, which GitHub Pages serves.

**Push from a submodule.** They are cloned over HTTPS. To push over SSH, run `git -C dot-config remote set-url --push origin git@github.com:DarkThrone/config.git`.

## Troubleshooting

- **`Ctrl-Shift-H` acts like `Ctrl-H`.** The terminal has to report them separately. Reload tmux with `Ctrl-A` then `r`, and check nothing else grabs the keys.
- **Treesitter parsers don't build.** You need Neovim 0.12+ and the `tree-sitter` CLI, which is the `tree-sitter-cli` formula.
- **`node` is the wrong version.** Run `fnm current` in the project. If the pinned version is missing, run `fnm install --use` there.
- **The wrong copy of a tool runs.** `whence -a go` lists every copy in the order they are found. Homebrew comes before `~/.cargo/bin`, `~/go/bin` and `~/.bun/bin`.
- **`git status` shows changes in `zsh/home/dot-zshrc`.** Some installers add lines to `~/.zshrc`, which is a link to it. Move them to `~/.zshrc.local`.
- **An MCP server doesn't start.** Run `claude mcp list` in a project you've opened in Claude Code. It tries each one. They need `node` or `gh` from your shell, so an agent opened from the Dock may not find them.
- **Grok says it has no MCP servers.** `grok mcp list` only shows its own. `grok inspect` shows the ones it reads from Claude Code.
- **Icons show up as boxes.** Install JetBrainsMono Nerd Font.
- **Commits have the wrong author.** Your name, email and signing key are in `~/.gitconfig.local`. A `[user]` block in `~/.gitconfig` wins over it.
- **Commits fail to sign.** If your SSH key has a passphrase, load it with `ssh-add --apple-use-keychain`. To stop signing, run `git config --file ~/.gitconfig.local commit.gpgSign false`.
- **`sudo` still wants a password in tmux.** Touch ID may not work inside tmux. Use the password, or a terminal window outside tmux.
