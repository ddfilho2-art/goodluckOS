#!/bin/sh
# Verify required libretro cores are non-empty ARM32 hard-float ELF shared objects.
set -eu
fail() { echo "ERROR: libretro core validation: $*" >&2; exit 1; }
[ "$#" -ge 3 ] || { echo "Usage: $0 <dist-dir> <target-readelf> <core>..." >&2; exit 2; }
DIST=$1
READELF=$2
shift 2
[ -d "$DIST" ] || fail "distribution directory missing: $DIST"
command -v "$READELF" >/dev/null 2>&1 || fail "target readelf not found: $READELF"
for core do
  artifact="$DIST/${core}_libretro.so"
  [ -s "$artifact" ] || fail "required core missing or empty: $artifact"
  header=$("$READELF" -h "$artifact") || fail "readelf failed: $artifact"
  printf '%s\n' "$header" | grep -Eq 'Class:[[:space:]]+ELF32' || fail "$artifact is not ELF32"
  printf '%s\n' "$header" | grep -Eq 'Machine:[[:space:]]+ARM([[:space:]]|$)' || fail "$artifact is not ARM"
  printf '%s\n' "$header" | grep -q 'hard-float ABI' || fail "$artifact is not ARM hard-float ABI"
  echo "PASS: $core is ELF32 ARM hard-float"
done
