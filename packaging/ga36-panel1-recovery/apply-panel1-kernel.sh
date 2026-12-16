#!/usr/bin/env bash
# Kernel-only updater for GA36-MB A33 Gecko / Panel 1.
# Rootfs, HOME, MBR and partition geometry are never written.
set -Eeuo pipefail
PKG_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
KERNEL_IMG="$PKG_DIR/android_boot_a33_panel1.img"
BOOT_OFFSET=172032
BOOT_END=262144
BOOT_SECTORS=$((BOOT_END - BOOT_OFFSET))
BOOT_BYTES=$((BOOT_SECTORS * 512))
ROOT_START=262144
HOME_START=1048576
MIN_DISK_BYTES=200000000000
MIN_ROOT_BYTES=$((350 * 1024 * 1024))
MIN_HOME_BYTES=$((480 * 1024 * 1024))
WORK=""
BACKUP_DIR=""
DISK=""
WRITE_STARTED=0
SUCCESS=0
IS_TEST="${GA36_AUTOMATED_TEST:-0}"
fail(){ echo "ERRO: $*" >&2; exit 1; }
need(){ command -v "$1" >/dev/null 2>&1 || fail "Comando ausente: $1"; }

on_exit(){
  local rc=$?
  trap - EXIT INT TERM
  set +e
  if [[ "$WRITE_STARTED" -eq 1 && "$SUCCESS" -ne 1 && -s "$BACKUP_DIR/boot-region-before.img" ]]; then
    echo "Falha durante a gravação. Restaurando o boot anterior..."
    dd if="$BACKUP_DIR/boot-region-before.img" of="$DISK" bs=512 seek="$BOOT_OFFSET" conv=notrunc,fsync status=progress
    sync; blockdev --flushbufs "$DISK"
    dd if="$DISK" of="$WORK/restore-check.img" bs=512 skip="$BOOT_OFFSET" count="$BOOT_SECTORS" status=none
    if cmp -s "$BACKUP_DIR/boot-region-before.img" "$WORK/restore-check.img"; then
      echo "Boot anterior restaurado e conferido."
    else
      echo "ATENÇÃO: não foi possível confirmar a restauração. Preserve $BACKUP_DIR" >&2
    fi
  fi
  [[ -z "$WORK" ]] || rm -rf "$WORK"
  exit "$rc"
}
trap on_exit EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

[[ "$EUID" -eq 0 ]] || fail "Execute com sudo/root."
[[ "$#" -eq 1 ]] || fail "Uso: sudo bash apply-panel1-kernel.sh /dev/sdX"
for c in lsblk blkid blockdev findmnt dd sha256sum stat sync awk sed readlink basename cat date cmp mktemp sfdisk head truncate; do need "$c"; done
[[ -s "$KERNEL_IMG" && -s "$PKG_DIR/SHA256SUMS.txt" ]] || fail "Imagem ou SHA256SUMS.txt ausente."
(cd "$PKG_DIR" && sha256sum -c SHA256SUMS.txt)
[[ "$(head -c 8 "$KERNEL_IMG")" == "ANDROID!" ]] || fail "Imagem não é Android boot."
KERNEL_BYTES="$(stat -c '%s' "$KERNEL_IMG")"
(( KERNEL_BYTES > 0 && KERNEL_BYTES <= BOOT_BYTES )) || fail "Imagem maior que a área reservada."
KERNEL_SHA="$(sha256sum "$KERNEL_IMG" | awk '{print $1}')"

DISK="$(readlink -f -- "$1")"
[[ -b "$DISK" ]] || fail "Informe um disco inteiro."
DISK_TYPE="$(lsblk -dn -o TYPE "$DISK")"
if [[ "$DISK_TYPE" != "disk" ]]; then
  [[ "$IS_TEST" == "1" && "$DISK_TYPE" == "loop" ]] || fail "Informe um disco físico inteiro."
