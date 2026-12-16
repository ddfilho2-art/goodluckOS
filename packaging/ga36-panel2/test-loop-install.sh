#!/usr/bin/env bash
# Integration test for the 256 GB in-place updater and complete rollback.
# The card is a sparse loop-backed image; no physical device is touched.
set -Eeuo pipefail

PKG_DIR="$(readlink -f "$1")"
[[ -d "$PKG_DIR" ]] || { echo "Package directory missing: $PKG_DIR" >&2; exit 1; }

for cmd in truncate losetup parted partprobe udevadm mkfs.ext4 mkfs.vfat sfdisk lsblk blockdev mount umount mountpoint dd cmp grep sha256sum stat head wc; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Missing test dependency: $cmd" >&2; exit 1; }
done

WORK="$(mktemp -d /tmp/ga36-panel2-loop-test.XXXXXX)"
LOOP=""
SMALL_LOOP=""
cleanup() {
  set +e
  mountpoint -q "$WORK/linux" && umount "$WORK/linux"
  mountpoint -q "$WORK/home" && umount "$WORK/home"
  [[ -n "$LOOP" ]] && losetup -d "$LOOP"
  [[ -n "$SMALL_LOOP" ]] && losetup -d "$SMALL_LOOP"
  rm -rf "$WORK"
}
trap cleanup EXIT
mkdir -p "$WORK/linux" "$WORK/home"

# The production installer must refuse the original 64 GB card.
truncate -s 64G "$WORK/too-small-card.img"
SMALL_LOOP="$(losetup --find --show "$WORK/too-small-card.img")"
if GA36_AUTOMATED_TEST=1 bash "$PKG_DIR/install-ga36-panel2.sh" "$SMALL_LOOP" > "$WORK/small-card.log" 2>&1; then
  echo "Installer accepted a 64 GB card; the size guard failed." >&2
  exit 1
fi
grep -Fq "microSD experimental de 256 GB" "$WORK/small-card.log"
losetup -d "$SMALL_LOOP"
SMALL_LOOP=""

# Build the exact initial layout previously recorded for the user's 256 GB card:
# MBR, linux/ext4 at 128 MiB (384 MiB), HOME/vfat at 512 MiB (512 MiB).
IMAGE="$WORK/ga36-card-256gb.img"
truncate -s 256G "$IMAGE"
LOOP="$(losetup --find --show --partscan "$IMAGE")"
parted -s "$LOOP" mklabel msdos mkpart primary ext4 128MiB 512MiB mkpart primary fat32 512MiB 1024MiB
partprobe "$LOOP"
udevadm settle

ROOT_PART="$(lsblk -rpn -o NAME,PARTN "$LOOP" | awk '$2=="1"{print $1; exit}')"
HOME_PART="$(lsblk -rpn -o NAME,PARTN "$LOOP" | awk '$2=="2"{print $1; exit}')"
[[ -b "$ROOT_PART" && -b "$HOME_PART" ]] || { echo "Loop partitions were not created." >&2; exit 1; }

mkfs.ext4 -F -L linux "$ROOT_PART" >/dev/null
mkfs.vfat -F 32 -n HOME "$HOME_PART" >/dev/null
[[ "$(blockdev --getsize64 "$ROOT_PART")" -eq $((384 * 1024 * 1024)) ]]
[[ "$(blockdev --getsize64 "$HOME_PART")" -eq $((512 * 1024 * 1024)) ]]

mount -t ext4 "$ROOT_PART" "$WORK/linux"
printf 'PREINSTALL_ROOTFS_MARKER\n' > "$WORK/linux/preinstall-rootfs-marker.txt"
umount "$WORK/linux"

mount -t vfat "$HOME_PART" "$WORK/home"
mkdir -p "$WORK/home/.config/retroarch" "$WORK/home/.local/share" "$WORK/home/roms"
printf 'PREINSTALL_RETROARCH_CONFIG\n' > "$WORK/home/.config/retroarch/retroarch.cfg"
printf 'PREINSTALL_APP_LIST\n' > "$WORK/home/apps.puppy"
printf 'KEEP_ROM_BYTES\n' > "$WORK/home/roms/keep-this-rom.rom"
printf 'USER_LOCAL_DATA\n' > "$WORK/home/.local/keep-this-file.txt"
umount "$WORK/home"

BOOT_OFFSET=172032
BOOT_MARKER='PREINSTALL_BOOT_REGION_MARKER'
BOOT_MARKER_LEN="$(printf '%s' "$BOOT_MARKER" | wc -c)"
printf '%s' "$BOOT_MARKER" | dd of="$LOOP" bs=1 seek=$((BOOT_OFFSET * 512)) conv=notrunc status=none
sfdisk --dump "$LOOP" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/partition-table-before.txt"

