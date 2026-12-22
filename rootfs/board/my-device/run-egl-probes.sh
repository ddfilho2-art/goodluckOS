#!/bin/sh
# Automated, comparable EGL/GLES diagnostics for the GA36-MB A33.
# Lima is tested through both the sun4i KMSRO/GBM window path and render-only paths.
set -u

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if [ -n "${MESA_PREFIX:-}" ]; then
    PREFIX=$MESA_PREFIX
elif [ -d /opt/goodluckos-gpu/current/usr/lib ]; then
    PREFIX=/opt/goodluckos-gpu/current/usr
else
    PREFIX=/usr
fi
PROBE_SOURCE=${PROBE:-"$SCRIPT_DIR/egl-gles-probe"}
PROBE_RUNTIME="$(mktemp /tmp/ga36-egl-gles-probe.XXXXXX)" || exit 2
if ! cp "$PROBE_SOURCE" "$PROBE_RUNTIME" || ! chmod 0755 "$PROBE_RUNTIME"; then
    echo "ERROR=unable to stage EGL probe in /tmp (HOME may be FAT/noexec)" >&2
    exit 2
fi
PROBE="$PROBE_RUNTIME"
trap 'rm -f "$PROBE_RUNTIME"' EXIT
HEADLESS=0
REQUESTED_NODE=${1:-}
if [ "$REQUESTED_NODE" = "--headless" ]; then
    HEADLESS=1
    REQUESTED_NODE=""
    LOG=${2:-/tmp/goodluckos-lima-egl-probe.log}
else
    LOG=${2:-/tmp/goodluckos-lima-egl-probe.log}
fi
DRM_INFO=${DRM_INFO:-"$PREFIX/bin/drm_info"}
LIMA_PASS=0
SOFTPIPE_ES2_PASS=0
SOFTPIPE_ES3_PASS=0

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
    echo "--- MEMORY / CMA ---"
    grep -E '^(MemTotal|MemAvailable|CmaTotal|CmaFree):' /proc/meminfo 2>/dev/null || cat /proc/meminfo 2>/dev/null
    echo "--- DRM NODES ---"
    ls -l /dev/dri 2>&1
    echo "--- DRM INFO ---"
    if [ -x "$DRM_INFO" ]; then "$DRM_INFO" 2>&1
    elif command -v drm_info >/dev/null 2>&1; then drm_info 2>&1
    else echo "drm_info unavailable"
    fi
    echo "--- LIMA / SUN4I / CEDRUS KERNEL MESSAGES ---"
    dmesg 2>/dev/null | grep -iE 'lima|sun4i-drm|gpu|cedrus|video.engine|v4l2' | tail -n 120 || true
} > "$LOG" 2>&1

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
    } >> "$LOG" 2>&1
}

# Do not inherit software-only variables or stale driver overrides.
unset LIBGL_ALWAYS_SOFTWARE MESA_LOADER_DRIVER_OVERRIDE GALLIUM_DRIVER 2>/dev/null || true

try_lima() {
    node=$1
    mode=$2
    label=$3
    if [ "$mode" = "window" ]; then
        run_case "$label" env GALLIUM_DRIVER=lima \
            "$PROBE" --gbm "$node" --window --es2 --expect-renderer Mali400
    else
        run_case "$label" env GALLIUM_DRIVER=lima \
            "$PROBE" --gbm "$node" --surfaceless --es2 --expect-renderer Mali400
    fi
}

if [ "$HEADLESS" -eq 1 ]; then
    # Try the display-side KMSRO node without opening a scanout window.
    if [ -e /dev/dri/card1 ]; then
        try_lima /dev/dri/card1 surfaceless "LIMA KMSRO / CARD1 / GBM SURFACELESS" && LIMA_PASS=1
    fi
    if [ "$LIMA_PASS" -ne 1 ] && [ -e /dev/dri/renderD128 ]; then
        try_lima /dev/dri/renderD128 surfaceless "LIMA GBM / RENDER NODE / SURFACELESS" && LIMA_PASS=1
    fi
    if [ "$LIMA_PASS" -ne 1 ] && [ -e /dev/dri/card0 ]; then
        try_lima /dev/dri/card0 surfaceless "LIMA DIRECT CARD0 / SURFACELESS" && LIMA_PASS=1
    fi
elif [ -n "$REQUESTED_NODE" ]; then
    if [ "$REQUESTED_NODE" = "/dev/dri/card1" ]; then
        try_lima "$REQUESTED_NODE" window "LIMA KMSRO / SUN4I-DRM / GBM WINDOW / $REQUESTED_NODE" && LIMA_PASS=1
    else
        try_lima "$REQUESTED_NODE" surfaceless "LIMA GBM SURFACELESS / $REQUESTED_NODE" && LIMA_PASS=1
    fi
else
    if [ -e /dev/dri/card1 ]; then
        try_lima /dev/dri/card1 window "LIMA KMSRO / SUN4I-DRM / GBM WINDOW / card1" && LIMA_PASS=1
    fi
    if [ "$LIMA_PASS" -ne 1 ] && [ -e /dev/dri/renderD128 ]; then
        try_lima /dev/dri/renderD128 surfaceless "LIMA GBM / RENDER NODE / SURFACELESS" && LIMA_PASS=1
    fi
    if [ "$LIMA_PASS" -ne 1 ] && [ -e /dev/dri/card0 ]; then
        try_lima /dev/dri/card0 surfaceless "LIMA DIRECT CARD0 / SURFACELESS" && LIMA_PASS=1
    fi
fi

if [ "$LIMA_PASS" -ne 1 ]; then
    echo "ERROR=no passing Mali400/Lima GLES2 context in KMSRO/GBM or render-only paths" >> "$LOG"
fi

# Software baseline uses the same GLES 2 API and pixel readback.
if run_case "SOFTPIPE / SURFACELESS / GLES2 COMPARISON" env \
    LIBGL_ALWAYS_SOFTWARE=true GALLIUM_DRIVER=softpipe \
    "$PROBE" --surfaceless --es2 --expect-renderer softpipe; then
    SOFTPIPE_ES2_PASS=1
fi

# GLES 3 is a separate Softpipe capability test, not a direct Lima comparison.
if run_case "SOFTPIPE / SURFACELESS / GLES3 CAPABILITY" env \
    LIBGL_ALWAYS_SOFTWARE=true GALLIUM_DRIVER=softpipe \
    "$PROBE" --surfaceless --es3 --expect-renderer softpipe; then
    SOFTPIPE_ES3_PASS=1
fi

if [ "$LIMA_PASS" -eq 1 ]; then
    echo "LIMA_RESULT=PASS" >> "$LOG"
else
    echo "LIMA_RESULT=FAIL_OR_UNAVAILABLE" >> "$LOG"
fi
if [ "$SOFTPIPE_ES2_PASS" -eq 1 ]; then
    echo "SOFTPIPE_GLES2_RESULT=PASS" >> "$LOG"
else
    echo "SOFTPIPE_GLES2_RESULT=FAIL_OR_UNAVAILABLE" >> "$LOG"
fi
if [ "$SOFTPIPE_ES3_PASS" -eq 1 ]; then
    echo "SOFTPIPE_GLES3_CAPABILITY=PASS" >> "$LOG"
else
    echo "SOFTPIPE_GLES3_CAPABILITY=FAIL_OR_UNAVAILABLE" >> "$LOG"
fi
echo "Log saved to: $LOG"
[ "$LIMA_PASS" -eq 1 ] && [ "$SOFTPIPE_ES2_PASS" -eq 1 ]
