#!/bin/sh
# Pin DOSBox-X libretro source, initialize its submodule, and validate the ARM fallback.
# Usage: prepare-dosbox-source.sh <dosbox-source-directory> <commit-sha>
set -eu

fail() {
    echo "ERROR: DOSBox source preparation: $*" >&2
    exit 1
}

[ "$#" -eq 2 ] || {
    echo "Usage: $0 <dosbox-source-directory> <commit-sha>" >&2
    exit 2
}

CORE_DIR=$1
PINNED_COMMIT=$2

[ -d "$CORE_DIR" ] || fail "DOSBox source directory does not exist: $CORE_DIR"
command -v git >/dev/null 2>&1 || fail "git is required"
git -C "$CORE_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 ||
    fail "not a Git checkout: $CORE_DIR"
[ -s "$CORE_DIR/.gitmodules" ] || fail "upstream .gitmodules file is missing"
grep -Eq '^[[:space:]]*path = libretro/libretro-common$' "$CORE_DIR/.gitmodules" ||
    fail "expected libretro/libretro-common submodule is not declared"

if ! git -C "$CORE_DIR" cat-file -e "$PINNED_COMMIT^{commit}" 2>/dev/null; then
    git -C "$CORE_DIR" fetch --no-tags origin "$PINNED_COMMIT" ||
        fail "could not fetch pinned DOSBox commit $PINNED_COMMIT"
fi

git -C "$CORE_DIR" checkout --detach "$PINNED_COMMIT" ||
    fail "could not check out pinned DOSBox commit $PINNED_COMMIT"
actual_commit=$(git -C "$CORE_DIR" rev-parse HEAD)
[ "$actual_commit" = "$PINNED_COMMIT" ] ||
    fail "source commit mismatch: expected $PINNED_COMMIT, got $actual_commit"

git -C "$CORE_DIR" submodule sync --recursive ||
    fail "could not synchronize DOSBox submodule URLs"
git -c protocol.file.allow=always -C "$CORE_DIR" submodule update --init --recursive ||
    fail "could not initialize libretro submodules"

expected_submodule=$(git -C "$CORE_DIR" ls-tree HEAD libretro/libretro-common |
    awk '$1 == "160000" { print $3 }')
[ -n "$expected_submodule" ] ||
    fail "pinned DOSBox commit does not contain the libretro-common gitlink"

actual_submodule=$(git -C "$CORE_DIR/libretro/libretro-common" rev-parse HEAD 2>/dev/null) ||
    fail "libretro-common submodule was not checked out"
[ "$actual_submodule" = "$expected_submodule" ] ||
    fail "libretro-common commit mismatch: expected $expected_submodule, got $actual_submodule"

HEADER="$CORE_DIR/libretro/libretro-common/include/libretro.h"
[ -s "$HEADER" ] || fail "required libretro.h not found after submodule initialization"

# esfm.c is a C source file in SOURCES_C, and Makefile compiles %.c through CC/CFLAGS.
MAKEFILE_COMMON="$CORE_DIR/libretro/Makefile.common"
MAKEFILE="$CORE_DIR/libretro/Makefile"
ESFM_SOURCE="$CORE_DIR/src/hardware/esfmu/esfm.c"
[ -s "$MAKEFILE_COMMON" ] || fail "libretro/Makefile.common is missing"
[ -s "$MAKEFILE" ] || fail "libretro/Makefile is missing"
[ -s "$ESFM_SOURCE" ] || fail "ESFM source file is missing"

if ! awk '
    /^SOURCES_C :=/ { in_c = 1; next }
    in_c && /src\/hardware\/esfmu\/esfm\.c/ { found = 1 }
    in_c && $0 !~ /\\$/ { in_c = 0 }
    END { exit(found ? 0 : 1) }
' "$MAKEFILE_COMMON"; then
    fail "esfm.c is not listed in the SOURCES_C list"
fi

grep -Fq '%.o: %.c' "$MAKEFILE" ||
    fail "DOSBox Makefile has no C source compilation rule"
grep -Fq '$(CC) $(CFLAGS) -c -o $@ $<' "$MAKEFILE" ||
    fail "DOSBox C source rule does not compile with CC/CFLAGS"
grep -Fq '#elif defined(__GNUC__) && defined(__arm__) && !defined(_ESFMU_DISABLE_ASM_OPTIMIZATIONS)' "$ESFM_SOURCE" ||
    fail "the ARM inline-assembly guard expected by this build is missing"
grep -Fq 'wave_out = ESFM_envelope_wavegen(waveform, phase, eg_output);' "$ESFM_SOURCE" ||
    fail "the scalar ESFM reference implementation is missing"

echo "DOSBox source pinned: $actual_commit"
echo "libretro-common submodule pinned: $actual_submodule"
echo "PASS: libretro.h present; esfm.c is C; ARM ESFM fallback is available through CFLAGS"
