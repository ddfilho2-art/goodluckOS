#!/bin/sh
# Safely patch the upstream libretro-super DOSBox build rule for Linux shared objects.
# Usage: patch-dosbox-rule.sh <libretro-super-source-directory>
set -eu
[ "$#" -eq 1 ] || { echo "Usage: $0 <libretro-super-source-directory>" >&2; exit 2; }
RULES="$1/rules.d/core-rules.sh"
TMP="$RULES.tmp.$$"
fail() { echo "ERROR: DOSBox rule patch: $*" >&2; exit 1; }
[ -f "$RULES" ] || fail "upstream rules.d/core-rules.sh not found"
ORIGINAL='libretro_dosbox_makefile="Makefile.libretro"'
SUBDIR='libretro_dosbox_build_subdir="libretro"'
MAKEFILE='libretro_dosbox_build_makefile="Makefile"'
PLATFORM='libretro_dosbox_build_platform="unix"'
trap 'rm -f "$TMP"' 0 HUP INT TERM
if grep -Fqx "$ORIGINAL" "$RULES"; then
  for expected in "$SUBDIR" "$MAKEFILE" "$PLATFORM"; do
    if grep -Fqx "$expected" "$RULES"; then fail "partially patched upstream file"; fi
  done
  awk -v original="$ORIGINAL" -v subdir="$SUBDIR" -v makefile="$MAKEFILE" -v platform="$PLATFORM" '
    $0 == original { matched++; print subdir; print makefile; print platform; next }
    { print }
    END { if (matched != 1) exit 1 }
  ' "$RULES" > "$TMP" || fail "expected exactly one original DOSBox rule"
  mv "$TMP" "$RULES"
elif grep -Fqx "$SUBDIR" "$RULES" && grep -Fqx "$MAKEFILE" "$RULES" && grep -Fqx "$PLATFORM" "$RULES"; then
  echo "DOSBox rule already patched"
else
  fail "upstream DOSBox rule changed; manual review required"
fi
for expected in "$SUBDIR" "$MAKEFILE" "$PLATFORM"; do
  count=$(grep -Fxc "$expected" "$RULES" || true)
  [ "$count" -eq 1 ] || fail "expected exactly one occurrence of: $expected"
done
! grep -Fqx "$ORIGINAL" "$RULES" || fail "original DOSBox Makefile selector remains"
bash -n "$RULES" || fail "patched upstream core-rules.sh has invalid Bash syntax"
echo "PASS: DOSBox rule patched and validated"
