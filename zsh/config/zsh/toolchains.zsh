# Rust, Go, Node, Bun, Odin and C/C++.
# Run scripts/check-toolchains.sh in the dotfiles repo to test all of it.

# Homebrew keeps these two off PATH because macOS or another formula ships the
# same names. HOMEBREW_PREFIX comes from path.zsh.
_rustup="${HOMEBREW_PREFIX:-/opt/homebrew}/opt/rustup/bin"
_llvm="${HOMEBREW_PREFIX:-/opt/homebrew}/opt/llvm/bin"

# Rust: cargo, rustc and friends are rustup proxies, so rust-toolchain.toml works.
[[ -d ${_rustup} ]] && path=("${_rustup}" $path)

# C and C++: Homebrew's clang, clangd and clang-format.
if [[ -x ${_llvm}/clang ]]; then
  path=("${_llvm}" $path)
  export CC="${_llvm}/clang"
  export CXX="${_llvm}/clang++"
  # Homebrew's llvm has no `cc` or `gcc`, so these would be Apple's.
  alias cc="${CC}"
  alias gcc="${CC}"
fi
unset _rustup _llvm

# Where `go install`, `cargo install`, `bun add -g` and `pnpm add -g` put things.
# They come after Homebrew, so an old copy never hides a managed one.
export GOPATH="${HOME}/go"
export BUN_INSTALL="${HOME}/.bun"
export PNPM_HOME="${HOME}/Library/pnpm"
path+=(
  "${HOME}/.cargo/bin"
  "${GOPATH}/bin"
  "${BUN_INSTALL}/bin"
  "${PNPM_HOME}/bin"
)

# Node: fnm switches version on `cd`, using .nvmrc or .node-version.
if (( ${+commands[fnm]} )); then
  # A shell started from another one inherits its fnm folder. Drop it.
  path=(${path:#*/fnm_multishells/*})
  eval "$(fnm env --use-on-cd --version-file-strategy=recursive --shell zsh)"
  # The hook only runs on `cd`, so also check the folder this shell opened in.
  # With no input it reports a missing version instead of asking to install it.
  fnm --log-level=error use --silent-if-unchanged </dev/null
fi

export PATH
