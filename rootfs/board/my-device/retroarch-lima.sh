#!/bin/sh
# Launches system RetroArch with isolated Mesa/Lima userspace libraries.
set -eu
BASE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export LD_LIBRARY_PATH="$BASE_DIR/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export GBM_BACKENDS_PATH="$BASE_DIR/lib/gbm"
export LIBGL_DRIVERS_PATH="$BASE_DIR/lib/dri"
export GALLIUM_DRIVER=lima
unset LIBGL_ALWAYS_SOFTWARE
export MESA_SHADER_CACHE_DIR="${MESA_SHADER_CACHE_DIR:-${HOME:-/home/player}/.cache/goodluckos-mesa-lima}"
export MESA_SHADER_CACHE_MAX_SIZE="${MESA_SHADER_CACHE_MAX_SIZE:-32M}"
mkdir -p "$MESA_SHADER_CACHE_DIR"
exec /usr/bin/retroarch "$@"
