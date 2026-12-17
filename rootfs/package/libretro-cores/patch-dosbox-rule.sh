#!/bin/sh
# Safely patch the upstream libretro-super DOSBox build rule for Linux shared objects.
# Usage: patch-dosbox-rule.sh <libretro-super-source-directory>
set -eu

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <libretro-super-source-directory>" >&2
    exit 2
fi

RULES_DIR="$1/rules.d"
RULES="$RULES_DIR/core-rules.sh"
TMP="$RULES.tmp.$$"

fail() {
    echo "ERROR: DOSBox rule patch: $*" >&2
    exit 1
}

[ -f "$RULES" ] || fail "upstream rules.d/core-rules.sh not found"
command -v awk >/dev/null 2>&1 || fail "awk is required"
command -v bash >/dev/null 2>&1 || fail "bash is required for syntax validation"

ORIGINAL='libretro_dosbox_makefile="Makefile.libretro"'
SUBDIR='libretro_dosbox_build_subdir="libretro"'
MAKEFILE='libretro_dosbox_build_makefile="Makefile"'
PLATFORM='libretro_dosbox_build_platform="unix"'

trap 'rm -f "$TMP"' 0 HUP INT TERM

if grep -Fqx "$ORIGINAL" "$RULES"; then
    # Refuse a partially patched file; never silently stack conflicting overrides.
    for expected in "$SUBDIR" "$MAKEFILE" "$PLATFORM"; do
        if grep -Fqx "$expected" "$RULES"; then
            fail "partially patched upstream file; refusing an ambiguous edit"
        fi
    done

    if ! awk -v original="$ORIGINAL" -v subdir="$SUBDIR" \
        -v makefile="$MAKEFILE" -v platform="$PLATFORM" '
        $0 == original {
            matched++
            print subdir
            print makefile
            print platform
            next
        }
        { print }
        END { if (matched != 1) exit 1 }
    ' "$RULES" > "$TMP"; then
        fail "expected exactly one original DOSBox rule"
    fi
    mv "$TMP" "$RULES"
elif grep -Fqx "$SUBDIR" "$RULES" &&
     grep -Fqx "$MAKEFILE" "$RULES" &&
     grep -Fqx "$PLATFORM" "$RULES"; then
    echo "DOSBox rule already patched; validating idempotent state"
else
    fail "upstream DOSBox rule changed; manual review is required"
fi

for expected in "$SUBDIR" "$MAKEFILE" "$PLATFORM"; do
    count=$(grep -Fxc "$expected" "$RULES" || true)
    [ "$count" -eq 1 ] || fail "expected exactly one occurrence of: $expected"
done

if grep -Fqx "$ORIGINAL" "$RULES"; then
    fail "original DOSBox Makefile selector remains after patch"
fi

bash -n "$RULES" || fail "patched upstream core-rules.sh has invalid Bash syntax"
echo "DOSBox rule patched and validated: subdir=libretro, makefile=Makefile, platform=unix"