fi
DISK_BYTES="$(blockdev --getsize64 "$DISK")"
(( DISK_BYTES >= MIN_DISK_BYTES )) || fail "Disco menor que 200 GB. Operação bloqueada."
[[ "$(blockdev --getro "$DISK")" == "0" ]] || fail "Disco em modo somente leitura."
ROOT_MM="$(findmnt -rn -o MAJ:MIN / 2>/dev/null || true)"
if [[ -n "$ROOT_MM" ]] && lsblk -rpn -o NAME,MAJ:MIN "$DISK" | awk -v x="$ROOT_MM" '$2==x{f=1} END{exit !f}'; then fail "Disco contém o sistema raiz deste computador."; fi
[[ "$(blkid -o value -s PTTYPE "$DISK" 2>/dev/null || true)" == "dos" ]] || fail "Tabela MBR/DOS não encontrada."
ROOT_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="1"{print $1;exit}')"
HOME_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="2"{print $1;exit}')"
[[ -b "$ROOT_PART" && -b "$HOME_PART" ]] || fail "Partições linux/HOME não encontradas."
[[ "$(lsblk -rpn -o NAME,TYPE "$DISK" | awk '$2=="part"{n++} END{print n+0}')" == "2" ]] || fail "Esperava exatamente duas partições."
[[ "$(blkid -o value -s TYPE "$ROOT_PART")" == "ext4" && "$(blkid -o value -s LABEL "$ROOT_PART")" == "linux" ]] || fail "Partição 1 não corresponde a linux/ext4."
[[ "$(blkid -o value -s TYPE "$HOME_PART")" == "vfat" && "$(blkid -o value -s LABEL "$HOME_PART")" == "HOME" ]] || fail "Partição 2 não corresponde a HOME/VFAT."
[[ "$(cat "/sys/class/block/$(basename "$ROOT_PART")/start")" -eq "$ROOT_START" ]] || fail "Início de linux inesperado."
[[ "$(cat "/sys/class/block/$(basename "$HOME_PART")/start")" -eq "$HOME_START" ]] || fail "Início de HOME inesperado."
(( $(blockdev --getsize64 "$ROOT_PART") >= MIN_ROOT_BYTES )) || fail "Partição linux menor que o layout aprovado."
(( $(blockdev --getsize64 "$HOME_PART") >= MIN_HOME_BYTES )) || fail "Partição HOME menor que o layout aprovado."
MOUNTED="$(lsblk -nrpo MOUNTPOINT "$DISK" | sed '/^[[:space:]]*$/d' || true)"
[[ -z "$MOUNTED" ]] || fail "Desmonte as partições antes: $MOUNTED"

WORK="$(mktemp -d /tmp/ga36-panel1-apply.XXXXXX)"
BACKUP_DIR="$(mktemp -d "$PKG_DIR/backup-before-panel1-$(date -u +%Y%m%dT%H%M%SZ).XXXXXX")"
echo "Salvando integralmente a área de boot atual no computador..."
dd if="$DISK" of="$BACKUP_DIR/boot-region-before.img" bs=512 skip="$BOOT_OFFSET" count="$BOOT_SECTORS" status=progress
sfdisk --dump "$DISK" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$BACKUP_DIR/partition-table-before.sfdisk"
cat > "$BACKUP_DIR/backup-manifest.txt" <<MANIFEST
format=ga36-panel1-kernel-only-backup-v1
disk_bytes=$DISK_BYTES
root_start=$ROOT_START
home_start=$HOME_START
boot_offset=$BOOT_OFFSET
boot_bytes=$BOOT_BYTES
previous_boot_sha256=$(sha256sum "$BACKUP_DIR/boot-region-before.img" | awk '{print $1}')
new_panel1_image_sha256=$KERNEL_SHA
MANIFEST
(cd "$BACKUP_DIR" && sha256sum boot-region-before.img partition-table-before.sfdisk backup-manifest.txt > SHA256SUMS.txt)
(cd "$BACKUP_DIR" && sha256sum -c SHA256SUMS.txt)

echo
echo "=== CONFIRME O DISCO ANTES DE AUTORIZAR ==="
lsblk -b -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS "$DISK"
echo "Disco: $DISK ($DISK_BYTES bytes)"
echo "Kernel: Linux 7.3.8 / Allwinner A33 / Panel 1"
echo "Imagem SHA-256: $KERNEL_SHA"
echo "Backup do boot Panel 2: $BACKUP_DIR"
echo "ROOTFS, HOME, MBR e partições NÃO serão alterados."
if [[ "$IS_TEST" == "1" ]]; then
  echo "Teste automatizado: confirmação dispensada."
else
  read -r -p "Digite exatamente INSTALL-GA36-A33-PANEL1: " CONFIRM
  [[ "$CONFIRM" == "INSTALL-GA36-A33-PANEL1" ]] || fail "Confirmação incorreta."
fi

WRITE_STARTED=1
dd if="$KERNEL_IMG" of="$DISK" bs=512 seek="$BOOT_OFFSET" conv=notrunc,fsync status=progress
sync; blockdev --flushbufs "$DISK"
dd if="$DISK" of="$WORK/panel1-readback.img" bs=512 skip="$BOOT_OFFSET" count="$(((KERNEL_BYTES + 511) / 512))" status=none
truncate -s "$KERNEL_BYTES" "$WORK/panel1-readback.img"
cmp -s "$KERNEL_IMG" "$WORK/panel1-readback.img" || fail "Read-back da imagem Panel 1 falhou."
sfdisk --dump "$DISK" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/table-after.sfdisk"
sfdisk --dump "$DISK" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/table-after2.sfdisk"
cmp -s "$BACKUP_DIR/partition-table-before.sfdisk" "$WORK/table-after.sfdisk" || fail "A tabela de partições mudou."
SUCCESS=1
WRITE_STARTED=0
echo
echo "PANEL 1 INSTALADO E CONFERIDO."
echo "Rootfs, HOME, MBR e geometria preservados."
echo "Backup do boot Panel 2: $BACKUP_DIR"
