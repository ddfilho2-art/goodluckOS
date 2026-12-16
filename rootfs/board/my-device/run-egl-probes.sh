#!/bin/sh
# Run only on a spare/test GoodLuckOS installation, never the daily card.
set -u
PROBE=${PROBE:-/usr/bin/egl-gles-probe}
DEVICE=${1:-}
LOG=${2:-/tmp/lima-hybrid-egl-probe.log}
FAIL=0
[ -x "$PROBE" ] || { echo "Probe missing: $PROBE" >&2; exit 2; }
if [ -z "$DEVICE" ]; then
  for candidate in /dev/dri/card0 /dev/dri/card1 /dev/dri/renderD128; do
    if [ -e "$candidate" ]; then DEVICE=$candidate; break; fi
  done
fi
{
  echo "DATE=$(date -Is 2>/dev/null || date)"
  echo "KERNEL=$(uname -a)"
  echo "CMDLINE=$(cat /proc/cmdline 2>/dev/null)"
  echo "DRM_NODE=${DEVICE:-not-found}"
  echo "--- MEMORY ---"; cat /proc/meminfo 2>/dev/null
  echo "--- DRM NODES ---"; ls -l /dev/dri 2>&1
  echo "--- DRM INFO ---"; drm_info 2>&1
} > "$LOG"
run_case() {
  name=$1; shift
  {
    echo; echo "========== $name =========="
    "$@"; result=$?
    echo "EXIT_CODE=$result"
    [ "$result" -eq 0 ] || FAIL=1
  } >> "$LOG" 2>&1
}
# Lima reports the GPU model as GL_RENDERER (Mali400 on the target), not "Lima".
if [ -n "$DEVICE" ]; then
  run_case "LIMA / GBM-DRM / GLES2" env -u LIBGL_ALWAYS_SOFTWARE \
    GALLIUM_DRIVER=lima "$PROBE" --gbm "$DEVICE" --es2 --expect-renderer Mali400
else
  echo "WARNING=no DRM node found; Lima test skipped" >> "$LOG"; FAIL=1
fi
run_case "SOFTPIPE / SURFACELESS / GLES3" env \
  LIBGL_ALWAYS_SOFTWARE=true GALLIUM_DRIVER=softpipe \
  "$PROBE" --surfaceless --es3 --expect-renderer softpipe
echo "Log saved to: $LOG"
exit "$FAIL"
