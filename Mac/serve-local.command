#!/bin/zsh
set -eu
cd "${0:A:h}/../Backend"
umask 077
export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"
export UV_CACHE_DIR="$PWD/.uv-cache"
exec uv run --locked --no-dev python ../Mac/local.py serve
