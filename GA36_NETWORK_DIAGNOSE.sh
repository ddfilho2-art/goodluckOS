#!/bin/sh
# GA36 network/USB read-only diagnostic
# Writes a report only; does not change USB modes, network settings, modules or firmware.
# Usage: sh GA36_NETWORK_DIAGNOSE.sh [output-file]
OUT="${1:-/home/player/GA36_NETWORK_DIAGNOSE.txt}"
umask 022

if ! ( : > "$OUT" ) 2>/dev/null; then
    OUT="/tmp/GA36_NETWORK_DIAGNOSE.txt"
    : > "$OUT" || { echo "Cannot create diagnostic report." >&2; exit 1; }
fi

section() {
    printf '\n\n===== %s =====\n' "$1"
}
run() {
    printf '\n$'
    printf ' %s' "$@"
    printf '\n'
    "$@" 2>&1 || true
}

{
    echo "GA36 NETWORK DIAGNOSTIC"
    echo "Generated: $(date 2>/dev/null || echo unknown)"
    echo "Report: $OUT"
    echo "READ-ONLY: no settings, USB mode, modules or network configuration were changed."

    section "SYSTEM"
    run uname -a
    run cat /etc/os-release
    echo "CPU info (hardware serial fields omitted):"
    sed '/^[Ss]erial[[:space:]]*:/d' /proc/cpuinfo 2>/dev/null || true
    if [ -r /proc/device-tree/model ]; then
        echo "Device-tree model:"
        tr '\000' '\n' < /proc/device-tree/model
    fi
    if [ -r /proc/device-tree/compatible ]; then
        echo "Device-tree compatible:"
        tr '\000' '\n' < /proc/device-tree/compatible
    fi
    echo "Kernel command line:"
    cat /proc/cmdline 2>/dev/null || true

    section "USB ROLE AND CONTROLLERS"
    for p in /sys/class/udc/*; do
        [ -e "$p" ] || continue
        echo "UDC: $p"
        for f in state current_speed maximum_speed; do
            [ -r "$p/$f" ] && { printf '%s: ' "$f"; cat "$p/$f"; }
        done
    done
    echo "USB devices:"
    for p in /sys/bus/usb/devices/*; do
        [ -e "$p" ] || continue
        echo "-- $p"
        for f in idVendor idProduct manufacturer product speed; do
            [ -r "$p/$f" ] && { printf '%s: ' "$f"; cat "$p/$f"; }
        done
        [ -L "$p/driver" ] && readlink "$p/driver"
    done
    echo "USB platform devices:"
    for p in /sys/bus/platform/devices/*usb* /sys/bus/platform/devices/*otg* /sys/bus/platform/devices/*musb*; do
        [ -e "$p" ] && echo "$p"
    done
    echo "USB power/role indicators:"
    for p in /sys/class/power_supply/*usb*/online /sys/class/usb_role/*/role /sys/kernel/debug/usb/*; do
        [ -r "$p" ] && { printf '%s: ' "$p"; cat "$p" 2>/dev/null; }
    done
    if command -v lsusb >/dev/null 2>&1; then run lsusb; run lsusb -t; fi

    section "USB GADGET MODE"
    if [ -r /etc/player-flags/usb-mode ]; then
        printf 'Saved USB mode: '
        cat /etc/player-flags/usb-mode
    else
        echo "No saved /etc/player-flags/usb-mode file."
    fi
    for p in /tmp/usb-gadget.log /tmp/umtprd.log; do
        [ -r "$p" ] && { echo "--- $p"; tail -n 120 "$p"; }
    done
    for p in /sys/kernel/config/usb_gadget/*; do
        [ -d "$p" ] || continue
        echo "Gadget: $p"
        [ -r "$p/UDC" ] && { printf 'UDC binding: '; cat "$p/UDC"; }
        for f in "$p/configs/c.1"/*; do [ -L "$f" ] && echo "Function: $f"; done
    done

    section "NETWORK INTERFACES AND ROUTING"
    if command -v ip >/dev/null 2>&1; then
        run ip -brief link
        run ip -brief address
        run ip route show
        run ip rule show
    else
        echo "ip command not installed."
    fi
    echo "Network interfaces in sysfs:"
    for p in /sys/class/net/*; do
        [ -e "$p" ] || continue
        echo "-- ${p##*/}"
        [ -r "$p/operstate" ] && { printf 'operstate: '; cat "$p/operstate"; }
        [ -r "$p/type" ] && { printf 'type: '; cat "$p/type"; }
        [ -r "$p/carrier" ] && { printf 'carrier: '; cat "$p/carrier"; }
        [ -L "$p/device/driver" ] && { printf 'driver: '; readlink "$p/device/driver"; }
    done
    if command -v iw >/dev/null 2>&1; then run iw dev; else echo "iw command not installed."; fi
    if command -v rfkill >/dev/null 2>&1; then run rfkill list; else echo "rfkill command not installed."; fi

    section "LOADED MODULES AND WIFI FIRMWARE"
    if command -v lsmod >/dev/null 2>&1; then
        lsmod 2>&1 | grep -Ei 'usb|musb|sunxi|cfg80211|mac80211|wlan|wifi|rtl|88|mt76|ath|brcm' || true
    else
        echo "lsmod command not installed."
    fi
    echo "Relevant module directories:"
    for p in /lib/modules/"$(uname -r)" /lib/firmware; do
        [ -d "$p" ] && ls -ld "$p"
    done
    if [ -d "/lib/modules/$(uname -r)" ]; then
        find "/lib/modules/$(uname -r)" -type f 2>/dev/null | grep -Ei '/(cfg80211|mac80211|rtl|88|mt76|ath|brcm|usbnet|cdc_ncm|g_ether|libcomposite)' | head -n 160 || true
    fi

    section "NETWORK SERVICES"
    for c in wpa_supplicant wpa_cli udhcpc udhcpd dropbear hostapd; do
        if command -v "$c" >/dev/null 2>&1; then
            printf '%s: ' "$c"
            command -v "$c"
        else
            echo "$c: not found"
        fi
    done
    for p in /run/udhcpc.usb0.pid /run/udhcpd.pid /run/dropbear.pid; do
        [ -r "$p" ] && { printf '%s: ' "$p"; cat "$p"; }
    done

    section "KERNEL USB/WIFI MESSAGES"
    if command -v dmesg >/dev/null 2>&1; then
        dmesg 2>&1 | grep -Ei 'usb|musb|otg|vbus|phy|wlan|wifi|firmware|cfg80211|rtl|mt76|ath|brcm|ncm|rndis|gadget' | tail -n 260 || true
    fi

    section "KERNEL CONFIG AVAILABILITY"
    if [ -r /proc/config.gz ] && command -v zcat >/dev/null 2>&1; then
        zcat /proc/config.gz 2>/dev/null | grep -E 'CONFIG_(USB|WLAN|CFG80211|MAC80211|RTL|MT76|ATH9K|BRCM)' | head -n 240 || true
    else
        echo "/proc/config.gz not available."
    fi

    section "END"
    echo "Report completed. No network names, passwords or Wi-Fi scan results were collected."
} >> "$OUT" 2>&1

chmod 644 "$OUT" 2>/dev/null || true
echo "Diagnostic report created: $OUT"
