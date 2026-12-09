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

# Bundle GA36 Control Center from this exact GoodLuckOS Buildroot output.
# The app and its private ImGui runtime are installed together so the system
# libimgui.so is never overwritten by the HOME launcher.
GA36_CONTROL_CENTER_VERSION="0.3.0"
GA36_CONTROL_CENTER_COMMIT="91ce1f5a5b892368f77291b7a8b3546b8d7aa48e"
target_dir="$repo/../rootfs/out/target"
app_home="$staging/.local/share/ga36-control-center"

test -x "$target_dir/usr/bin/ga36-control-center"
test -x "$target_dir/usr/bin/ga36-gpu-benchmark"
test -f "$target_dir/usr/lib/libimgui.so"
chmod 0755 "$staging/.local/share/ga36-control-center/launch.sh"
chmod 0755 "$staging/.local/share/ga36-control-center/diagnostics/cma-lima-snapshot.sh"
test -x "$staging/.local/share/ga36-control-center/launch.sh"
test -x "$staging/.local/share/ga36-control-center/diagnostics/cma-lima-snapshot.sh"

install -D -m 0755 "$target_dir/usr/bin/ga36-control-center" "$app_home/ga36-control-center"
install -D -m 0755 "$target_dir/usr/bin/ga36-gpu-benchmark" "$app_home/ga36-gpu-benchmark"
install -D -m 0644 "$target_dir/usr/lib/libimgui.so" "$app_home/lib/libimgui.so"

goodluckos_commit=$(git -C "$repo/.." rev-parse HEAD 2>/dev/null || echo unknown)
cat > "$app_home/BUILD-INFO.txt" <<EOF
GA36 Control Center HOME payload
Version: $GA36_CONTROL_CENTER_VERSION
Upstream repository: https://github.com/ddfilho2-art/ga36control
Upstream branch: feature/0.3.0-gpu-benchmark
Upstream commit: $GA36_CONTROL_CENTER_COMMIT
GoodLuckOS source commit: $goodluckos_commit
Buildroot target binaries: /usr/bin/ga36-control-center and /usr/bin/ga36-gpu-benchmark
Private ImGui runtime: .local/share/ga36-control-center/lib/libimgui.so
The application does not replace system drivers, clocks, governors or power settings.
EOF

tar -cvf "$out/home.tar" -C "$staging" .
goodluckos_commit=$(git -C "$repo/.." rev-parse HEAD 2>/dev/null || echo unknown)
cat > "$out/home-manifest.txt" <<EOF
GoodLuckOS HOME payload
Kennel frontend:
  Version: v1.2.0
  Upstream: https://github.com/rincewindcz/kennel
  Release asset: kennel-glos.zip
  Release asset SHA-256: 682bdc383984f334d5841071cca98cf303e6950206e47a913fdb6dc6e3775be7
GA36 Control Center:
  Version: 0.3.0 (experimental GPU benchmark branch)
  Upstream: https://github.com/ddfilho2-art/ga36control
  Source commit: 91ce1f5a5b892368f77291b7a8b3546b8d7aa48e
  Built against GoodLuckOS commit: $goodluckos_commit
Hardware target: GA36-MB A33 / Panel 2 (experimental test target).
Gecko/Rhododendron identification remains pending verification against the original firmware hash.
Puppy remains the default boot launcher; Kennel and GA36 Control Center are optional applications.
The Control Center bundles a private ImGui runtime and does not replace the system library.
The app and GPU benchmark are read-only diagnostics; they do not change drivers, clocks or power settings.
EOF

echo "created $out/home.tar ($(du -h "$out/home.tar" | cut -f1))"
echo "created $out/home-manifest.txt"
