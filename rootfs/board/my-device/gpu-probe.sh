#!/bin/sh
# Stable entry point for the packaged EGL/GLES diagnostics.
set -eu
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec "$SCRIPT_DIR/run-egl-probes.sh" "$@"
