#!/bin/sh
APPDIR="/home/player/.local/share/ga36-control-center"
LOGDIR="$APPDIR/logs"
mkdir -p "$LOGDIR" || exit 1
LOGFILE="$LOGDIR/control-center.log"

# Keep a small, bounded runtime log. The benchmark inherits this stderr/stdout.
if [ -f "$LOGFILE" ]; then
    LOGSIZE=$(wc -c < "$LOGFILE" 2>/dev/null || echo 0)
    if [ "${LOGSIZE:-0}" -gt 262144 ]; then
        mv -f "$LOGFILE" "$LOGFILE.1"
    fi
fi

umask 077
exec >> "$LOGFILE" 2>&1
echo
echo "===== GA36 Control Center start: $(date 2>/dev/null || echo unknown-time) ====="
echo "kernel: $(uname -a 2>&1)"
echo "uid: $(id 2>&1)"

if [ -f "$APPDIR/lib/libimgui.so" ]; then
    LD_LIBRARY_PATH="$APPDIR/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    export LD_LIBRARY_PATH
fi

if [ ! -x "$APPDIR/ga36-control-center" ]; then
    echo "ERROR: executable not found or not executable: $APPDIR/ga36-control-center"
    exit 127
fi

exec "$APPDIR/ga36-control-center" "$@"
