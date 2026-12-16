#!/usr/bin/env bash
# Restores the complete pre-install state from the backup made by the updater.
# This includes linux/ext4, HOME/vfat and the reserved kernel area. The MBR
# partition table is checked and never written by this script.
set -Eeuo pipefail

PKG_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
BOOT_OFFSET=172032
BOOT_END=262144
BOOT_SECTORS=$((BOOT_END - BOOT_OFFSET))
BOOT_BYTES=$((BOOT_SECTORS * 512))
MIN_DISK_BYTES=200000000000
ROOT_START_EXPECTED=262144
HOME_START_EXPECTED=1048576

fail() { echo "ERRO: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Comando ausente: $1"; }

[[ "$EUID" -eq 0 ]] || fail "Execute com sudo/root."
[[ "$#" -eq 1 ]] || fail "Uso: sudo bash rollback-ga36-panel2.sh /dev/sdX (disco inteiro)."

for cmd in lsblk blkid blockdev findmnt mount umount mountpoint dd sync readlink tr basename cat awk sed env stat sha256sum sfdisk cmp mktemp grep; do
  need "$cmd"
done

[[ -s "$PKG_DIR/last-backup-path.txt" ]] || fail "Não encontrei last-backup-path.txt. Não há backup registrado."
BACKUP_DIR="$(readlink -f -- "$(cat "$PKG_DIR/last-backup-path.txt")")"
[[ -d "$BACKUP_DIR" ]] || fail "Pasta de backup não encontrada: $BACKUP_DIR"
case "$BACKUP_DIR" in
  "$PKG_DIR"/backup-before-panel2-*) ;;
  *) fail "O caminho de backup não pertence à pasta deste pacote. Operação bloqueada." ;;
esac

for f in backup-manifest.txt SHA256SUMS.txt linux-before.img home-before.img boot-region-before.img partition-table-before.sfdisk; do
  [[ -s "$BACKUP_DIR/$f" ]] || fail "Arquivo de backup ausente ou vazio: $f"
done
(cd "$BACKUP_DIR" && sha256sum -c SHA256SUMS.txt)

DISK="$(readlink -f -- "$1")"
[[ -b "$DISK" ]] || fail "Destino não é dispositivo de bloco."
DISK_TYPE="$(lsblk -dn -o TYPE "$DISK" | tr -d '[:space:]')"
IS_TEST="$(env | awk -F= '$1=="GA36_AUTOMATED_TEST"{print $2; exit}')"
if [[ "$IS_TEST" == "1" ]]; then
  [[ "$DISK_TYPE" == "loop" ]] || fail "O modo de teste automatizado só aceita dispositivos loop."
else
  [[ "$DISK_TYPE" == "disk" ]] || fail "Informe o disco físico inteiro."
fi

DISK_BYTES="$(blockdev --getsize64 "$DISK")"
(( DISK_BYTES >= MIN_DISK_BYTES )) || fail "O destino não corresponde ao microSD experimental de 256 GB."
[[ "$(blockdev --getro "$DISK")" == "0" ]] || fail "O cartão está em modo somente leitura."

ROOT_MM="$(findmnt -rn -o MAJ:MIN / 2>/dev/null || true)"
if [[ -n "$ROOT_MM" ]] && lsblk -rpn -o NAME,MAJ:MIN "$DISK" | awk -v rootmm="$ROOT_MM" '$2==rootmm{found=1} END{exit !found}'; then
  fail "O disco informado contém o sistema de arquivos raiz deste computador. Operação bloqueada."
fi

[[ "$(blkid -o value -s PTTYPE "$DISK" 2>/dev/null || true)" == "dos" ]] || fail "A tabela MBR/DOS não foi encontrada."
ROOT_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="1"{print $1; exit}')"
HOME_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="2"{print $1; exit}')"
[[ -b "$ROOT_PART" && -b "$HOME_PART" ]] || fail "Partições linux/HOME não encontradas."
PART_COUNT="$(lsblk -rpn -o NAME,TYPE "$DISK" | awk '$2=="part"{n++} END{print n+0}')"
[[ "$PART_COUNT" -eq 2 ]] || fail "Esperava exatamente duas partições GoodLuckOS."

[[ "$(blkid -o value -s TYPE "$ROOT_PART")" == "ext4" && "$(blkid -o value -s LABEL "$ROOT_PART")" == "linux" ]] || fail "Partição 1 não corresponde a linux/ext4."
[[ "$(blkid -o value -s TYPE "$HOME_PART")" == "vfat" && "$(blkid -o value -s LABEL "$HOME_PART")" == "HOME" ]] || fail "Partição 2 não corresponde a HOME/VFAT."
[[ "$(cat "/sys/class/block/$(basename "$ROOT_PART")/start")" -eq "$ROOT_START_EXPECTED" ]] || fail "Posição da partição linux inesperada."
[[ "$(cat "/sys/class/block/$(basename "$HOME_PART")/start")" -eq "$HOME_START_EXPECTED" ]] || fail "Posição da partição HOME inesperada."

