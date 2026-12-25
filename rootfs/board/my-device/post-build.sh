#!/bin/sh
set -e

TARGET_DIR=$1
INITTAB="${TARGET_DIR}/etc/inittab"

# Add USB serial gadget console if it doesn't already exist
if ! grep -q "^ttyGS0" "$INITTAB"; then
    echo "" >> "$INITTAB"
    echo "# USB Gadget Serial - Standard login" >> "$INITTAB"
    echo "ttyGS0::respawn:/sbin/getty -L ttyGS0 115200 vt100" >> "$INITTAB"
fi

# Disable default getty on tty1
sed -i 's/^tty1::respawn/#tty1::respawn/' "${INITTAB}"

# Modify the triggerhappy init.d script so that it runs as root instead of 'nobody'
sed -i 's/ --user nobody//' "$TARGET_DIR"/etc/init.d/S*triggerhappy
# Move triggerhappy daemon launch way later in the boot process.
# It behaves badly when it's too early.
if [ -f "$TARGET_DIR/etc/init.d/S10triggerhappy" ]; then
    mv ${TARGET_DIR}/etc/init.d/S10triggerhappy ${TARGET_DIR}/etc/init.d/S99triggerhappy
fi

mkdir -p "${TARGET_DIR}/etc/player-flags"
# Player-owned request/status directory: the resize-home GUI runs as UID/GID 1000
# and must be able to create or cancel its reboot request without unrestricted doas.
chown 1000:1000 "${TARGET_DIR}/etc/player-flags"
chmod 0755 "${TARGET_DIR}/etc/player-flags"

# Keep udev coldplug from holding the foreground init sequence for 30 seconds.
# Events continue to be processed asynchronously by udevd after rcS proceeds.
UDEVD_INIT="${TARGET_DIR}/etc/init.d/S10udevd"
if [ -f "$UDEVD_INIT" ]; then
    sed -i 's/^SETTLE_TIMEOUT=30$/SETTLE_TIMEOUT=8/' "$UDEVD_INIT"
    grep -q '^SETTLE_TIMEOUT=8$' "$UDEVD_INIT"
fi

# rcS is replaced by the instrumented board startup sequence from the overlay.
# Git checkouts may not preserve its executable bit, so enforce it here.
RC_S="${TARGET_DIR}/etc/init.d/rcS"
if [ -f "$RC_S" ]; then
    chmod 0755 "$RC_S"
fi
