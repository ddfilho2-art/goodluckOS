#!/bin/sh
# Global GPU profile for applications launched through GoodLuckOS appd.
# appd starts the launcher and applications through login shells. Keep the
# graphical launcher on the known-good stock stack; apply experimental Mesa
# variables only to the app process explicitly wrapped by appctl.
[ "${GOODLUCKOS_APPLY_GPU_PROFILE:-0}" = "1" ] || return 0
# The setting lives on HOME so it can be recovered or edited from Windows.
PROFILE_FILE=/home/player/.local/share/goodluckos/gpu-driver-profile.txt
GPU_PROFILE=stock
if [ -r "$PROFILE_FILE" ]; then
    IFS= read -r GPU_PROFILE < "$PROFILE_FILE" || GPU_PROFILE=stock
fi
case "$GPU_PROFILE" in
    lima|softpipe)
        GPU_PREFIX=/opt/goodluckos-gpu/current/usr
        if [ -s "$GPU_PREFIX/lib/libgallium-26.2.8.so" ] &&
           [ -s "$GPU_PREFIX/lib/dri/libdril_dri.so" ] &&
           [ -e "$GPU_PREFIX/lib/dri/lima_dri.so" ] &&
           [ -e "$GPU_PREFIX/lib/dri/swrast_dri.so" ] &&
           [ -s "$GPU_PREFIX/lib/gbm/dri_gbm.so" ]; then
            export MESA_PREFIX="$GPU_PREFIX"
            export LD_LIBRARY_PATH="$GPU_PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
            export LIBGL_DRIVERS_PATH="$GPU_PREFIX/lib/dri"
            export GBM_BACKENDS_PATH="$GPU_PREFIX/lib/gbm"
            export GALLIUM_DRIVER="$GPU_PROFILE"
            unset MESA_LOADER_DRIVER_OVERRIDE
            if [ "$GPU_PROFILE" = softpipe ]; then export LIBGL_ALWAYS_SOFTWARE=true; else unset LIBGL_ALWAYS_SOFTWARE; fi
            export MESA_SHADER_CACHE_DIR="${HOME:-/home/player}/.cache/goodluckos-mesa-$GPU_PROFILE"
            export MESA_SHADER_CACHE_MAX_SIZE=32M
        else
            unset GALLIUM_DRIVER LIBGL_ALWAYS_SOFTWARE LIBGL_DRIVERS_PATH GBM_BACKENDS_PATH
            unset MESA_LOADER_DRIVER_OVERRIDE MESA_PREFIX MESA_SHADER_CACHE_DIR MESA_SHADER_CACHE_MAX_SIZE
        fi
        ;;
    stock|*)
        unset GALLIUM_DRIVER LIBGL_ALWAYS_SOFTWARE LIBGL_DRIVERS_PATH GBM_BACKENDS_PATH
        unset MESA_LOADER_DRIVER_OVERRIDE MESA_PREFIX MESA_SHADER_CACHE_DIR MESA_SHADER_CACHE_MAX_SIZE
        ;;
esac
