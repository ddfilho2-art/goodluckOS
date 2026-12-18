#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
CHECK="$ROOT/check-mesa-dri-symbol.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

printf "readelf fixture" > "$TMP/libgallium-test.so"
cat > "$TMP/readelf-output" <<'SYMS'
Symbol table '.dynsym' contains 3 entries:
   1: 00001234    20 FUNC    GLOBAL DEFAULT   12 __driDriverGetExtensions_lima@@libgallium-26.2.8.so
   2: 00005678    20 FUNC    GLOBAL DEFAULT   12 __driDriverGetExtensions_swrast
   3: 00000000     0 FUNC    GLOBAL DEFAULT  UND __driDriverGetExtensions_missing
SYMS
cat > "$TMP/readelf" <<EOF
#!/bin/sh
cat "$TMP/readelf-output"
EOF
chmod 0755 "$TMP/readelf"

READELF="$TMP/readelf" "$CHECK" "$TMP/libgallium-test.so" lima
READELF="$TMP/readelf" "$CHECK" "$TMP/libgallium-test.so" swrast

if READELF="$TMP/readelf" "$CHECK" "$TMP/libgallium-test.so" missing 2>/dev/null; then
    echo "ERROR: undefined/missing symbol was accepted" >&2
    exit 1
fi

cat > "$TMP/readelf-output" <<'SYMS'
Symbol table '.dynsym' contains 1 entries:
   1: 00000000     0 FUNC    GLOBAL DEFAULT  UND __driDriverGetExtensions_lima@@libgallium-26.2.8.so
SYMS
if READELF="$TMP/readelf" "$CHECK" "$TMP/libgallium-test.so" lima 2>/dev/null; then
    echo "ERROR: undefined Lima symbol was accepted" >&2
    exit 1
fi

echo "[OK] versioned, unversioned, missing and undefined DRI symbol cases passed"
