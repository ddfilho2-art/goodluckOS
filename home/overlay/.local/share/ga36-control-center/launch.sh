#!/bin/sh
APPDIR="/home/player/.local/share/ga36-control-center"
LOGDIR="$APPDIR/logs"
mkdir -p "$LOGDIR" || exit 1
LOGFILE="$LOGDIR/control-center.log"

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

SOURCE="$APPDIR/ga36-control-center"
RUNTIME="/tmp/ga36-control-center-$$"
if [ ! -r "$SOURCE" ] || ! cp "$SOURCE" "$RUNTIME" || ! chmod 0755 "$RUNTIME"; then
    echo "ERROR: nao foi possivel preparar o aplicativo em /tmp."
    exit 126
fi

exec "$RUNTIME" "$@"
