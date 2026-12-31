#!/bin/bash
# Builds and runs a tiny program in each language, using whatever is on PATH.
# To test the zsh config from scratch:
#   env -i HOME="$HOME" TERM="$TERM" zsh -lic ./scripts/check-toolchains.sh

set -uo pipefail

DIR="$(mktemp -d)"
trap 'rm -rf "$DIR"' EXIT
FAILED=0

# check NAME COMMAND...: the command must print "hello" as its last line.
check() {
  local name="$1" out
  shift
  if out="$("$@" 2>&1)" && [ "$(printf '%s\n' "$out" | tail -n 1)" = hello ]; then
    printf '    ok      %s\n' "$name"
  else
    FAILED=$((FAILED + 1))
    printf '    FAILED  %s\n' "$name"
    printf '%s\n' "$out" | tail -n 5 | sed 's/^/            /'
  fi
}

# has TOOL ARGS...: the tool must be on PATH and run.
has() {
  local out
  if out="$("$@" 2>&1)"; then
    printf '    ok      %-14s %s\n' "$1" "$(command -v "$1")"
  else
    FAILED=$((FAILED + 1))
    printf '    FAILED  %-14s %s\n' "$1" "$(printf '%s\n' "$out" | tail -n 1)"
  fi
}

# present TOOL: for tools with no command that exits.
present() {
  if command -v "$1" >/dev/null 2>&1; then
    printf '    ok      %-14s %s\n' "$1" "$(command -v "$1")"
  else
    FAILED=$((FAILED + 1))
    printf '    FAILED  %-14s not found\n' "$1"
  fi
}

on_path() {
  case ":$PATH:" in
    *":$1:"*) printf '    ok      %s is on PATH\n' "$1" ;;
    *)
      FAILED=$((FAILED + 1))
      printf '    FAILED  %s is not on PATH\n' "$1"
      ;;
  esac
}

mkdir -p "$DIR"/{rust/src,go,js,odin,c,cmake}

cat > "$DIR/rust/Cargo.toml" <<'SRC'
[package]
name = "hello"
version = "0.0.0"
edition = "2021"
SRC
echo 'fn main() { println!("hello"); }' > "$DIR/rust/src/main.rs"

cat > "$DIR/go/main.go" <<'SRC'
package main

import "fmt"

func main() { fmt.Println("hello") }
SRC

echo 'console.log("hello");' > "$DIR/js/hello.js"
echo 'const word: string = "hello"; console.log(word);' > "$DIR/js/hello.ts"

cat > "$DIR/odin/main.odin" <<'SRC'
package main

import "core:fmt"

main :: proc() { fmt.println("hello") }
SRC

cat > "$DIR/c/hello.c" <<'SRC'
#include <stdio.h>
int main(void) { puts("hello"); return 0; }
SRC
cat > "$DIR/c/hello.cpp" <<'SRC'
#include <iostream>
#include <ranges>
#include <string>
#include <vector>
int main() {
  const std::vector<std::string> words{"bye", "hello"};
  for (const auto& word : words | std::views::drop(1)) std::cout << word << '\n';
}
SRC
cat > "$DIR/cmake/CMakeLists.txt" <<'SRC'
cmake_minimum_required(VERSION 3.20)
project(hello CXX)
set(CMAKE_CXX_STANDARD 20)
add_executable(hello ../c/hello.cpp)
SRC

c_hello() { "${CC:-cc}" "$DIR/c/hello.c" -o "$DIR/c/c" && "$DIR/c/c"; }
cpp_hello() { "${CXX:-c++}" -std=c++20 "$DIR/c/hello.cpp" -o "$DIR/c/cpp" && "$DIR/c/cpp"; }
cmake_hello() {
  cmake -S "$DIR/cmake" -B "$DIR/cmake/build" -G Ninja \
    && cmake --build "$DIR/cmake/build" \
    && "$DIR/cmake/build/hello"
}

echo "  Rust"
has cargo --version
has cargo-clippy --version
has rustfmt --version
has rust-analyzer --version
check "cargo run" cargo run --quiet --manifest-path "$DIR/rust/Cargo.toml"
on_path "$HOME/.cargo/bin"

echo "  Go"
has go version
check "go run" go run "$DIR/go/main.go"
on_path "$(go env GOPATH 2>/dev/null)/bin"

echo "  Node"
has node --version
has npm --version
has pnpm --version
has yarn --version
check "node" node "$DIR/js/hello.js"

echo "  Bun"
has bun --version
check "bun, TypeScript" bun "$DIR/js/hello.ts"

echo "  Odin"
has odin version
present ols # `ols --version` starts the server and never exits
check "odin run" odin run "$DIR/odin" -out:"$DIR/odin/hello"

echo "  C and C++"
has clang --version
has clangd --version
check "C with ${CC:-cc}" c_hello
check "C++20 with ${CXX:-c++}" cpp_hello
check "CMake and Ninja" cmake_hello
has xcrun --find lldb-dap

if [ "$FAILED" -gt 0 ]; then
  printf '\n  %s check(s) failed.\n' "$FAILED"
  exit 1
fi
printf '\n  Every toolchain works.\n'
