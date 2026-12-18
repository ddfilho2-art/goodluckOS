#!/bin/sh
set -eu
[ "$#" -ge 3 ] || { echo "Usage: $0 DIST TARGET_READELF SUPER_SHA [cores...]" >&2; exit 2; }
DIST=$1; READELF=$2; SUPER_SHA=$3; shift 3
[ -d "$DIST" ] && command -v "$READELF" >/dev/null 2>&1 || exit 1
case "$SUPER_SHA" in *[!0-9a-f]*|'') exit 1;; esac
[ "${#SUPER_SHA}" -eq 40 ] || exit 1
BUILD_ROOT=$(dirname -- "$(dirname -- "$DIST")")
REV="$BUILD_ROOT/source-revisions.tsv"
STATUS="$BUILD_ROOT/optional-core-status.tsv"
printf 'source_directory\tgit_commit\nlibretro-super\t%s\n' "$SUPER_SHA" > "$REV"
for source in "$BUILD_ROOT"/libretro-*; do
  [ -d "$source" ] && [ -e "$source/.git" ] || continue
  name=$(basename "$source")
  sha=$(git -C "$source" rev-parse HEAD)
  case "$sha" in *[!0-9a-f]*|'') echo "Invalid source revision: $name" >&2; exit 1;; esac
  [ "${#sha}" -eq 40 ] || exit 1
  printf '%s\t%s\n' "$name" "$sha" >> "$REV"
done
{ head -n 1 "$REV"; tail -n +2 "$REV" | sort; } > "$REV.tmp"
mv "$REV.tmp" "$REV"
printf 'core_id\tbuild_status\tartifact\n' > "$STATUS"
for core do
  file="$DIST/${core}_libretro.so"
  if [ ! -s "$file" ]; then printf '%s\tNOT_EMITTED\t-\n' "$core" >> "$STATUS"; continue; fi
  h=$("$READELF" -h "$file") || h=
  a=$("$READELF" -A "$file") || a=
  if printf '%s\n' "$h" | grep -Eq 'Class:[[:space:]]+ELF32' &&
     printf '%s\n' "$h" | grep -Eq 'Machine:[[:space:]]+ARM([[:space:]]|$)' &&
     printf '%s\n' "$h" | grep -q 'hard-float ABI' &&
     printf '%s\n' "$a" | grep -q 'Tag_ABI_VFP_args: VFP registers'; then
    printf '%s\tBUILT_ARMHF\t%s\n' "$core" "${core}_libretro.so" >> "$STATUS"
  else
    rm -f "$file"
    printf '%s\tINVALID_ELF_REMOVED\t-\n' "$core" >> "$STATUS"
  fi
done
