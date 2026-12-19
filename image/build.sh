#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
VARIANT="${1:-a33_panel1}"
[[ "$VARIANT" == "a33_panel1" ]] || { echo "ERROR: only GA36-MB A33 Gecko / Panel 1 is supported by this image target." >&2; exit 2; }
mkdir -p staging out
required=(
  "staging/goodluck_base_${VARIANT}.img"
  "staging/stock_sdcard.img"
  "../kernel/out/android_boot_${VARIANT}.img"
  "../kernel/out/dtb/ga36mb-${VARIANT}.dtb"
  "../rootfs/out/images/rootfs.tar"
  "../home/out/home.tar"
)
for f in "${required[@]}"; do [[ -s "$f" ]] || { echo "ERROR: required input missing: $f" >&2; exit 1; }; done
cp "../kernel/out/android_boot_${VARIANT}.img" staging/
cp ../rootfs/out/images/rootfs.tar staging/rootfs.tar
cp ../home/out/home.tar staging/home.tar
python3 verify-stock-dump.py staging/stock_sdcard.img
if command -v docker >/dev/null 2>&1; then
  docker buildx build --build-arg "VARIANT=$VARIANT" --output type=local,dest=./out -f Dockerfile .
elif command -v podman >/dev/null 2>&1; then
  podman build --build-arg "VARIANT=$VARIANT" -o ./out -f Dockerfile .
else
  echo "ERROR: Docker Buildx or Podman is required." >&2; exit 1
fi
IMAGE=out/goodluckos_ga36mb_a33_gecko_panel1.img
python3 validate-image.py --image "$IMAGE" --base "staging/goodluck_base_${VARIANT}.img" \
  --stock staging/stock_sdcard.img --kernel "staging/android_boot_${VARIANT}.img"
sha256sum "$IMAGE" > "$IMAGE.sha256"
echo "[+] Full raw image created and statically verified: $IMAGE"
