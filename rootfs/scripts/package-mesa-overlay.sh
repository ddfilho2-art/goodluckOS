#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
TARGET=${1:-/src/out/target}
IMAGE_DIR=${2:-/src/out/images}
SOURCE_DIR=/src/board/my-device
VERSION=26.2.8
STAGE=/src/out/mesa-overlay-stage
BUNDLE="$STAGE/bundle"
PAYLOAD="$BUNDLE/payload/usr"
ARCHIVE="$IMAGE_DIR/goodluckos-mesa-lima-softpipe-overlay-armv7.tar.gz"

fail() { echo "ERROR: $*" >&2; exit 1; }
[ -d "$TARGET/usr/lib" ] || fail "Buildroot target library directory missing"
[ -s "$TARGET/usr/lib/libgallium-$VERSION.so" ] || fail "Mesa Gallium library not found"
DRI_DIR="$TARGET/usr/lib/dri"
[ -s "$DRI_DIR/libdril_dri.so" ] || fail "Mesa DRI loader shim missing; EGL+GBM DRI shim patch was not applied"
[ -s "$TARGET/usr/lib/gbm/dri_gbm.so" ] || fail "GBM backend dri_gbm.so not found"
[ -x "$TARGET/usr/bin/egl-gles-probe" ] || fail "EGL/GLES probe not installed in target"
[ -x "$TARGET/usr/bin/run-egl-probes.sh" ] || fail "EGL/GLES runner not installed in target"

rm -rf "$STAGE"
mkdir -p "$PAYLOAD/lib/gbm" "$PAYLOAD/bin"

copy_glob() {
    local pattern=$1
    local found=0 item
    for item in $TARGET/usr/lib/$pattern; do
        if [ -e "$item" ] || [ -L "$item" ]; then
            case "$item" in *-gdb.py) continue ;; esac
            cp -a "$item" "$PAYLOAD/lib/"
            found=1
        fi
    done
    [ "$found" -eq 1 ] || fail "required library pattern missing: $pattern"
}

copy_glob 'libEGL.so*'
copy_glob 'libGLESv1_CM.so*'
copy_glob 'libGLESv2.so*'
copy_glob "libgallium-$VERSION.so"
copy_glob 'libgbm.so*'
copy_glob 'libdrm.so*'
copy_glob 'libexpat.so*'
copy_glob 'libz.so*'
copy_glob 'libstdc++.so*'

# Buildroot places libgcc_s in /lib rather than /usr/lib on this target.
found_libgcc=0
for item in "$TARGET"/lib/libgcc_s.so*; do
    if [ -e "$item" ] || [ -L "$item" ]; then
        cp -a "$item" "$PAYLOAD/lib/"
        found_libgcc=1
    fi
done
[ "$found_libgcc" -eq 1 ] || fail "libgcc_s runtime missing under $TARGET/lib"

cp -a "$TARGET/usr/lib/gbm/dri_gbm.so" "$PAYLOAD/lib/gbm/"

# Mesa 26.2 uses libdril_dri.so as the DRI entry-point shim. The actual
# Gallium drivers live in libgallium; driver-specific DRI names are aliases
# to the shim, not to the Gallium library. Validate both exported entrypoints
# and the symlink targets before copying the complete DRI loader set.
mkdir -p "$PAYLOAD/lib/dri"
for driver in lima swrast; do
    alias="$DRI_DIR/${driver}_dri.so"
    [ -L "$alias" ] || fail "Mesa DRI alias missing: ${driver}_dri.so"
    [ -e "$alias" ] || fail "Mesa DRI alias is broken: ${driver}_dri.so"
    link_target=$(readlink "$alias")
    [ "$link_target" = "libdril_dri.so" ] || \
        fail "unexpected ${driver}_dri.so target: $link_target"
    bash "$SCRIPT_DIR/check-mesa-dri-symbol.sh" "$DRI_DIR/libdril_dri.so" "$driver"
    cp -a "$alias" "$PAYLOAD/lib/dri/"
done
cp -a "$DRI_DIR/libdril_dri.so" "$PAYLOAD/lib/dri/"
cp -a "$TARGET/usr/bin/egl-gles-probe" "$PAYLOAD/bin/"
cp -a "$SOURCE_DIR/run-egl-probes.sh" "$PAYLOAD/bin/"
cp -a "$SOURCE_DIR/gpu-probe.sh" "$PAYLOAD/bin/goodluckos-gpu-probe"
cp -a "$SOURCE_DIR/retroarch-lima.sh" "$PAYLOAD/bin/goodluckos-retroarch-lima"
cp -a "$SOURCE_DIR/retroarch-softpipe.sh" "$PAYLOAD/bin/goodluckos-retroarch-softpipe"
cp -a "$TARGET/usr/bin/drm_info" "$PAYLOAD/bin/" 2>/dev/null || true
cp -a "$SOURCE_DIR/install-mesa-overlay.sh" "$BUNDLE/"
cp -a "$SOURCE_DIR/uninstall-mesa-overlay.sh" "$BUNDLE/"

chmod 0755 "$PAYLOAD/bin/egl-gles-probe" "$PAYLOAD/bin/run-egl-probes.sh" \
    "$PAYLOAD/bin/goodluckos-gpu-probe" \
    "$PAYLOAD/bin/goodluckos-retroarch-lima" "$PAYLOAD/bin/goodluckos-retroarch-softpipe" \
    "$BUNDLE/install-mesa-overlay.sh" "$BUNDLE/uninstall-mesa-overlay.sh"

cat > "$BUNDLE/MANIFEST.txt" <<MANIFEST
GoodLuckOS isolated Mesa graphics overlay
Mesa: $VERSION
Gallium drivers: Lima + Softpipe
DRI shim: libdril_dri.so; aliases lima_dri.so and swrast_dri.so -> libdril_dri.so (exports verified)
Target: ARMv7 / Cortex-A7 / NEON / hard-float
LLVM: disabled
APIs built: EGL, OpenGL ES 1.x and 2.x (runtime capability is driver-specific)
Available profiles: Stock (safe default), Lima (GPU accelerated GLES 2 path), Softpipe (CPU renderer)
The global profile is selected in System Settings and activated after reboot.
Install prefix: /opt/goodluckos-gpu/versions/$VERSION
No kernel, firmware, Device Tree, boot partition, /usr/lib or base RetroArch files are replaced.
MANIFEST

(cd "$BUNDLE" && find payload -type f -print | LC_ALL=C sort | xargs sha256sum > SHA256SUMS)
mkdir -p "$IMAGE_DIR"
rm -f "$ARCHIVE" "$ARCHIVE.sha256"
tar -czf "$ARCHIVE" -C "$BUNDLE" .
(cd "$IMAGE_DIR" && sha256sum "$(basename "$ARCHIVE")" > "$(basename "$ARCHIVE").sha256")

echo "[+] Isolated graphics overlay packaged: $ARCHIVE"
