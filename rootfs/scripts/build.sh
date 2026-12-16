#!/usr/bin/env bash
set -euo pipefail

echo "[*] Starting build..."
echo "[*] Note: You can use this script to rebuild specific packages (eg. ./scripts/build.sh puppy-rebuild)."
make -C buildroot O="/src/out" BR2_EXTERNAL="/src" BR2_DL_DIR="/src/dl" "$@"

# Include a reproducible EGL/GLES diagnostic only after a complete Buildroot build.
if [ "$#" -eq 0 ]; then
    SYSROOT="/src/out/host/arm-buildroot-linux-gnueabihf/sysroot"
    CC="/src/out/host/bin/arm-buildroot-linux-gnueabihf-gcc"
    TARGET="/src/out/target"
    IMAGE="/src/out/images/rootfs.tar"
    SOURCE="/src/board/my-device/egl-gles-probe.c"
    RUNNER="/src/board/my-device/run-egl-probes.sh"
    OUTPUT="/src/out/egl-gles-probe"

    test -x "$CC"
    test -f "$SYSROOT/usr/include/EGL/egl.h"
    test -f "$SYSROOT/usr/include/GLES2/gl2.h"
    test -f "$SYSROOT/usr/include/gbm.h"
    test -f "$IMAGE"

    "$CC" --sysroot="$SYSROOT" -std=c11 -O2 -Wall -Wextra \
        -I"$SYSROOT/usr/include" "$SOURCE" \
        -L"$SYSROOT/usr/lib" -Wl,-rpath-link,"$SYSROOT/usr/lib" \
        -lEGL -lGLESv2 -lgbm -o "$OUTPUT"

    install -D -m 0755 "$OUTPUT" "$TARGET/usr/bin/egl-gles-probe"
    install -D -m 0755 "$RUNNER" "$TARGET/usr/bin/run-egl-probes.sh"

    # Buildroot's rootfs.tar is uncompressed; append the two root-owned test files.
    tar --format=pax --owner=0 --group=0 --numeric-owner -rf "$IMAGE" \
        -C "$TARGET" usr/bin/egl-gles-probe usr/bin/run-egl-probes.sh
    echo "[+] ARM EGL/GLES runtime probe added to rootfs.tar"
fi
