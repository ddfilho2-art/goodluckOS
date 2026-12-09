#!/usr/bin/env bash
# Fetch and safely stage the upstream GoodLuckOS build of kennel.
# Set KENNEL_GLOS_ZIP to use a previously downloaded copy; the SHA-256 is always checked.
set -euo pipefail

target=${1:?Usage: fetch-kennel.sh <HOME-staging-directory>}
version="v1.2.0"
url="https://github.com/rincewindcz/kennel/releases/download/${version}/kennel-glos.zip"
expected_sha256="682bdc383984f334d5841071cca98cf303e6950206e47a913fdb6dc6e3775be7"

mkdir -p "$target"
target=$(cd "$target" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
archive="$tmp/kennel-glos.zip"

if [[ -n "${KENNEL_GLOS_ZIP:-}" ]]; then
    [[ -f "$KENNEL_GLOS_ZIP" ]] || { echo "KENNEL_GLOS_ZIP not found: $KENNEL_GLOS_ZIP" >&2; exit 1; }
    cp "$KENNEL_GLOS_ZIP" "$archive"
else
    command -v curl >/dev/null || { echo "curl is required to fetch kennel v${version}" >&2; exit 1; }
    curl --fail --location --retry 3 --connect-timeout 20 --max-time 300 "$url" --output "$archive"
fi

printf '%s  %s\n' "$expected_sha256" "$archive" | sha256sum --check -

# Validate archive paths and reject symlinks before extraction.
python3 - "$archive" "$target" <<'PY'
import pathlib
import stat
import sys
import zipfile

archive = pathlib.Path(sys.argv[1])
root = pathlib.Path(sys.argv[2]).resolve()
required = [
    "ports/kennel/kennel",
    "ports/kennel/kennel-read",
    "ports/kennel/kennel-term",
    "ports/kennel/kennel-calc",
    "ports/kennel/kennel-edit",
    "ports/kennel/kennel-music",
    "ports/kennel/platforms/goodluckos.ini",
    ".local/share/applications/kennel.puppy",
    ".local/share/applications/books.puppy",
]
with zipfile.ZipFile(archive) as zf:
    bad = zf.testzip()
    if bad:
        raise SystemExit(f"corrupt ZIP member: {bad}")
    seen = set()
    total = 0
    members = []
    for info in zf.infolist():
        name = pathlib.PurePosixPath(info.filename)
        if name.is_absolute() or "\\" in info.filename or any(p in ("..", "") for p in name.parts):
            raise SystemExit(f"unsafe ZIP path: {info.filename}")
        if info.filename in seen:
            raise SystemExit(f"duplicate ZIP member: {info.filename}")
        seen.add(info.filename)
        total += info.file_size
        if total > 32 * 1024 * 1024:
            raise SystemExit("kennel archive exceeds the 32 MiB safety limit")
        mode = (info.external_attr >> 16) & 0xFFFF
        if stat.S_ISLNK(mode):
            raise SystemExit(f"symlink not allowed in kennel archive: {info.filename}")
        destination = (root / pathlib.Path(*name.parts)).resolve()
        try:
            destination.relative_to(root)
        except ValueError:
            raise SystemExit(f"ZIP path escapes HOME staging: {info.filename}")
        members.append((info, destination, stat.S_IMODE(mode)))

    # Preserve existing HOME directories, but never overwrite existing files.
    for info, destination, _ in members:
        if destination.exists():
            if info.is_dir() and destination.is_dir():
                continue
            raise SystemExit(f"refusing to overwrite existing HOME path: {destination.relative_to(root)}")

    for info, destination, mode in members:
        if info.is_dir():
            destination.mkdir(parents=True, exist_ok=True)
            continue
        destination.parent.mkdir(parents=True, exist_ok=True)
        with zf.open(info) as source, destination.open("xb") as output:
            while True:
                chunk = source.read(1024 * 1024)
                if not chunk:
                    break
                output.write(chunk)
        if mode:
            destination.chmod(mode)

for item in required:
    path = root / item
    if not path.is_file() or path.stat().st_size == 0:
        raise SystemExit(f"required kennel payload file missing or empty: {item}")

for name in ("kennel", "kennel-read", "kennel-term", "kennel-calc", "kennel-edit", "kennel-music", "kennel-run"):
    path = root / "ports/kennel" / name
    if path.exists():
        path.chmod(0o755)
PY

echo "staged kennel ${version} into $target"
