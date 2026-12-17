#!/bin/sh
# Removes only the isolated Mesa 26.2.8 userspace overlay.
set -eu
VERSION=26.2.8
PREFIX=/opt/goodluckos-gpu
DEST="$PREFIX/versions/$VERSION"
[ "$(id -u)" -eq 0 ] || { echo "Run as root: doas sh uninstall-mesa-overlay.sh" >&2; exit 1; }

if [ -f "$PREFIX/previous-version" ]; then
    PREVIOUS=$(cat "$PREFIX/previous-version")
    case "$PREVIOUS" in
        versions/*)
            if [ -d "$PREFIX/$PREVIOUS" ]; then
                ln -sfn "$PREVIOUS" "$PREFIX/current.new"
                mv -f "$PREFIX/current.new" "$PREFIX/current"
            else
                rm -f "$PREFIX/current"
            fi
            ;;
        *) rm -f "$PREFIX/current" ;;
    esac
    rm -f "$PREFIX/previous-version"
else
    case "$(readlink "$PREFIX/current" 2>/dev/null || true)" in
        "versions/$VERSION") rm -f "$PREFIX/current" ;;
    esac
fi
rm -rf "$DEST"
# Remove the installed copy of this helper so an empty overlay prefix can be
# removed completely. Unlinking a running script is safe on Linux.
rm -f "$PREFIX/uninstall-mesa-overlay.sh"
rmdir "$PREFIX/versions" 2>/dev/null || true
rmdir "$PREFIX" 2>/dev/null || true
echo "Mesa $VERSION overlay removed. Base GoodLuckOS graphics files were not changed."