TEST_PACKAGE="$WORK/test-package"
cp -a "$PKG_DIR" "$TEST_PACKAGE"

echo "Running installer against a sparse 256 GB loop image..."
GA36_AUTOMATED_TEST=1 bash "$TEST_PACKAGE/install-ga36-panel2.sh" "$LOOP"

sfdisk --dump "$LOOP" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/partition-table-after-install.txt"
cmp "$WORK/partition-table-before.txt" "$WORK/partition-table-after-install.txt"

mount -t ext4 "$ROOT_PART" "$WORK/linux"
test -e "$WORK/linux/sbin/init"
test -f "$WORK/linux/etc/init.d/S01resize-home"
test -x "$WORK/linux/usr/bin/resize-home"
grep -Fq 'NAME=Resize Home' "$WORK/linux/usr/share/puppy/apps.puppy"
grep -Fq 'COMMAND=resize-home' "$WORK/linux/usr/share/puppy/apps.puppy"
test ! -e "$WORK/linux/preinstall-rootfs-marker.txt"
umount "$WORK/linux"

mount -t vfat "$HOME_PART" "$WORK/home"
grep -Fq 'KEEP_ROM_BYTES' "$WORK/home/roms/keep-this-rom.rom"
grep -Fq 'USER_LOCAL_DATA' "$WORK/home/.local/keep-this-file.txt"
if grep -Fq 'PREINSTALL_RETROARCH_CONFIG' "$WORK/home/.config/retroarch/retroarch.cfg"; then
  echo "HOME overlay did not update RetroArch configuration." >&2
  exit 1
fi
if grep -Fq 'PREINSTALL_APP_LIST' "$WORK/home/apps.puppy"; then
  echo "HOME overlay did not update the Puppy app list." >&2
  exit 1
fi
umount "$WORK/home"

HOME_BYTES="$(blockdev --getsize64 "$HOME_PART")"
[[ "$HOME_BYTES" -eq $((512 * 1024 * 1024)) ]] || { echo "Installer unexpectedly changed HOME partition size." >&2; exit 1; }

KERNEL_BYTES="$(stat -c '%s' "$TEST_PACKAGE/android_boot_a33_panel2.img")"
KERNEL_SECTORS=$(((KERNEL_BYTES + 511) / 512))
dd if="$LOOP" of="$WORK/kernel-readback.img" bs=512 skip="$BOOT_OFFSET" count="$KERNEL_SECTORS" status=none
truncate -s "$KERNEL_BYTES" "$WORK/kernel-readback.img"
cmp "$TEST_PACKAGE/android_boot_a33_panel2.img" "$WORK/kernel-readback.img"

echo "Running full rollback against the same sparse 256 GB loop image..."
GA36_AUTOMATED_TEST=1 bash "$TEST_PACKAGE/rollback-ga36-panel2.sh" "$LOOP"

sfdisk --dump "$LOOP" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/partition-table-after-rollback.txt"
cmp "$WORK/partition-table-before.txt" "$WORK/partition-table-after-rollback.txt"

mount -t ext4 "$ROOT_PART" "$WORK/linux"
grep -Fq 'PREINSTALL_ROOTFS_MARKER' "$WORK/linux/preinstall-rootfs-marker.txt"
umount "$WORK/linux"

mount -t vfat "$HOME_PART" "$WORK/home"
grep -Fq 'PREINSTALL_RETROARCH_CONFIG' "$WORK/home/.config/retroarch/retroarch.cfg"
grep -Fq 'PREINSTALL_APP_LIST' "$WORK/home/apps.puppy"
grep -Fq 'KEEP_ROM_BYTES' "$WORK/home/roms/keep-this-rom.rom"
grep -Fq 'USER_LOCAL_DATA' "$WORK/home/.local/keep-this-file.txt"
umount "$WORK/home"

dd if="$LOOP" of="$WORK/boot-marker-readback.bin" bs=1 skip=$((BOOT_OFFSET * 512)) count="$BOOT_MARKER_LEN" status=none
printf '%s' "$BOOT_MARKER" > "$WORK/boot-marker-expected.bin"
cmp "$WORK/boot-marker-expected.bin" "$WORK/boot-marker-readback.bin"

echo "PASS: the updater refused 64 GB, updated the 256 GB layout, preserved the MBR and unrelated HOME data, and rollback restored both partitions and the reserved boot area."
