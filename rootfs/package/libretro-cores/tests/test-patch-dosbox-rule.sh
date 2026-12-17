#!/bin/sh
# Host-side regression tests for patch-dosbox-rule.sh.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PATCH="$HERE/../patch-dosbox-rule.sh"
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' 0 HUP INT TERM

fail() {
    echo "ERROR: DOSBox patch regression test: $*" >&2
    exit 1
}

[ -f "$PATCH" ] || fail "patch script is missing"

FIXTURE="$TMP_ROOT/fixture"
mkdir -p "$FIXTURE/rules.d"
cat > "$FIXTURE/rules.d/core-rules.sh" <<'RULES'
# Before DOSBox
libretro_dosbox_makefile="Makefile.libretro"
# After DOSBox
RULES

sh "$PATCH" "$FIXTURE"
RULES_FILE="$FIXTURE/rules.d/core-rules.sh"
for expected in \
    'libretro_dosbox_build_subdir="libretro"' \
    'libretro_dosbox_build_makefile="Makefile"' \
    'libretro_dosbox_build_platform="unix"'; do
    count=$(grep -Fxc "$expected" "$RULES_FILE" || true)
    [ "$count" -eq 1 ] || fail "missing or duplicate patch line: $expected"
done
if grep -Fqx 'libretro_dosbox_makefile="Makefile.libretro"' "$RULES_FILE"; then
    fail "original DOSBox rule was not replaced"
fi

# Running twice must be safe and must not duplicate the inserted lines.
cp "$RULES_FILE" "$TMP_ROOT/expected-after-first-run"
sh "$PATCH" "$FIXTURE"
cmp -s "$TMP_ROOT/expected-after-first-run" "$RULES_FILE" ||
    fail "patch is not idempotent"

# A changed upstream rule must fail without modifying the source file.
NEGATIVE="$TMP_ROOT/negative"
mkdir -p "$NEGATIVE/rules.d"
printf '%s\n' 'libretro_dosbox_makefile="Unexpected.mk"' > "$NEGATIVE/rules.d/core-rules.sh"
cp "$NEGATIVE/rules.d/core-rules.sh" "$TMP_ROOT/negative-before"
if sh "$PATCH" "$NEGATIVE" > "$TMP_ROOT/negative.log" 2>&1; then
    fail "patch unexpectedly accepted a changed upstream rule"
fi
cmp -s "$TMP_ROOT/negative-before" "$NEGATIVE/rules.d/core-rules.sh" ||
    fail "failed patch modified the upstream source"

# A partially patched state must also be rejected and preserved.
PARTIAL="$TMP_ROOT/partial"
mkdir -p "$PARTIAL/rules.d"
printf '%s\n' \
    'libretro_dosbox_makefile="Makefile.libretro"' \
    'libretro_dosbox_build_subdir="libretro"' > "$PARTIAL/rules.d/core-rules.sh"
cp "$PARTIAL/rules.d/core-rules.sh" "$TMP_ROOT/partial-before"
if sh "$PATCH" "$PARTIAL" > "$TMP_ROOT/partial.log" 2>&1; then
    fail "patch unexpectedly accepted a partially patched file"
fi
cmp -s "$TMP_ROOT/partial-before" "$PARTIAL/rules.d/core-rules.sh" ||
    fail "partial-state rejection modified the upstream source"

echo "PASS: DOSBox patch, idempotence, changed-upstream and partial-state tests"
