#!/bin/sh
# Read-only snapshot for investigating the Lima CMA loss on GA36-MB.
# It never binds/unbinds drivers, loads modules, clears caches, or changes sysfs.
# Run as root for a complete /proc fd and dmesg view:
#   sh diagnostics/cma-lima-snapshot.sh clean-boot
#   sh diagnostics/cma-lima-snapshot.sh after-lima-session
#   sh diagnostics/cma-lima-snapshot.sh after-mali-return
#   sh diagnostics/cma-lima-snapshot.sh after-10-cycles
set -eu

LABEL=${1:-snapshot}
OUT_DIR=${2:-/home/player/cma-lima-diagnostics}

case "$LABEL" in
  *[!A-Za-z0-9._-]*)
    echo "Use only letters, numbers, dot, underscore or hyphen in the label." >&2
    exit 2
    ;;
esac

mkdir -p "$OUT_DIR"
STAMP=$(date +%Y%m%d-%H%M%S)
OUT="$OUT_DIR/${STAMP}-${LABEL}.txt"

{
  echo "LIMA / CMA DIAGNOSTIC SNAPSHOT"
  echo "label=$LABEL"
  echo "timestamp=$(date -Iseconds 2>/dev/null || date)"
  echo "uid=$(id)"
  echo

  echo "===== KERNEL / OS ====="
  uname -a
  if [ -r /etc/os-release ]; then cat /etc/os-release; fi
  echo

  echo "===== CMA SUMMARY ====="
  if [ -r /proc/meminfo ]; then
    grep -E '^(MemTotal|MemFree|MemAvailable|CmaTotal|CmaFree):' /proc/meminfo || true
  fi
  echo

  echo "===== CMA PAGE BLOCKS ====="
  if [ -r /proc/pagetypeinfo ]; then
    grep -n -A4 -B2 'CMA' /proc/pagetypeinfo || true
  else
    echo "/proc/pagetypeinfo unavailable"
  fi
  echo

  echo "===== BUDDY INFO ====="
  if [ -r /proc/buddyinfo ]; then cat /proc/buddyinfo; else echo unavailable; fi
  echo

  echo "===== GPU DRIVER BINDING ====="
  for p in \
    /sys/bus/platform/devices/1c40000.gpu/driver \
    /sys/bus/platform/drivers/lima/1c40000.gpu \
    /sys/bus/platform/drivers/mali/1c40000.gpu
  do
    if [ -e "$p" ] || [ -L "$p" ]; then
      printf '%s -> ' "$p"
      readlink "$p" 2>/dev/null || ls -ld "$p"
    else
      echo "$p : absent"
    fi
  done
  echo

  echo "===== GPU MODULES ====="
  for m in lima mali glos_fbfix; do
    if [ -d "/sys/module/$m" ]; then
      echo "$m: loaded"
      if [ -r "/sys/module/$m/refcnt" ]; then
        printf 'refcnt='; cat "/sys/module/$m/refcnt"
      fi
    else
      echo "$m: not loaded as a module (Lima may be built into the kernel)"
    fi
  done
  grep -E '^(lima|mali|glos_fbfix) ' /proc/modules 2>/dev/null || true
  echo

  echo "===== DRM NODES ====="
  if [ -d /dev/dri ]; then ls -l /dev/dri; else echo "/dev/dri absent"; fi
  echo

  echo "===== PROCESSES HOLDING GPU DEVICE FDS ====="
  FOUND=0
  for proc in /proc/[0-9]*; do
    [ -d "$proc/fd" ] || continue
    PID=${proc#/proc/}
    for fd in "$proc"/fd/*; do
      [ -e "$fd" ] || [ -L "$fd" ] || continue
      TARGET=$(readlink "$fd" 2>/dev/null || true)
      case "$TARGET" in
        /dev/dri/*|/dev/mali*|/dev/dri/*\ (deleted))
          if [ "$FOUND" -eq 0 ]; then FOUND=1; fi
          COMM=$(cat "$proc/comm" 2>/dev/null || echo "?")
          CMD=$(tr '\000' ' ' < "$proc/cmdline" 2>/dev/null || true)
          echo "pid=$PID comm=$COMM fd=${fd##*/} target=$TARGET"
          echo "  cmdline=$CMD"
          ;;
      esac
    done
  done
  [ "$FOUND" -eq 1 ] || echo "No matching open GPU device descriptors found (or /proc access is restricted)."
  echo

  echo "===== DMA-BUF DEBUG INFO ====="
  if [ -r /sys/kernel/debug/dma_buf/bufinfo ]; then
    cat /sys/kernel/debug/dma_buf/bufinfo
  else
    echo "debugfs dma_buf/bufinfo unavailable"
  fi
  echo

  echo "===== LIMA TRACE SYMBOL AVAILABILITY ====="
  for f in \
    /sys/kernel/tracing/available_filter_functions \
    /sys/kernel/debug/tracing/available_filter_functions
  do
    if [ -r "$f" ]; then
      grep -E 'lima_vm_(create|release)|lima_pdev_(probe|remove)|dma_alloc_attrs|dma_free_attrs' "$f" || true
      break
    fi
  done
  if [ -r /proc/kallsyms ]; then
    grep -E 'lima_vm_(create|release)|lima_pdev_(probe|remove)' /proc/kallsyms || true
  fi
  echo

  echo "===== LIMA VM LIFETIME TRACE ====="
  dmesg 2>&1 | grep "lima-vm-debug" || true
  echo

  echo "===== RECENT KERNEL LOG ====="
  dmesg 2>&1 | tail -n 120 || true
  echo
  echo "===== END ====="
} > "$OUT" 2>&1

echo "Snapshot saved: $OUT"
echo "This script made no driver or kernel changes."
