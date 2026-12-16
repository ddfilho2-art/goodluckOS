#!/usr/bin/env bash
# Automated CI integration test for kernel-only Panel 1 recovery.
set -Eeuo pipefail
PKG_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
APPLY="$PKG_DIR/apply-panel1-kernel.sh"
RESTORE="$PKG_DIR/restore-pre-panel1-kernel.sh"
WORK="$(mktemp -d /tmp/ga36-panel1-looptest.XXXXXX)"
LOOP=""
cleanup(){
  set +e
  [[ -z "$LOOP" ]] || losetup -d "$LOOP" 2>/dev/null
  udevadm settle 2>/dev/null
  rm -rf "$WORK"
}
trap cleanup EXIT
fail(){ echo "FAIL: $*" >&2; exit 1; }
for c in truncate losetup sfdisk partprobe udevadm mkfs.ext4 mkfs.vfat blockdev dd cmp grep awk bash stat tail truncate; do command -v "$c" >/dev/null 2>&1 || fail "missing $c"; done
[[ -s "$PKG_DIR/android_boot_a33_panel1.img" ]] || fail "Panel 1 image missing"

# Negative test: the updater must reject an original-size 64 GB disk.
truncate -s 64G "$WORK/small.img"
SMALL_LOOP="$(losetup --find --show "$WORK/small.img")"
if GA36_AUTOMATED_TEST=1 bash "$APPLY" "$SMALL_LOOP" > "$WORK/negative.log" 2>&1; then
  losetup -d "$SMALL_LOOP"
  fail "64 GB disk unexpectedly accepted"
fi
losetup -d "$SMALL_LOOP"
grep -Fq "Disco menor que 200 GB" "$WORK/negative.log" || fail "64 GB rejected for unexpected reason"
echo "PASS: 64 GB card rejected before any write"

# Sparse 256 GB card with the approved MBR layout.
truncate -s 256G "$WORK/ga36-panel1-test.img"
LOOP="$(losetup --find --show --partscan "$WORK/ga36-panel1-test.img")"
sfdisk "$LOOP" <<EOF_PARTS
label: dos
label-id: 0x041d1d81
unit: sectors

${LOOP}p1 : start=262144, size=786432, type=83
${LOOP}p2 : start=1048576, size=1048576, type=c
EOF_PARTS
partprobe "$LOOP"
udevadm settle
mkfs.ext4 -F -L linux "${LOOP}p1" >/dev/null
mkfs.vfat -F 32 -n HOME "${LOOP}p2" >/dev/null
printf 'ROOTFS-PANEL1-TEST-SENTINEL' | dd of="${LOOP}p1" bs=1 seek=$((350 * 1024 * 1024)) conv=notrunc status=none
printf 'HOME-PANEL1-TEST-SENTINEL' | dd of="${LOOP}p2" bs=1 seek=$((500 * 1024 * 1024)) conv=notrunc status=none
printf 'PREVIOUS-BOOT-REGION-SENTINEL' | dd of="$LOOP" bs=1 seek=$((172032 * 512)) conv=notrunc status=none
printf 'BOOT-TAIL-SENTINEL' | dd of="$LOOP" bs=1 seek=$(((262144 * 512) - 32)) conv=notrunc status=none

sfdisk --dump "$LOOP" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/table-before.sfdisk"
dd if="${LOOP}p1" of="$WORK/root-before.img" bs=4M status=none
dd if="${LOOP}p2" of="$WORK/home-before.img" bs=4M status=none
dd if="$LOOP" of="$WORK/boot-before.img" bs=512 skip=172032 count=90112 status=none

GA36_AUTOMATED_TEST=1 bash "$APPLY" "$LOOP" > "$WORK/apply.log" 2>&1 || { cat "$WORK/apply.log"; fail "Panel 1 update failed"; }
grep -Fq "PANEL 1 INSTALADO E CONFERIDO" "$WORK/apply.log" || fail "Apply success marker missing"
dd if="${LOOP}p1" of="$WORK/root-after.img" bs=4M status=none
dd if="${LOOP}p2" of="$WORK/home-after.img" bs=4M status=none
cmp -s "$WORK/root-before.img" "$WORK/root-after.img" || fail "Rootfs changed"
cmp -s "$WORK/home-before.img" "$WORK/home-after.img" || fail "HOME changed"
sfdisk --dump "$LOOP" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/table-after.sfdisk"
cmp -s "$WORK/table-before.sfdisk" "$WORK/table-after.sfdisk" || fail "MBR geometry changed"
dd if="$LOOP" of="$WORK/panel1-readback.img" bs=512 skip=172032 count="$((( $(stat -c '%s' "$PKG_DIR/android_boot_a33_panel1.img") + 511) / 512))" status=none
truncate -s "$(stat -c '%s' "$PKG_DIR/android_boot_a33_panel1.img")" "$WORK/panel1-readback.img"
cmp -s "$PKG_DIR/android_boot_a33_panel1.img" "$WORK/panel1-readback.img" || fail "Panel 1 image read-back mismatch"

BACKUP_DIR="$(sed -n 's/^Backup do boot Panel 2: //p' "$WORK/apply.log" | tail -n 1)"
[[ -d "$BACKUP_DIR" ]] || fail "Backup directory missing"
GA36_AUTOMATED_TEST=1 bash "$RESTORE" "$LOOP" "$BACKUP_DIR" > "$WORK/restore.log" 2>&1 || { cat "$WORK/restore.log"; fail "Boot restore failed"; }
grep -Fq "Área de boot anterior restaurada byte a byte" "$WORK/restore.log" || fail "Restore success marker missing"
dd if="$LOOP" of="$WORK/boot-after-restore.img" bs=512 skip=172032 count=90112 status=none
cmp -s "$WORK/boot-before.img" "$WORK/boot-after-restore.img" || fail "Previous boot region was not restored exactly"
sfdisk --dump "$LOOP" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/table-after-restore.sfdisk"
cmp -s "$WORK/table-before.sfdisk" "$WORK/table-after-restore.sfdisk" || fail "MBR changed after restore"
rm -rf "$BACKUP_DIR"
echo "PASS: Panel 1 kernel-only write and read-back on sparse 256 GB card"
echo "PASS: rootfs, HOME and MBR remain byte-for-byte unchanged"
echo "PASS: previous boot region restored byte-for-byte"
