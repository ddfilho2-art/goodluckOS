#!/bin/sh
# Deterministically patch pinned libretro-super rules for DOSBox and Snes9x 2010.
set -eu
[ "$#" -eq 1 ] || { echo "Usage: $0 <libretro-super-source-directory>" >&2; exit 2; }
RULES="$1/rules.d/core-rules.sh"
TMP="$RULES.tmp.$$"
fail() { echo "ERROR: libretro core rule patch: $*" >&2; exit 1; }
[ -f "$RULES" ] || fail "upstream rules.d/core-rules.sh not found"
ORIGINAL='libretro_dosbox_makefile="Makefile.libretro"'
SUBDIR='libretro_dosbox_build_subdir="libretro"'
MAKEFILE='libretro_dosbox_build_makefile="Makefile"'
PLATFORM='libretro_dosbox_build_platform="unix"'
SNESARGS='libretro_snes9x2010_build_args="LIBM=-lm"'
trap 'rm -f "$TMP"' 0 HUP INT TERM
if grep -Fqx "$ORIGINAL" "$RULES"; then
  for expected in "$SUBDIR" "$MAKEFILE" "$PLATFORM" "$SNESARGS"; do
    if grep -Fqx "$expected" "$RULES"; then fail "partially patched upstream file: $expected"; fi
  done
  awk -v original="$ORIGINAL" -v subdir="$SUBDIR" -v makefile="$MAKEFILE" -v platform="$PLATFORM" -v snesargs="$SNESARGS" '
    $0 == original { matched++; print subdir; print makefile; print platform; print snesargs; next }
    { print }
    END { if (matched != 1) exit 1 }
  ' "$RULES" > "$TMP" || fail "expected exactly one original DOSBox rule"
  mv "$TMP" "$RULES"
else
  for expected in "$SUBDIR" "$MAKEFILE" "$PLATFORM"; do
    count=$(grep -Fxc "$expected" "$RULES" || true)
    [ "$count" -eq 1 ] || fail "expected exactly one occurrence of: $expected"
  done
  count=$(grep -Fxc "$SNESARGS" "$RULES" || true)
  if [ "$count" -eq 0 ]; then
    printf '\n%s\n' "$SNESARGS" >> "$RULES"
  elif [ "$count" -ne 1 ]; then
    fail "duplicate Snes9x 2010 linker override"
  fi
fi
for expected in "$SUBDIR" "$MAKEFILE" "$PLATFORM" "$SNESARGS"; do
  count=$(grep -Fxc "$expected" "$RULES" || true)
  [ "$count" -eq 1 ] || fail "expected exactly one occurrence of: $expected"
done
! grep -Fqx "$ORIGINAL" "$RULES" || fail "original DOSBox Makefile selector remains"
bash -n "$RULES" || fail "patched upstream core-rules.sh has invalid Bash syntax"
echo "PASS: DOSBox and Snes9x 2010 rules patched and validated"
