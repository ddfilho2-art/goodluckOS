#!/bin/sh
# Pin DOSBox-X libretro source and initialize the exact libretro-common submodule.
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
[ -s "$HEADER" ] || fail "required header not found after submodule initialization: $HEADER"

echo "DOSBox source pinned: $actual_commit"
echo "libretro-common submodule pinned: $actual_submodule"
echo "PASS: libretro.h is present and matches the DOSBox gitlink"
