# syntax=docker/dockerfile:1
FROM debian:bookworm-slim AS image_builder
ENV LIBGUESTFS_BACKEND=direct
RUN apt-get update && apt-get install -y --no-install-recommends \
    parted libguestfs-tools qemu-system-x86 linux-image-amd64 \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /workspace
ARG VARIANT=a33_panel1
COPY "staging/goodluck_base_${VARIANT}.img" ./goodluck_base.img
COPY staging/stock_sdcard.img ./stock_sdcard.img
COPY "staging/android_boot_${VARIANT}.img" ./android_boot.img
COPY staging/rootfs.tar ./rootfs.tar
COPY staging/home.tar ./home.tar

RUN set -eux; \
    cp goodluck_base.img goodluckos_ga36mb_a33_gecko_panel1.img; \
    test "$(stat -c %s stock_sdcard.img)" -eq 134217728; \
    test "$(dd if=android_boot.img bs=1 count=8 status=none)" = "ANDROID!"; \
    kernel_bytes="$(stat -c %s android_boot.img)"; \
    test "$kernel_bytes" -lt $(((262144 - 172032) * 512)); \
    dd if=stock_sdcard.img of=goodluckos_ga36mb_a33_gecko_panel1.img bs=512 skip=1 seek=1 count=172031 conv=notrunc status=progress; \
    dd if=android_boot.img of=goodluckos_ga36mb_a33_gecko_panel1.img bs=512 seek=172032 conv=notrunc status=progress; \
    sync

# Keep sector 0 and the base partition table; format/populate only linux and HOME.
RUN guestfish --rw -a goodluckos_ga36mb_a33_gecko_panel1.img <<'EOF'
run
list-partitions
mkfs-opts ext4 /dev/sda1 label:linux
mount /dev/sda1 /
tar-in rootfs.tar /
df
umount /
mkfs-opts vfat /dev/sda2 label:HOME
mount /dev/sda2 /
tar-in home.tar /
df
umount /
EOF

# Verify the actual integrated payloads inside both filesystems, not only the
# tar inputs used to populate them.
RUN set -eux; \
    guestfish --ro -a goodluckos_ga36mb_a33_gecko_panel1.img -m /dev/sda1 is-file /usr/bin/ga36-control-center | grep -qx true; \
    guestfish --ro -a goodluckos_ga36mb_a33_gecko_panel1.img -m /dev/sda1 is-file /usr/bin/ga36-video-benchmark | grep -qx true; \
    guestfish --ro -a goodluckos_ga36mb_a33_gecko_panel1.img -m /dev/sda1 is-file /usr/bin/egl-gles-probe | grep -qx true; \
    guestfish --ro -a goodluckos_ga36mb_a33_gecko_panel1.img -m /dev/sda2 is-file /.local/share/applications/ga36-control-center.puppy | grep -qx true; \
    guestfish --ro -a goodluckos_ga36mb_a33_gecko_panel1.img -m /dev/sda2 is-file /.local/share/ga36-control-center/ga36-diagnostics-suite.sh | grep -qx true; \
    guestfish --ro -a goodluckos_ga36mb_a33_gecko_panel1.img -m /dev/sda2 is-file /.local/share/ga36-control-center/ga36-video-benchmark | grep -qx true; \
    guestfish --ro -a goodluckos_ga36mb_a33_gecko_panel1.img -m /dev/sda2 is-file /.local/share/ga36-control-center/media/ga36-test-480p30.mp4 | grep -qx true; \
    guestfish --ro -a goodluckos_ga36mb_a33_gecko_panel1.img -m /dev/sda2 is-file /.local/share/goodluckos/gpu-driver-profile.txt | grep -qx true; \
    guestfish --ro -a goodluckos_ga36mb_a33_gecko_panel1.img -m /dev/sda1 is-file /usr/local/sbin/goodluckos-set-gpu-driver | grep -qx true; \
    guestfish --ro -a goodluckos_ga36mb_a33_gecko_panel1.img -m /dev/sda1 is-file /etc/profile.d/gpu-driver.sh | grep -qx true

FROM scratch AS export
COPY --from=image_builder /workspace/goodluckos_ga36mb_a33_gecko_panel1.img /goodluckos_ga36mb_a33_gecko_panel1.img
