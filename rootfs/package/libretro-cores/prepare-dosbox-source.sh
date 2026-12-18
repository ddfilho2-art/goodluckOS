#!/bin/sh
# Pin DOSBox-X libretro source and initialize its exact libretro-common submodule.
set -eu
fail() { echo "ERROR: DOSBox source preparation: $*" >&2; exit 1; }
[ "$#" -eq 2 ] || { echo "Usage: $0 <dosbox-source-directory> <commit-sha>" >&2; exit 2; }
CORE_DIR=$1
PINNED_COMMIT=$2
[ -d "$CORE_DIR" ] || fail "DOSBox source directory missing: $CORE_DIR"
git -C "$CORE_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "not a Git checkout"
[ -s "$CORE_DIR/.gitmodules" ] || fail "upstream .gitmodules missing"
grep -Eq '^[[:space:]]*path = libretro/libretro-common$' "$CORE_DIR/.gitmodules" || fail "libretro-common submodule not declared"
if ! git -C "$CORE_DIR" cat-file -e "$PINNED_COMMIT^{commit}" 2>/dev/null; then
  git -C "$CORE_DIR" fetch --no-tags origin "$PINNED_COMMIT" || fail "cannot fetch pinned commit"
fi
git -C "$CORE_DIR" checkout --detach "$PINNED_COMMIT" || fail "cannot checkout pinned commit"
actual=$(git -C "$CORE_DIR" rev-parse HEAD)
[ "$actual" = "$PINNED_COMMIT" ] || fail "DOSBox commit mismatch"
git -C "$CORE_DIR" submodule sync --recursive || fail "submodule sync failed"
git -c protocol.file.allow=always -C "$CORE_DIR" submodule update --init --recursive || fail "submodule initialization failed"
expected=$(git -C "$CORE_DIR" ls-tree HEAD libretro/libretro-common | awk '$1 == "160000" {print $3}')
[ -n "$expected" ] || fail "pinned commit lacks libretro-common gitlink"
actual_sub=$(git -C "$CORE_DIR/libretro/libretro-common" rev-parse HEAD 2>/dev/null) || fail "submodule not checked out"
[ "$actual_sub" = "$expected" ] || fail "libretro-common commit mismatch"
[ -s "$CORE_DIR/libretro/libretro-common/include/libretro.h" ] || fail "libretro.h missing"
echo "PASS: DOSBox source and libretro-common submodule are pinned"
