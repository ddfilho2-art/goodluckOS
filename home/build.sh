#!/usr/bin/env bash
# Build the HOME partition payload. Kennel is pinned to an upstream GoodLuckOS release
# and is added to HOME as an optional launcher; Puppy remains the default at first boot.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
overlay="$repo/overlay"
staging="$repo/staging"
out="$repo/out"

mkdir -p "$out"

# Keep empty ROM folders in the generated HOME archive.
mkdir -p "$overlay/roms/nes/icons"
mkdir -p "$overlay/roms/snes/icons"
mkdir -p "$overlay/roms/gba/icons"
mkdir -p "$overlay/roms/gbc/icons"
mkdir -p "$overlay/roms/gb/icons"
mkdir -p "$overlay/roms/psx/icons"
mkdir -p "$overlay/roms/genesis/icons"
mkdir -p "$overlay/roms/sms/icons"
mkdir -p "$overlay/roms/gg/icons"
mkdir -p "$overlay/roms/segacd/icons"
mkdir -p "$overlay/roms/psp/icons"
mkdir -p "$overlay/roms/dos/icons"
mkdir -p "$overlay/roms/nds/icons"
mkdir -p "$overlay/roms/n64/icons"
mkdir -p "$overlay/roms/dreamcast/icons"
mkdir -p "$overlay/roms/saturn/icons"
mkdir -p "$overlay/.config/retroarch/cores"

rm -rf "$staging"
rm -f "$out/home.tar" "$out/home-manifest.txt"
mkdir -p "$staging"
cp -a "$overlay/." "$staging/"

# Adds the pinned kennel-glos.zip into the staging tree, not into the source overlay.
# This keeps generated binaries out of Git and makes the HOME archive reproducible.
"$repo/fetch-kennel.sh" "$staging"
install -m 0644 "$repo/licenses/kennel-MIT-LICENSE.txt" "$staging/ports/kennel/LICENSE"

cat > "$staging/ports/kennel/GOODLUCKOS-INTEGRATION.txt" <<'EOF'
Bundled by ddfilho2-art/goodluckOS.
Upstream: https://github.com/rincewindcz/kennel
Release: v1.2.0
Asset: kennel-glos.zip
Asset SHA-256: 682bdc383984f334d5841071cca98cf303e6950206e47a913fdb6dc6e3775be7
The Puppy launcher remains the default on first boot. Start kennel from Puppy, then
select Settings > Launcher at boot > kennel after confirming it works on the device.
EOF

tar -cvf "$out/home.tar" -C "$staging" .
cat > "$out/home-manifest.txt" <<'EOF'
GoodLuckOS HOME payload
Includes the pinned upstream kennel v1.2.0 GoodLuckOS package.
Release: v1.2.0
Upstream: https://github.com/rincewindcz/kennel
Release asset: kennel-glos.zip
Release asset SHA-256: 682bdc383984f334d5841071cca98cf303e6950206e47a913fdb6dc6e3775be7
Puppy remains the default boot launcher; kennel is installed as an optional launcher.
Identified hardware variant: GA36-MB A33 Gecko (original script.bin SHA-256: f6b72e9705f528c42ca5bef7ee39fddfd9ddc5369d365c17324ca6d9f8770898).
Display panel: inherited from the existing kernel; this payload does not include or alter the kernel or Device Tree.
EOF

echo "created $out/home.tar ($(du -h "$out/home.tar" | cut -f1))"
echo "created $out/home-manifest.txt"
