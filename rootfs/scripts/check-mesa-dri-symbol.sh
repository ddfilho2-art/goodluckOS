#!/usr/bin/env bash
set -euo pipefail

LIBRARY=${1:?usage: check-mesa-dri-symbol.sh LIBRARY DRIVER}
DRIVER=${2:?usage: check-mesa-dri-symbol.sh LIBRARY DRIVER}
READELF=${READELF:-readelf}
SYMBOL="__driDriverGetExtensions_${DRIVER}"

case "$DRIVER" in
    lima|swrast) ;;
    *) echo "ERROR: unsupported Gallium DRI driver: $DRIVER" >&2; exit 2 ;;
esac
[ -s "$LIBRARY" ] || { echo "ERROR: Mesa DRI shim/library missing: $LIBRARY" >&2; exit 1; }
command -v "$READELF" >/dev/null 2>&1 || {
    echo "ERROR: readelf command not found: $READELF" >&2
    exit 1
}

SYMBOL_TABLE=$("$READELF" --dyn-syms --wide "$LIBRARY") || {
    echo "ERROR: readelf could not inspect $LIBRARY" >&2
    exit 1
}

# readelf appends @VERSION or @@VERSION to versioned dynamic symbols.
# Match the complete symbol token, require GLOBAL/WEAK binding, and reject
# undefined (UND) entries so a mere import cannot satisfy this check.
if ! printf '%s\n' "$SYMBOL_TABLE" | awk -v wanted="$SYMBOL" '
    NF >= 8 && $(NF-1) != "UND" && ($5 == "GLOBAL" || $5 == "WEAK") {
        name = $NF
        if (name == wanted || index(name, wanted "@") == 1)
            found = 1
    }
    END { exit !found }
'; then
    echo "ERROR: $LIBRARY does not define exported DRI entry point $SYMBOL" >&2
    echo "[diagnostic] related dynamic symbols:" >&2
    printf '%s\n' "$SYMBOL_TABLE" | awk '
        $NF ~ /^__driDriverGetExtensions_(lima|swrast)(@|$)/ { print "  " $0 }
    ' >&2
    exit 1
fi

echo "[OK] exported DRI entry point: $SYMBOL"
