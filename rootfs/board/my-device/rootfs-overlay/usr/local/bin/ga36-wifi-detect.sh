#!/bin/sh
# Read-only USB Wi-Fi inventory for GA36.
# Lists USB vendor/product IDs and bound drivers without scanning Wi-Fi networks
# or exposing saved credentials.
set -u

echo "GA36 USB / Wi-Fi adapter inventory"
echo "=================================="
echo "Kernel: $(uname -r 2>/dev/null || echo unknown)"
echo

if command -v lsusb >/dev/null 2>&1; then
    echo "[USB devices: lsusb]"
    lsusb
    echo
    echo "[USB topology and bound drivers: lsusb -t]"
    lsusb -t 2>&1 || true
else
    echo "lsusb is not installed. Showing raw USB IDs from sysfs:"
    for dev in /sys/bus/usb/devices/*; do
        [ -r "$dev/idVendor" ] || continue
        vendor=$(cat "$dev/idVendor" 2>/dev/null)
        product=$(cat "$dev/idProduct" 2>/dev/null)
        printf '%s  %s:%s\n' "${dev##*/}" "$vendor" "$product"
    done
fi

echo
echo "[USB interface drivers]"
for iface in /sys/bus/usb/devices/*:*; do
    [ -e "$iface" ] || continue
    driver="unbound"
    [ -L "$iface/driver" ] && driver=$(basename "$(readlink "$iface/driver")")
    printf '%s  driver=%s\n' "${iface##*/}" "$driver"
done

echo
echo "[Wireless interfaces]"
if command -v iw >/dev/null 2>&1; then
    iw dev 2>&1 || true
else
    echo "iw is not installed."
fi

echo
echo "[Network interfaces]"
if command -v ip >/dev/null 2>&1; then
    ip -brief link 2>&1 || true
    ip -brief address 2>&1 || true
else
    echo "ip command is not installed."
fi

echo
echo "No Wi-Fi scan performed. No SSIDs, passwords or saved credentials were read."
