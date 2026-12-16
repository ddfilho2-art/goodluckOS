#!/usr/bin/env bash
# Restore the complete reserved boot area saved before the Panel 1 update.
set -Eeuo pipefail
BOOT_OFFSET=172032
BOOT_END=262144
BOOT_SECTORS=$((BOOT_END - BOOT_OFFSET))
BOOT_BYTES=$((BOOT_SECTORS * 512))
IS_TEST="${GA36_AUTOMATED_TEST:-0}"
fail(){ echo "ERRO: $*" >&2; exit 1; }
need(){ command -v "$1" >/dev/null 2>&1 || fail "Comando ausente: $1"; }
[[ "$EUID" -eq 0 ]] || fail "Execute com sudo/root."
[[ "$#" -eq 2 ]] || fail "Uso: sudo bash restore-pre-panel1-kernel.sh /dev/sdX /caminho/backup-before-panel1-..."
for c in lsblk blockdev dd sha256sum sfdisk sed cmp awk stat readlink cat; do need "$c"; done
DISK="$(readlink -f -- "$1")"
BACKUP_DIR="$(readlink -f -- "$2")"
[[ -b "$DISK" ]] || fail "Informe um disco inteiro."
DISK_TYPE="$(lsblk -dn -o TYPE "$DISK")"
if [[ "$DISK_TYPE" != "disk" ]]; then
  [[ "$IS_TEST" == "1" && "$DISK_TYPE" == "loop" ]] || fail "Informe um disco físico inteiro."
fi
[[ -d "$BACKUP_DIR" && -f "$BACKUP_DIR/backup-manifest.txt" ]] || fail "Pasta de backup inválida."
(cd "$BACKUP_DIR" && sha256sum -c SHA256SUMS.txt)
[[ "$(awk -F= '$1=="format"{print $2}' "$BACKUP_DIR/backup-manifest.txt")" == "ga36-panel1-kernel-only-backup-v1" ]] || fail "Manifesto incompatível."
[[ "$(blockdev --getsize64 "$DISK")" == "$(awk -F= '$1=="disk_bytes"{print $2}' "$BACKUP_DIR/backup-manifest.txt")" ]] || fail "Capacidade não corresponde ao backup."
[[ "$(awk -F= '$1=="boot_offset"{print $2}' "$BACKUP_DIR/backup-manifest.txt")" == "$BOOT_OFFSET" ]] || fail "Offset incompatível."
[[ "$(awk -F= '$1=="boot_bytes"{print $2}' "$BACKUP_DIR/backup-manifest.txt")" == "$BOOT_BYTES" ]] || fail "Tamanho do backup incompatível."
[[ "$(stat -c '%s' "$BACKUP_DIR/boot-region-before.img")" == "$BOOT_BYTES" ]] || fail "Backup da área de boot incompleto."
WORK="$(mktemp -d /tmp/ga36-panel1-restore.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
sfdisk --dump "$DISK" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/table-current.sfdisk"
cmp -s "$BACKUP_DIR/partition-table-before.sfdisk" "$WORK/table-current.sfdisk" || fail "Tabela MBR diferente da época do backup."
MOUNTED="$(lsblk -nrpo MOUNTPOINT "$DISK" | sed '/^[[:space:]]*$/d' || true)"
[[ -z "$MOUNTED" ]] || fail "Desmonte as partições antes: $MOUNTED"
echo "Disco: $DISK"
echo "Somente a área reservada de boot será restaurada."
if [[ "$IS_TEST" == "1" ]]; then echo "Teste automatizado."; else
  read -r -p "Digite exatamente RESTORE-GA36-PANEL2-KERNEL: " CONFIRM
  [[ "$CONFIRM" == "RESTORE-GA36-PANEL2-KERNEL" ]] || fail "Confirmação incorreta."
fi
dd if="$BACKUP_DIR/boot-region-before.img" of="$DISK" bs=512 seek="$BOOT_OFFSET" conv=notrunc,fsync status=progress
sync; blockdev --flushbufs "$DISK"
dd if="$DISK" of="$WORK/boot-restored.img" bs=512 skip="$BOOT_OFFSET" count="$BOOT_SECTORS" status=none
cmp -s "$BACKUP_DIR/boot-region-before.img" "$WORK/boot-restored.img" || fail "A conferência da restauração falhou."
sfdisk --dump "$DISK" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/table-after.sfdisk"
cmp -s "$BACKUP_DIR/partition-table-before.sfdisk" "$WORK/table-after.sfdisk" || fail "A tabela MBR mudou."
echo "Área de boot anterior restaurada byte a byte. Rootfs, HOME e MBR preservados."
