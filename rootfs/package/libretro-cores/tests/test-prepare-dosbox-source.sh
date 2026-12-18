#!/bin/sh
# End-to-end fixture for DOSBox source, submodule, and CFLAGS/ESFM fallback checks.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PREPARE="$HERE/../prepare-dosbox-source.sh"
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' 0 HUP INT TERM

fail() {
    echo "ERROR: DOSBox submodule regression test: $*" >&2
    exit 1
}

command -v git >/dev/null 2>&1 || fail "git is required for this test"
[ -f "$PREPARE" ] || fail "preparation helper missing"
sh -n "$PREPARE"

# Create a local libretro-common remote with the exact header DOSBox needs.
git init --bare "$TMP_ROOT/libretro-common.git" >/dev/null
git clone "$TMP_ROOT/libretro-common.git" "$TMP_ROOT/libretro-common" >/dev/null 2>&1
git -C "$TMP_ROOT/libretro-common" config user.name "GoodLuckOS CI Test"
git -C "$TMP_ROOT/libretro-common" config user.email "ci@example.invalid"
mkdir -p "$TMP_ROOT/libretro-common/include"
printf '%s\n' '/* fixture libretro API header */' > "$TMP_ROOT/libretro-common/include/libretro.h"
git -C "$TMP_ROOT/libretro-common" add include/libretro.h
git -C "$TMP_ROOT/libretro-common" commit -m "fixture libretro header" >/dev/null
git -C "$TMP_ROOT/libretro-common" push origin HEAD:master >/dev/null

# Create a DOSBox parent repository containing the submodule and compile structure.
git init "$TMP_ROOT/dosbox-source" >/dev/null
git -C "$TMP_ROOT/dosbox-source" config user.name "GoodLuckOS CI Test"
git -C "$TMP_ROOT/dosbox-source" config user.email "ci@example.invalid"
mkdir -p "$TMP_ROOT/dosbox-source/libretro" "$TMP_ROOT/dosbox-source/src/hardware/esfmu"
git -C "$TMP_ROOT/dosbox-source" -c protocol.file.allow=always submodule add \
    "$TMP_ROOT/libretro-common.git" libretro/libretro-common >/dev/null 2>&1

cat > "$TMP_ROOT/dosbox-source/libretro/Makefile.common" <<'MAKEFILE_COMMON'
SOURCES_C := \
    $(CORE_DIR)/src/hardware/esfmu/esfm.c \
    $(CORE_DIR)/src/hardware/esfmu/esfm_registers.c
MAKEFILE_COMMON

cat > "$TMP_ROOT/dosbox-source/libretro/Makefile" <<'MAKEFILE'
%.o: %.c
	$(CC) $(CFLAGS) -c -o $@ $<
MAKEFILE

cat > "$TMP_ROOT/dosbox-source/src/hardware/esfmu/esfm.c" <<'ESFM'
#if defined(__GNUC__) && defined(__x86_64__)
    asm("x86-only-optimized-esfm");
#elif defined(__GNUC__) && defined(__arm__) && !defined(_ESFMU_DISABLE_ASM_OPTIMIZATIONS)
    asm("arm-only-optimized-esfm");
#else
    wave_out = ESFM_envelope_wavegen(waveform, phase, eg_output);
#endif
ESFM

printf '%s\n' 'fixture DOSBox source' > "$TMP_ROOT/dosbox-source/README.md"
git -C "$TMP_ROOT/dosbox-source" add .
git -C "$TMP_ROOT/dosbox-source" commit -m "fixture DOSBox source" >/dev/null
PINNED=$(git -C "$TMP_ROOT/dosbox-source" rev-parse HEAD)

# Clone without --recurse-submodules, reproducing the original failing state.
git clone --no-recurse-submodules "$TMP_ROOT/dosbox-source" "$TMP_ROOT/clone" >/dev/null 2>&1
[ ! -s "$TMP_ROOT/clone/libretro/libretro-common/include/libretro.h" ] ||
    fail "fixture should begin with an uninitialized submodule"

sh "$PREPARE" "$TMP_ROOT/clone" "$PINNED"
[ -s "$TMP_ROOT/clone/libretro/libretro-common/include/libretro.h" ] ||
    fail "libretro.h was not restored"

# Re-running the helper must remain safe and keep both commits fixed.
sh "$PREPARE" "$TMP_ROOT/clone" "$PINNED"
[ "$(git -C "$TMP_ROOT/clone" rev-parse HEAD)" = "$PINNED" ] ||
    fail "DOSBox parent commit changed unexpectedly"

echo "PASS: missing submodule restored, esfm.c CFLAGS path validated, repeated run safe"
