#!/usr/bin/env bash
# Restores the exact pre-install rootfs and reserved boot area from the
# backup created by install-ga36-panel2.sh. HOME overlay conflicts are restored.
set -Eeuo pipefail

PKG_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
BOOT_OFFSET=172032
BOOT_END=262144
BOOT_SECTORS=$((BOOT_END - BOOT_OFFSET))
BOOT_BYTES=$((BOOT_SECTORS * 512))
MIN_DISK_BYTES=200000000000

fail() { echo "ERRO: $*" >&2; exit 1; }
[[ "$EUID" -eq 0 ]] || fail "Execute com sudo/root."
[[ "$#" -eq 1 ]] || fail "Uso: sudo bash rollback-ga36-panel2.sh /dev/sdX (disco inteiro)."

for cmd in lsblk blkid blockdev mount umount mountpoint dd sync readlink tr basename cat awk sed env grep stat; do command -v "$cmd" >/dev/null 2>&1 || fail "Comando ausente: $cmd"; done
[[ -s "$PKG_DIR/last-backup-path.txt" ]] || fail "Não encontrei last-backup-path.txt. Não há backup registrado."
BACKUP_DIR="$(cat "$PKG_DIR/last-backup-path.txt")"
[[ -d "$BACKUP_DIR" ]] || fail "Pasta de backup não encontrada: $BACKUP_DIR"

DISK="$(readlink -f -- "$1")"
[[ -b "$DISK" ]] || fail "Destino não é dispositivo de bloco."
[[ "$(lsblk -dn -o TYPE "$DISK" | tr -d '[:space:]')" == "disk" ]] || fail "Informe o disco inteiro."
(( $(blockdev --getsize64 "$DISK") >= MIN_DISK_BYTES )) || fail "O destino não corresponde ao microSD experimental de 256 GB."

ROOT_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="1"{print $1; exit}')"
HOME_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="2"{print $1; exit}')"
[[ -b "$ROOT_PART" && -b "$HOME_PART" ]] || fail "Partições linux/HOME não encontradas."
[[ "$(blkid -o value -s TYPE "$ROOT_PART")" == "ext4" && "$(blkid -o value -s LABEL "$ROOT_PART")" == "linux" ]] || fail "Partição 1 não corresponde a linux/ext4."
[[ "$(blkid -o value -s TYPE "$HOME_PART")" == "vfat" && "$(blkid -o value -s LABEL "$HOME_PART")" == "HOME" ]] || fail "Partição 2 não corresponde a HOME/VFAT."
[[ "$(cat "/sys/class/block/$(basename "$ROOT_PART")/start")" -eq 262144 ]] || fail "Posição da partição linux inesperada."
[[ "$(cat "/sys/class/block/$(basename "$HOME_PART")/start")" -eq 1048576 ]] || fail "Posição da partição HOME inesperada."
[[ "$(stat -c '%s' "$BACKUP_DIR/linux-before.img")" -eq "$(blockdev --getsize64 "$ROOT_PART")" ]] || fail "Backup rootfs tem tamanho diferente da partição atual."
[[ "$(stat -c '%s' "$BACKUP_DIR/boot-region-before.img")" -eq "$BOOT_BYTES" ]] || fail "Backup da área de boot está incompleto."

WORK="$(mktemp -d /tmp/ga36-panel2-rollback.XXXXXX)"
cleanup() {
  mountpoint -q "$WORK/home" 2>/dev/null && umount "$WORK/home" || true
  rm -rf "$WORK"
}
trap cleanup EXIT
mkdir -p "$WORK/home"

while IFS= read -r mp; do
  [[ -z "$mp" ]] && continue
  umount "$mp" || fail "Não consegui desmontar $mp."
done < <(lsblk -nrpo MOUNTPOINT "$DISK" | sed '/^[[:space:]]*$/d')

echo
echo "Será restaurado o backup anterior em:"
echo "$DISK"
echo "$BACKUP_DIR"
echo "A tabela de partições não será modificada."
if [[ "$(env | grep -c '^GA36_AUTOMATED_TEST=1$' || true)" -ne 1 ]]; then
  read -r -p "Para continuar, digite exatamente RESTORE-GA36-BACKUP: " CONFIRM
  [[ "$CONFIRM" == "RESTORE-GA36-BACKUP" ]] || fail "Confirmação incorreta."
fi

if [[ -s "$BACKUP_DIR/home-overlay-before.tar" ]]; then
  mount -t vfat "$HOME_PART" "$WORK/home"
  tar -xf "$BACKUP_DIR/home-overlay-before.tar" -C "$WORK/home"
  umount "$WORK/home"
fi

dd if="$BACKUP_DIR/linux-before.img" of="$ROOT_PART" bs=4M conv=fsync status=progress
dd if="$BACKUP_DIR/boot-region-before.img" of="$DISK" bs=512 seek="$BOOT_OFFSET" conv=notrunc,fsync status=progress
sync
blockdev --flushbufs "$DISK"

echo
echo "RESTAURO CONCLUÍDO."
echo "O rootfs e a área de boot voltaram ao estado anterior à instalação."
echo "A tabela de partições e os demais arquivos da HOME foram preservados."