SAVED_DISK_BYTES="$(awk -F= '$1=="disk_bytes"{print $2}' "$BACKUP_DIR/backup-manifest.txt")"
SAVED_ROOT_BYTES="$(awk -F= '$1=="root_bytes"{print $2}' "$BACKUP_DIR/backup-manifest.txt")"
SAVED_HOME_BYTES="$(awk -F= '$1=="home_bytes"{print $2}' "$BACKUP_DIR/backup-manifest.txt")"
SAVED_BOOT_OFFSET="$(awk -F= '$1=="boot_offset"{print $2}' "$BACKUP_DIR/backup-manifest.txt")"
SAVED_BOOT_BYTES="$(awk -F= '$1=="boot_bytes"{print $2}' "$BACKUP_DIR/backup-manifest.txt")"

[[ "$DISK_BYTES" == "$SAVED_DISK_BYTES" ]] || fail "A capacidade do cartão não corresponde ao cartão do backup."
[[ "$(blockdev --getsize64 "$ROOT_PART")" == "$SAVED_ROOT_BYTES" ]] || fail "Tamanho da partição linux diferente do backup."
[[ "$(blockdev --getsize64 "$HOME_PART")" == "$SAVED_HOME_BYTES" ]] || fail "Tamanho da partição HOME diferente do backup."
[[ "$SAVED_BOOT_OFFSET" == "$BOOT_OFFSET" && "$SAVED_BOOT_BYTES" == "$BOOT_BYTES" ]] || fail "O backup usa outra área reservada de boot."
[[ "$(stat -c '%s' "$BACKUP_DIR/linux-before.img")" == "$SAVED_ROOT_BYTES" ]] || fail "Backup integral da partição linux incompleto."
[[ "$(stat -c '%s' "$BACKUP_DIR/home-before.img")" == "$SAVED_HOME_BYTES" ]] || fail "Backup integral da partição HOME incompleto."
[[ "$(stat -c '%s' "$BACKUP_DIR/boot-region-before.img")" == "$BOOT_BYTES" ]] || fail "Backup da área de boot incompleto."

WORK="$(mktemp -d /tmp/ga36-panel2-rollback.XXXXXX)"
cleanup() {
  set +e
  mountpoint -q "$WORK/home" 2>/dev/null && umount "$WORK/home"
  mountpoint -q "$WORK/linux" 2>/dev/null && umount "$WORK/linux"
  rm -rf "$WORK"
}
trap cleanup EXIT
mkdir -p "$WORK/home" "$WORK/linux"

sfdisk --dump "$DISK" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/partition-table-current.sfdisk"
cmp -s "$BACKUP_DIR/partition-table-before.sfdisk" "$WORK/partition-table-current.sfdisk" || fail "A tabela de partições foi alterada desde o backup. Não é seguro restaurar automaticamente."

echo
echo "=============================================================="
echo " RESTAURAÇÃO — CONFIRA ANTES DE AUTORIZAR"
echo "=============================================================="
lsblk -b -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS "$DISK"
echo
echo "Disco: $DISK"
echo "Backup: $BACKUP_DIR"
echo "Serão restaurados: linux/ext4, HOME/FAT completa e área reservada de boot."
echo "A tabela MBR/DOS será preservada e não será gravada."
if [[ "$IS_TEST" == "1" ]]; then
  echo "Modo automatizado: confirmação digitada dispensada."
else
  read -r -p "Para continuar, digite exatamente RESTORE-GA36-BACKUP: " CONFIRM
  [[ "$CONFIRM" == "RESTORE-GA36-BACKUP" ]] || fail "Confirmação incorreta."
fi

while IFS= read -r mp; do
  [[ -z "$mp" ]] && continue
  umount "$mp" || fail "Não consegui desmontar $mp."
done < <(lsblk -nrpo MOUNTPOINT "$DISK" | sed '/^[[:space:]]*$/d')

echo
echo "Restaurando a partição linux..."
dd if="$BACKUP_DIR/linux-before.img" of="$ROOT_PART" bs=4M conv=fsync status=progress
echo "Restaurando a partição HOME completa..."
dd if="$BACKUP_DIR/home-before.img" of="$HOME_PART" bs=4M conv=fsync status=progress
echo "Restaurando a área reservada de boot..."
dd if="$BACKUP_DIR/boot-region-before.img" of="$DISK" bs=512 seek="$BOOT_OFFSET" conv=notrunc,fsync status=progress
sync
blockdev --flushbufs "$DISK"

cmp -s "$BACKUP_DIR/linux-before.img" "$ROOT_PART" || fail "A conferência da partição linux restaurada falhou."
cmp -s "$BACKUP_DIR/home-before.img" "$HOME_PART" || fail "A conferência da partição HOME restaurada falhou."
dd if="$DISK" of="$WORK/boot-region-readback.img" bs=512 skip="$BOOT_OFFSET" count="$BOOT_SECTORS" status=none
cmp -s "$BACKUP_DIR/boot-region-before.img" "$WORK/boot-region-readback.img" || fail "A conferência da área de boot restaurada falhou."
sfdisk --dump "$DISK" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/partition-table-after.sfdisk"
cmp -s "$BACKUP_DIR/partition-table-before.sfdisk" "$WORK/partition-table-after.sfdisk" || fail "A tabela de partições mudou durante a restauração."

echo
echo "RESTAURO CONCLUÍDO E CONFERIDO."
echo "As duas partições e a área de boot voltaram ao estado anterior à instalação."
echo "A tabela de partições e o espaço não alocado foram preservados."
