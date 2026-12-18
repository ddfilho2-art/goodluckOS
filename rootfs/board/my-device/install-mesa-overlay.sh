#!/bin/sh
# Installs only the isolated userspace graphics overlay. Never replaces /usr/lib.
set -eu

VERSION=26.2.8
PREFIX=/opt/goodluckos-gpu
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
DEST="$PREFIX/versions/$VERSION"
TMP="$PREFIX/versions/.staging-$VERSION-$$"

fail() { echo "ERROR: $*" >&2; exit 1; }
[ "$(id -u)" -eq 0 ] || fail "run as root, e.g. doas sh install-mesa-overlay.sh"
[ -d "$SCRIPT_DIR/payload/usr/lib" ] || fail "payload/usr/lib not found; extract the complete package first"
[ -s "$SCRIPT_DIR/MANIFEST.txt" ] || fail "MANIFEST.txt missing; package is incomplete"
[ -s "$SCRIPT_DIR/SHA256SUMS" ] || fail "SHA256SUMS missing; refusing an unverifiable package"
[ -s "$SCRIPT_DIR/payload/usr/lib/libgallium-26.2.8.so" ] || fail "Mesa Gallium library missing"
[ -s "$SCRIPT_DIR/payload/usr/lib/dri/libdril_dri.so" ] || fail "Mesa DRI loader shim missing from package"
for driver in lima swrast; do
    alias="$SCRIPT_DIR/payload/usr/lib/dri/${driver}_dri.so"
    [ -L "$alias" ] || fail "DRI alias missing: ${driver}_dri.so"
    [ -e "$alias" ] || fail "DRI alias is broken: ${driver}_dri.so"
    [ "$(readlink "$alias")" = "libdril_dri.so" ] || fail "unexpected ${driver}_dri.so target"
done
[ -s "$SCRIPT_DIR/payload/usr/lib/gbm/dri_gbm.so" ] || fail "GBM DRI backend missing from package"
case "$(uname -m)" in
    armv7l|armv7|armv8l) ;;
    *) fail "this package is ARMv7 hard-float; detected $(uname -m)" ;;
esac
[ -e /lib/ld-linux-armhf.so.3 ] || [ -e /lib/ld-linux.so.3 ] || fail "32-bit ARM hard-float loader not found"

command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is required to validate the package"
(cd "$SCRIPT_DIR" && sha256sum -c SHA256SUMS) || fail "payload checksum validation failed"

[ ! -e "$DEST" ] || fail "$DEST already exists; uninstall that version before reinstalling"
mkdir -p "$PREFIX/versions"
rm -rf "$TMP"
mkdir -p "$TMP"
cp -a "$SCRIPT_DIR/payload/." "$TMP/"

# Preflight all primary Mesa libraries against the target userspace if ldd is available.
if command -v ldd >/dev/null 2>&1; then
    for library in \
        "$TMP/usr/lib/libgallium-26.2.8.so" \
        "$TMP/usr/lib/libEGL.so.1.0.0" \
        "$TMP/usr/lib/libGLESv2.so.2.0.0" \
        "$TMP/usr/lib/libgbm.so.1.0.0" \
        "$TMP/usr/lib/gbm/dri_gbm.so" \
        "$TMP/usr/lib/dri/libdril_dri.so" \
        "$TMP/usr/lib/dri/lima_dri.so" \
        "$TMP/usr/lib/dri/swrast_dri.so"; do
        if ! LDD_OUTPUT=$(LD_LIBRARY_PATH="$TMP/usr/lib" ldd "$library" 2>&1); then
            rm -rf "$TMP"
            fail "dependency preflight failed for $library: $LDD_OUTPUT"
        fi
        if echo "$LDD_OUTPUT" | grep -Eq 'not found|version .* not found'; then
            rm -rf "$TMP"
            fail "missing/incompatible dynamic dependency for $library: $LDD_OUTPUT"
        fi
    done
fi

mv "$TMP" "$DEST"
if [ -L "$PREFIX/current" ]; then
    readlink "$PREFIX/current" > "$PREFIX/previous-version"
fi
ln -sfn "versions/$VERSION" "$PREFIX/current.new"
mv -f "$PREFIX/current.new" "$PREFIX/current"
cp "$SCRIPT_DIR/uninstall-mesa-overlay.sh" "$PREFIX/uninstall-mesa-overlay.sh"
chmod 0755 "$PREFIX/uninstall-mesa-overlay.sh"

echo "Installed isolated Mesa $VERSION overlay at $DEST"
echo "No files in /usr/lib, the kernel, boot partition, or Device Tree were replaced."
echo "Probe:              $PREFIX/current/usr/bin/goodluckos-gpu-probe"
echo "RetroArch Lima:     $PREFIX/current/usr/bin/goodluckos-retroarch-lima"
echo "RetroArch Softpipe: $PREFIX/current/usr/bin/goodluckos-retroarch-softpipe (CPU only)"
echo "Rollback: doas sh $PREFIX/uninstall-mesa-overlay.sh"
