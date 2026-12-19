#!/usr/bin/env bash
set -euo pipefail

echo "[*] Starting Buildroot build..."
echo "[*] A package-only rebuild skips the final EGL/GLES probe and overlay packaging."
make -C buildroot O="/src/out" BR2_EXTERNAL="/src" BR2_DL_DIR="/src/dl" "$@"

# The extra diagnostics and distributable overlay are created only after a full build.
if [ "$#" -ne 0 ]; then
    exit 0
fi

SYSROOT="/src/out/host/arm-buildroot-linux-gnueabihf/sysroot"
CC="/src/out/host/bin/arm-buildroot-linux-gnueabihf-gcc"
TARGET="/src/out/target"
IMAGE="/src/out/images/rootfs.tar"
SOURCE="/src/board/my-device/egl-gles-probe.c"
RUNNER="/src/board/my-device/run-egl-probes.sh"
OUTPUT="/src/out/egl-gles-probe"

for required in "$CC" "$SYSROOT/usr/include/EGL/egl.h" \
    "$SYSROOT/usr/include/GLES2/gl2.h" "$SYSROOT/usr/include/gbm.h" \
    "$IMAGE" "$SOURCE" "$RUNNER"; do
    [ -e "$required" ] || { echo "ERROR: required build input missing: $required" >&2; exit 1; }
done
[ -x "$CC" ] || { echo "ERROR: cross-compiler is not executable: $CC" >&2; exit 1; }

"$CC" --sysroot="$SYSROOT" -std=c11 -O2 -Wall -Wextra \
    -I"$SYSROOT/usr/include" "$SOURCE" \
    -L"$SYSROOT/usr/lib" -Wl,-rpath-link,"$SYSROOT/usr/lib" \
    -Wl,-rpath,'$ORIGIN/../lib' \
    -lEGL -lGLESv2 -lgbm -o "$OUTPUT"

install -D -m 0755 "$OUTPUT" "$TARGET/usr/bin/egl-gles-probe"
install -D -m 0755 "$RUNNER" "$TARGET/usr/bin/run-egl-probes.sh"

# Make this step idempotent: remove prior probe entries before appending current ones.
tar --delete -f "$IMAGE" ./usr/bin/egl-gles-probe ./usr/bin/run-egl-probes.sh 2>/dev/null || true
tar --format=pax --owner=0 --group=0 --numeric-owner -rf "$IMAGE" \
    -C "$TARGET" ./usr/bin/egl-gles-probe ./usr/bin/run-egl-probes.sh

echo "[+] ARM EGL/GLES runtime probe added to rootfs.tar"

# Create a small, reversible userspace package. Do NOT install rootfs.tar as this package.
bash "/src/scripts/package-mesa-overlay.sh" "$TARGET" "/src/out/images"

# Embed the verified Mesa overlay at build time; no on-device doas install.
bash "/src/scripts/integrate-mesa-overlay.sh" \
    "$TARGET" "$IMAGE" \
    "/src/out/images/goodluckos-mesa-lima-softpipe-overlay-armv7.tar.gz"
