#!/bin/sh
# Read-only GA36-MB diagnostic collector.
# Run as root; writes a shareable report to /home/player/GA36-diagnostics.txt.
OUT=/home/player/GA36-diagnostics.txt
umask 022
exec > "$OUT" 2>&1

section() {
    printf '\n\n========== %s ==========\n' "$1"
}

show_file() {
    label=$1
    file=$2
    printf '\n-- %s --\n' "$label"
    if [ -r "$file" ]; then
        cat "$file"
    else
        echo "(not available: $file)"
    fi
}

echo "GA36-MB / goodluckOS diagnostics"
echo "Generated: $(date 2>/dev/null || echo unknown)"
echo "This report avoids SD-card CID/serial numbers and user files."

section "OS AND KERNEL"
show_file "os-release" /etc/os-release
uname -a
show_file "kernel command line" /proc/cmdline
echo
echo "Device-tree model:"
for f in /proc/device-tree/model /sys/firmware/devicetree/base/model; do
    if [ -r "$f" ]; then
        tr '\000' '\n' < "$f"
        break
    fi
done
echo
echo "CPU identity:"
grep -E '^(processor|model name|BogoMIPS|Features|Hardware|Revision)[[:space:]]*:' /proc/cpuinfo 2>/dev/null

section "DEVICE TREE RAM DECLARATION"
for f in /proc/device-tree/memory/reg /proc/device-tree/memory@40000000/reg /sys/firmware/devicetree/base/memory@40000000/reg; do
    if [ -r "$f" ]; then
        echo "$f (raw big-endian cells):"
        od -An -tx1 "$f" 2>/dev/null
        break
    fi
done

section "CPU FREQUENCY AND GOVERNOR"
for d in /sys/devices/system/cpu/cpufreq/policy* /sys/devices/system/cpu/cpu0/cpufreq; do
    [ -d "$d" ] || continue
    echo "-- $d --"
    for n in scaling_driver scaling_governor scaling_cur_freq scaling_min_freq scaling_max_freq cpuinfo_min_freq cpuinfo_max_freq affected_cpus related_cpus; do
        [ -r "$d/$n" ] && printf '%s: %s\n' "$n" "$(cat "$d/$n")"
    done
done

section "MEMORY AND SWAP"
grep -E '^(MemTotal|MemFree|MemAvailable|Buffers|Cached|SwapTotal|SwapFree|CmaTotal|CmaFree):' /proc/meminfo 2>/dev/null
echo
cat /proc/swaps 2>/dev/null || echo "(no /proc/swaps)"
for f in /sys/block/zram0/disksize /sys/block/zram0/comp_algorithm /sys/block/zram0/mm_stat /sys/block/zram0/bd_stat; do
    show_file "$f" "$f"
done

section "GPU AND DRM"
for d in /sys/class/drm/card[0-9]*; do
    [ -e "$d" ] || continue
    echo "-- $d --"
    readlink -f "$d/device/driver" 2>/dev/null
    [ -r "$d/device/uevent" ] && cat "$d/device/uevent"
done
for f in /sys/kernel/debug/dri/0/name /sys/kernel/debug/dri/0/clients; do
    show_file "$f" "$f"
done
echo
echo "Graphics-related kernel messages:"
dmesg 2>/dev/null | grep -Ei 'lima|mali|drm|gpu|panfrost|mesa' | tail -n 80

section "AUDIO"
show_file "ALSA cards" /proc/asound/cards
show_file "ALSA devices" /proc/asound/devices
if command -v aplay >/dev/null 2>&1; then
    aplay -l 2>&1
else
    echo "aplay not installed"
fi
if command -v amixer >/dev/null 2>&1; then
    amixer -c GA36mbAudio scontents 2>&1 | head -n 100
fi

section "BATTERY, USB POWER AND THERMAL SENSORS"
for d in /sys/class/power_supply/*; do
    [ -d "$d" ] || continue
    echo "-- $(basename "$d") --"
    for n in type status online capacity voltage_now current_now power_now temp charge_counter charge_full charge_full_design; do
        [ -r "$d/$n" ] && printf '%s: %s\n' "$n" "$(cat "$d/$n")"
    done
done
for d in /sys/class/thermal/thermal_zone*; do
    [ -d "$d" ] || continue
    echo "-- $(basename "$d") --"
    [ -r "$d/type" ] && printf 'type: %s\n' "$(cat "$d/type")"
    [ -r "$d/temp" ] && printf 'temp: %s\n' "$(cat "$d/temp")"
done

section "USB GADGET / MTP / NETWORK"
if [ -x /usr/local/bin/usb-mode.sh ]; then
    /usr/local/bin/usb-mode.sh get 2>&1
elif [ -r /etc/player-flags/usb-mode ]; then
    cat /etc/player-flags/usb-mode
else
    echo "USB mode file/helper unavailable"
fi
echo
echo "Platform USB controller devices and bound drivers:"
for d in /sys/bus/platform/devices/*usb* /sys/bus/platform/devices/*musb*; do
    [ -e "$d" ] || continue
    echo "-- $d --"
    readlink -f "$d/driver" 2>/dev/null
    [ -r "$d/uevent" ] && cat "$d/uevent"
done
echo
echo "USB role-switch state:"
for f in /sys/class/usb_role/*/role; do
    [ -r "$f" ] && printf '%s: %s\n' "$f" "$(cat "$f")"
done
show_file "debugfs USB device/controller view" /sys/kernel/debug/usb/devices

for d in /sys/class/udc/*; do
    [ -e "$d" ] || continue
    echo "-- $(basename "$d") --"
    for n in state current_speed maximum_speed function; do
        [ -r "$d/$n" ] && printf '%s: %s\n' "$n" "$(cat "$d/$n")"
    done
done
echo
if [ -d /sys/kernel/config/usb_gadget/g1 ]; then
    echo "Bound UDC: $(cat /sys/kernel/config/usb_gadget/g1/UDC 2>/dev/null)"
    echo "Configured functions:"
    ls -l /sys/kernel/config/usb_gadget/g1/configs/c.1/ 2>&1
else
    echo "ConfigFS gadget g1 not present"
fi
echo
if command -v ip >/dev/null 2>&1; then
    ip -details link show usb0 2>&1
    ip -4 address show usb0 2>&1
    ip route show 2>&1
else
    echo "ip command unavailable"
fi
echo
for f in /tmp/usb-gadget.log /tmp/umtprd.log; do
    show_file "$f" "$f"
done
echo
echo "USB-related processes:"
ps 2>/dev/null | grep -E '[u]mtp|[u]dhcpd|[u]dhcpc|[d]ropbear|[u]sb'
echo
echo "USB-related kernel messages:"
dmesg 2>/dev/null | grep -Ei 'musb|usb|mtp|functionfs|gadget|ncm|udc|axp20x-usb|phy' | tail -n 160

section "STORAGE"
if command -v lsblk >/dev/null 2>&1; then
    lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT 2>&1
fi
df -h 2>&1
echo
show_file "MMC card identity (non-serial fields only)" /sys/block/mmcblk0/device/name
show_file "MMC card type" /sys/block/mmcblk0/device/type

section "END"
echo "Report saved to: $OUT"
chmod 0644 "$OUT"
