#!/bin/sh
# Regression tests for check-libretro-cores.sh using a deterministic fake readelf.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
CHECK="$HERE/../check-libretro-cores.sh"
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' 0 HUP INT TERM

fail() {
    echo "ERROR: libretro ELF regression test: $*" >&2
    exit 1
}

[ -f "$CHECK" ] || fail "ELF checker is missing"
mkdir -p "$TMP_ROOT/bin" "$TMP_ROOT/dist"

cat > "$TMP_ROOT/bin/fake-readelf" <<'READELF'
#!/bin/sh
[ "$1" = "-h" ] || exit 2
case "$2" in
    *badarch*)
        cat <<'HEADER'
  Class:                             ELF64
  Machine:                           Advanced Micro Devices X86-64
  Flags:                             0x0
HEADER
        ;;
    *softfloat*)
        cat <<'HEADER'
  Class:                             ELF32
  Machine:                           ARM
  Flags:                             0x5000000, Version5 EABI, soft-float ABI
HEADER
        ;;
    *)
        cat <<'HEADER'
  Class:                             ELF32
  Machine:                           ARM
  Flags:                             0x5000400, Version5 EABI, hard-float ABI
HEADER
        ;;
esac
READELF
chmod 0755 "$TMP_ROOT/bin/fake-readelf"

printf 'test-binary\n' > "$TMP_ROOT/dist/fceumm_libretro.so"
printf 'test-binary\n' > "$TMP_ROOT/dist/mgba_libretro.so"
sh "$CHECK" "$TMP_ROOT/dist" "$TMP_ROOT/bin/fake-readelf" fceumm mgba

printf 'test-binary\n' > "$TMP_ROOT/dist/badarch_libretro.so"
if sh "$CHECK" "$TMP_ROOT/dist" "$TMP_ROOT/bin/fake-readelf" badarch > "$TMP_ROOT/badarch.log" 2>&1; then
    fail "ELF64 x86_64 artifact was accepted"
fi

printf 'test-binary\n' > "$TMP_ROOT/dist/softfloat_libretro.so"
if sh "$CHECK" "$TMP_ROOT/dist" "$TMP_ROOT/bin/fake-readelf" softfloat > "$TMP_ROOT/softfloat.log" 2>&1; then
    fail "ARM soft-float artifact was accepted"
fi

if sh "$CHECK" "$TMP_ROOT/dist" "$TMP_ROOT/bin/fake-readelf" missing > "$TMP_ROOT/missing.log" 2>&1; then
    fail "missing core artifact was accepted"
fi

: > "$TMP_ROOT/dist/empty_libretro.so"
if sh "$CHECK" "$TMP_ROOT/dist" "$TMP_ROOT/bin/fake-readelf" empty > "$TMP_ROOT/empty.log" 2>&1; then
    fail "empty core artifact was accepted"
fi

echo "PASS: ELF32 ARM hard-float, wrong architecture, soft-float, missing and empty artifact tests"
