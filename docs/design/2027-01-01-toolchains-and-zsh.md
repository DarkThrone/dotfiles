# Toolchains and a split zsh config

**Why:** a new Mac should come up ready for Rust, Go, Node, Bun, Odin and C/C++, with the right copies on `PATH`. The zsh config should be several small files instead of one long one.

## Decisions

- **Everything comes from Homebrew**, like the rest of the installer. Rust and Node still pick versions per project, through `rustup` and `fnm`.
- **fnm for Node.** It reads `.nvmrc` and `.node-version` and switches on `cd`. nvm took about 0.5s of a 0.6s shell start. Homebrew's own `node` ignores the version a project pins.
- **`~/.zshrc` is a loader** for `~/.config/zsh/*.zsh`, in a fixed order. Moving everything under `ZDOTDIR` was the alternative, but tools that add lines to `~/.zshrc` would then have no effect.
- **The files live in `zsh/` in this repo**, not in the private `dot-config`, so they work without access to it.
- **`~/.zshrc.local` is for one machine only.** It loads last and is never in git. Work config goes there.
- **Homebrew's clang is `CC` and `CXX`.** The SDK and `lldb-dap` come from Apple's Command Line Tools.
- **Language servers stay with Mason** inside Neovim. `rust-analyzer` and `ols` are also installed for use outside it.

## Not included

- Upgrading toolchains that are already installed.
- Removing nvm, Homebrew's `node` or other copies already on the machine.
- Moving lines from an old `~/.zshrc`. The installer keeps the old file and says where it is.

## Done when

- `scripts/check-toolchains.sh` builds and runs a small program in each language from a new login shell.
- Running the installer again changes nothing.
