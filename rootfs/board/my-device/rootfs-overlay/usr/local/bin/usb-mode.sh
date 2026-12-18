#!/bin/sh
# usb-mode.sh get|mtp|network|ncm|ecm|rndis|wifi
# What the USB OTG port offers a PC, next to the serial console:
#   mtp      HOME over MTP (default)
#   ncm      USB Ethernet (CDC NCM; default network protocol)
#   ecm      USB Ethernet (CDC ECM; Linux hosts)
#   rndis    USB Ethernet (RNDIS; Windows compatibility)
#   wifi     OTG host mode for a USB Wi-Fi adapter
#   network  Backward-compatible alias for ncm
# MTP, USB Ethernet and USB Wi-Fi host mode are mutually exclusive.
# The mode is kept across reboots. Setting a mode restarts the USB gadget, also when it is
# the current one, so a failed switch can be retried.

MODE_FILE=/etc/player-flags/usb-mode

cur=$(cat "$MODE_FILE" 2>/dev/null)
case "$cur" in ncm|ecm|rndis|wifi) ;; network) cur=ncm ;; *) cur=mtp ;; esac

case "$1" in
    get)         echo "$cur"; exit 0 ;;
    mtp|ncm|ecm|rndis|wifi) new=$1 ;;
    network) new=ncm ;;
    *)           echo "usage: $0 get|mtp|network|ncm|ecm|rndis|wifi" >&2; exit 2 ;;
esac

echo "$new" > "$MODE_FILE"
# out of the cgroup of the app that called it, which appctl empties when the app ends: the daemons must stay
echo $$ > /sys/fs/cgroup/cgroup.procs 2>/dev/null
if [ -s /usr/local/bin/ga36-wifi-connect.sh ]; then
    /bin/sh /usr/local/bin/ga36-wifi-connect.sh stop
fi
/etc/init.d/S30usb-gadget restart
