#!/bin/sh
# USB Wi-Fi client for GA36. The OTG port must be in host mode.
# Credentials live on HOME and are copied to a private rootfs file at runtime.
CONFIG_SOURCE=/home/player/wifi/wpa_supplicant.conf
CONFIG_RUNTIME=/etc/ga36-wpa_supplicant.conf
WPA_PID=/run/ga36-wpa_supplicant.pid
DHCP_PID=/run/ga36-wifi-udhcpc.pid
LOG=/tmp/ga36-wifi-client.log

wifi_interface() {
    command -v iw >/dev/null 2>&1 || return 0
    iw dev 2>/dev/null | awk '$1 == "Interface" { print $2; exit }'
}

stop_wifi() {
    for pidfile in "$DHCP_PID" "$WPA_PID"; do
        [ -s "$pidfile" ] || continue
        pid=$(cat "$pidfile" 2>/dev/null)
        case "$pid" in
            ''|*[!0-9]*) ;;
            *) kill "$pid" 2>/dev/null
               i=0
               while kill -0 "$pid" 2>/dev/null && [ "$i" -lt 20 ]; do
                   sleep 0.1
                   i=$((i + 1))
               done ;;
        esac
        rm -f "$pidfile"
    done

    iface=$(wifi_interface)
    if [ -n "$iface" ]; then
        while ip route del default dev "$iface" 2>/dev/null; do :; done
        ip addr flush dev "$iface" 2>/dev/null
        ip link set "$iface" down 2>/dev/null
    fi
    rm -f "$CONFIG_RUNTIME"
}

start_wifi() {
    mode=$(cat /etc/player-flags/usb-mode 2>/dev/null)
    [ "$mode" = "wifi" ] || {
        echo "USB mode is not wifi; skipping Wi-Fi client."
        return 0
    }

    if [ ! -s "$CONFIG_SOURCE" ]; then
        echo "Wi-Fi configuration not found: $CONFIG_SOURCE"
        echo "Create it from the example in HOME/wifi."
        return 0
    fi

    command -v iw >/dev/null 2>&1 || { echo "iw is not installed."; return 1; }
    command -v wpa_supplicant >/dev/null 2>&1 || { echo "wpa_supplicant is not installed."; return 1; }
    command -v udhcpc >/dev/null 2>&1 || { echo "udhcpc is not installed."; return 1; }

    stop_wifi
    umask 077
    cp "$CONFIG_SOURCE" "$CONFIG_RUNTIME" || return 1
    chmod 600 "$CONFIG_RUNTIME"
    mkdir -p /var/run/wpa_supplicant
    chmod 755 /var/run/wpa_supplicant

    iface=""
    i=0
    while [ "$i" -lt 20 ]; do
        iface=$(wifi_interface)
        [ -n "$iface" ] && break
        sleep 1
        i=$((i + 1))
    done
    if [ -z "$iface" ]; then
        echo "No wireless interface found. Check OTG host mode and adapter compatibility."
        rm -f "$CONFIG_RUNTIME"
        return 1
    fi

    echo "Starting Wi-Fi on $iface"
    ip link set "$iface" up || return 1
    if ! wpa_supplicant -B -P "$WPA_PID" -i "$iface" -c "$CONFIG_RUNTIME" >>"$LOG" 2>&1; then
        echo "wpa_supplicant failed; see $LOG"
        rm -f "$CONFIG_RUNTIME"
        return 1
    fi

    sleep 2
    udhcpc -b -i "$iface" -p "$DHCP_PID" -t 10 -T 3 -A 60 >>"$LOG" 2>&1
    echo "Wi-Fi client started on $iface; DHCP will assign an address."
}

case "$1" in
    start) start_wifi ;;
    stop) stop_wifi ;;
    restart) stop_wifi; start_wifi ;;
    *) echo "Usage: $0 {start|stop|restart}" >&2; exit 2 ;;
esac
