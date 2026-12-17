#!/bin/sh
# Verify that every required libretro core is a non-empty ARM32 hard-float ELF.
# Usage: check-libretro-cores.sh <dist-directory> <target-readelf> <core> [core ...]
set -eu

fail() {
    echo "ERROR: libretro core validation: $*" >&2
    exit 1
}

if [ "$#" -lt 3 ]; then
    echo "Usage: $0 <dist-directory> <target-readelf> <core> [core ...]" >&2
    exit 2
fi

DIST_DIR=$1
READELF=$2
shift 2

[ -d "$DIST_DIR" ] || fail "distribution directory not found: $DIST_DIR"
command -v "$READELF" >/dev/null 2>&1 || fail "target readelf not found: $READELF"

for core do
    artifact="$DIST_DIR/$core"_libretro.so
    [ -s "$artifact" ] || fail "required core is missing or empty: $artifact"

    header=$("$READELF" -h "$artifact") ||
        fail "readelf could not inspect: $artifact"

    printf '%s\n' "$header" | grep -Eq 'Class:[[:space:]]+ELF32' ||
        fail "$artifact is not ELF32"
    printf '%s\n' "$header" | grep -Eq 'Machine:[[:space:]]+ARM([[:space:]]|$)' ||
        fail "$artifact is not an ARM executable/shared object"
    printf '%s\n' "$header" | grep -q 'hard-float ABI' ||
        fail "$artifact does not declare the ARM hard-float ABI"

    echo "PASS: $core is ELF32 ARM hard-float"
done
