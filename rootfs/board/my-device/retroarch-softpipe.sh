#!/bin/sh
# Explicit CPU/software fallback for diagnostics; not the default game launcher.
set -eu
BASE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export LD_LIBRARY_PATH="$BASE_DIR/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export GBM_BACKENDS_PATH="$BASE_DIR/lib/gbm"
export LIBGL_DRIVERS_PATH="$BASE_DIR/lib/dri"
export LIBGL_ALWAYS_SOFTWARE=true
export GALLIUM_DRIVER=softpipe
export MESA_SHADER_CACHE_DIR="${MESA_SHADER_CACHE_DIR:-${HOME:-/home/player}/.cache/goodluckos-mesa-softpipe}"
export MESA_SHADER_CACHE_MAX_SIZE="${MESA_SHADER_CACHE_MAX_SIZE:-32M}"
mkdir -p "$MESA_SHADER_CACHE_DIR"
exec /usr/bin/retroarch "$@"
