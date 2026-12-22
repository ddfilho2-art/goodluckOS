#!/usr/bin/env bash
set -euo pipefail
TARGET=${1:?usage: integrate-mesa-overlay.sh TARGET ROOTFS_TAR OVERLAY_ARCHIVE}
ROOTFS_TAR=${2:?missing rootfs tar}
ARCHIVE=${3:?missing Mesa archive}
VERSION=26.2.8
PREFIX="$TARGET/opt/goodluckos-gpu"
VERSION_DIR="$PREFIX/versions/$VERSION"
TMP=$(mktemp -d "${TMPDIR:-/src/out}/mesa-integrate.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
fail() { echo "ERROR: $*" >&2; exit 1; }
[[ -d "$TARGET/usr/lib" ]] || fail "Buildroot target libraries missing"
[[ -s "$ROOTFS_TAR" && -s "$ARCHIVE" ]] || fail "rootfs or overlay archive missing"
[[ ! -e "$PREFIX/current" && ! -L "$PREFIX/current" ]] || fail "unexpected existing overlay"
tar -xzf "$ARCHIVE" -C "$TMP"
[[ -s "$TMP/MANIFEST.txt" && -s "$TMP/SHA256SUMS" ]] || fail "overlay manifest/checksums missing"
(cd "$TMP" && sha256sum -c SHA256SUMS)
for item in \
  payload/usr/lib/libEGL.so.1.0.0 \
  payload/usr/lib/libGLESv2.so.2.0.0 \
  payload/usr/lib/libgallium-$VERSION.so \
  payload/usr/lib/libgbm.so.1.0.0 \
  payload/usr/lib/gbm/dri_gbm.so \
  payload/usr/lib/dri/libdril_dri.so \
  payload/usr/lib/dri/lima_dri.so \
  payload/usr/lib/dri/swrast_dri.so \
  payload/usr/bin/egl-gles-probe \
  payload/usr/bin/run-egl-probes.sh \
  payload/usr/bin/goodluckos-gpu-probe \
  payload/usr/bin/goodluckos-retroarch-lima \
  payload/usr/bin/goodluckos-retroarch-softpipe \
  uninstall-mesa-overlay.sh; do
  [[ -e "$TMP/$item" ]] || fail "required overlay file missing: $item"
done
for driver in lima swrast; do
  alias="$TMP/payload/usr/lib/dri/${driver}_dri.so"
  [[ -L "$alias" && -e "$alias" ]] || fail "invalid DRI alias: $driver"
  [[ "$(readlink "$alias")" == "libdril_dri.so" ]] || fail "unexpected DRI alias target: $driver"
done
mkdir -p "$VERSION_DIR/usr"
cp -a "$TMP/payload/usr/." "$VERSION_DIR/usr/"
mkdir -p "$PREFIX"
ln -s "versions/$VERSION" "$PREFIX/current"
install -D -m 0755 "$TMP/uninstall-mesa-overlay.sh" \
  "$TARGET/usr/local/sbin/goodluckos-remove-mesa-overlay"
mkdir -p "$TARGET/usr/share/doc"
cat > "$TARGET/usr/share/doc/goodluckos-mesa-overlay.txt" <<DOC
GoodLuckOS integrated experimental graphics userspace
Mesa: $VERSION
Drivers: Lima (Mali Utgard/Mali-400) and Softpipe (CPU fallback)
Prefix: /opt/goodluckos-gpu/versions/$VERSION
Active link: /opt/goodluckos-gpu/current
Global graphics profile: Stock by default; select Stock, Lima or Softpipe in Puppy > System > System Settings.
Changes activate after reboot. Standard RetroArch and other apps follow the global profile.
The explicit RetroArch (Lima Experimental) launcher always forces Lima.
Diagnostics: Puppy > System > GA36 Control Center > Diagnostico.
Recovery without a terminal: edit /home/player/.local/share/goodluckos/gpu-driver-profile.txt on HOME to contain only "stock", then reboot.
No kernel, firmware, bootloader or DTB files are replaced by the Mesa userspace overlay.
Physical Lima operation still requires validation on the console.
DOC
tar --delete -f "$ROOTFS_TAR" \
  ./opt/goodluckos-gpu \
  ./usr/local/sbin/goodluckos-remove-mesa-overlay \
  ./usr/share/doc/goodluckos-mesa-overlay.txt 2>/dev/null || true
tar --format=pax --owner=0 --group=0 --numeric-owner -rf "$ROOTFS_TAR" \
  -C "$TARGET" \
  ./opt/goodluckos-gpu \
  ./usr/local/sbin/goodluckos-remove-mesa-overlay \
  ./usr/share/doc/goodluckos-mesa-overlay.txt
tar -tf "$ROOTFS_TAR" > "$TMP/rootfs-list.txt"
for item in \
  ./opt/goodluckos-gpu/versions/$VERSION/usr/lib/libgallium-$VERSION.so \
  ./opt/goodluckos-gpu/versions/$VERSION/usr/lib/dri/libdril_dri.so \
  ./opt/goodluckos-gpu/versions/$VERSION/usr/bin/goodluckos-gpu-probe \
  ./usr/local/sbin/goodluckos-remove-mesa-overlay \
  ./usr/share/doc/goodluckos-mesa-overlay.txt; do
  grep -Fxq "$item" "$TMP/rootfs-list.txt" || fail "rootfs archive validation failed: $item"
done
tar -tvf "$ROOTFS_TAR" > "$TMP/rootfs-verbose.txt"
grep -Fq "current -> versions/$VERSION" "$TMP/rootfs-verbose.txt" || fail "current version symlink missing"
echo "[+] Mesa $VERSION integrated into rootfs tar; default RetroArch remains unchanged."
