#!/usr/bin/env bash
# Build touchHLE v0.3.0 with the patches in patches/, inside WSL2 (Ubuntu).
# Safe to run again, also after the patches have changed.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src=${MC2_SRC:-$HOME/touchHLE-src}

say() { printf '\n== %s\n' "$*"; }

say "Ubuntu packages"
pkgs=(build-essential cmake git curl ca-certificates pkg-config libboost-dev
      libgl-dev libegl-dev libgles-dev libx11-dev libxext-dev libxrandr-dev
      libxcursor-dev libxi-dev libxfixes-dev libxss-dev libpulse-dev libasound2-dev libsndio-dev
      libgl1-mesa-dri mesa-utils)
missing=()
for p in "${pkgs[@]}"; do
  dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'ok installed' || missing+=("$p")
done
if ((${#missing[@]})); then
  sudo=sudo; [ "$(id -u)" = 0 ] && sudo=
  $sudo apt-get update
  $sudo apt-get install -y "${missing[@]}"
fi

say "Rust"
# shellcheck disable=SC1091
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
if ! command -v cargo >/dev/null; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
  # shellcheck disable=SC1091
  . "$HOME/.cargo/env"
fi
cargo --version

say "touchHLE source"
if [ ! -d "$src/.git" ]; then
  git clone -c advice.detachedHead=false --depth 1 --branch v0.3.0 https://github.com/touchHLE/touchHLE "$src"
fi
git -C "$src" submodule update --init --depth 1

say "Patches"
bash "$here/patches/apply.sh" "$src"

say "Compiling"
cd "$src"
cargo build --release
say "Done: $src/target/release/touchHLE"
