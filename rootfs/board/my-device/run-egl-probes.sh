#!/bin/sh
# Usage: run-egl-probes.sh [DRM_NODE] [LOG_PATH]
# Tests each DRM node until it finds Lima; Softpipe is tested independently.
set -u

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PREFIX=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
PROBE=${PROBE:-"$SCRIPT_DIR/egl-gles-probe"}
REQUESTED_NODE=${1:-}
LOG=${2:-/tmp/goodluckos-lima-egl-probe.log}
DRM_INFO=${DRM_INFO:-"$PREFIX/bin/drm_info"}
FAIL=0
LIMA_PASS=0

[ -x "$PROBE" ] || { echo "Probe missing: $PROBE" >&2; exit 2; }
export LD_LIBRARY_PATH="$PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export GBM_BACKENDS_PATH="$PREFIX/lib/gbm"
export LIBGL_DRIVERS_PATH="$PREFIX/lib/dri"
export MESA_SHADER_CACHE_DIR="${MESA_SHADER_CACHE_DIR:-${HOME:-/home/player}/.cache/goodluckos-mesa}"
export MESA_SHADER_CACHE_MAX_SIZE="${MESA_SHADER_CACHE_MAX_SIZE:-32M}"
mkdir -p "$MESA_SHADER_CACHE_DIR" 2>/dev/null || true

{
    echo "DATE=$(date -Is 2>/dev/null || date)"
    echo "KERNEL=$(uname -a)"
    echo "CMDLINE=$(cat /proc/cmdline 2>/dev/null)"
    echo "PREFIX=$PREFIX"
    echo "MESA_SHADER_CACHE_DIR=$MESA_SHADER_CACHE_DIR"
    echo "--- MEMORY ---"
    cat /proc/meminfo 2>/dev/null
    echo "--- DRM NODES ---"
    ls -l /dev/dri 2>&1
    echo "--- DRM INFO ---"
    if [ -x "$DRM_INFO" ]; then "$DRM_INFO" 2>&1; elif command -v drm_info >/dev/null 2>&1; then drm_info 2>&1; else echo "drm_info unavailable"; fi
    echo "--- LIMA KERNEL MESSAGES ---"
    dmesg 2>/dev/null | grep -iE 'lima|sun4i-drm|gpu' | tail -n 80 || true
} > "$LOG"

run_case() {
    name=$1
    shift
    {
        echo
        echo "========== $name =========="
        if "$@"; then
            echo "EXIT_CODE=0"
            return 0
        else
            result=$?
            echo "EXIT_CODE=$result"
            return "$result"
        fi
    } >> "$LOG"
}

# Do not inherit a software-only override into the hardware test.
unset LIBGL_ALWAYS_SOFTWARE

if [ -n "$REQUESTED_NODE" ]; then
    CANDIDATES=$REQUESTED_NODE
else
    CANDIDATES=""
    for candidate in /dev/dri/renderD* /dev/dri/card*; do
        [ -e "$candidate" ] && CANDIDATES="$CANDIDATES $candidate"
    done
fi

for node in $CANDIDATES; do
    if run_case "LIMA / GBM-DRM / GLES2 / $node" env GALLIUM_DRIVER=lima \
        "$PROBE" --gbm "$node" --es2 --expect-renderer Mali400; then
        LIMA_PASS=1
        echo "LIMA_SELECTED_DRM_NODE=$node" >> "$LOG"
        break
    fi
done

if [ "$LIMA_PASS" -ne 1 ]; then
    echo "ERROR=no DRM node produced a passing Mali400/Lima GLES2 result" >> "$LOG"
    FAIL=1
fi

if ! run_case "SOFTPIPE / SURFACELESS / GLES3" env \
    LIBGL_ALWAYS_SOFTWARE=true GALLIUM_DRIVER=softpipe \
    "$PROBE" --surfaceless --es3 --expect-renderer softpipe; then
    FAIL=1
fi

echo "Log saved to: $LOG"
exit "$FAIL"
