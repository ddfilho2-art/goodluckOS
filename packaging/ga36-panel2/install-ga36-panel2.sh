#!/usr/bin/env bash
# Safe in-place updater for the experimental 256 GB GA36-MB A33 card.
# Preserves the MBR partition table and makes full raw backups of both
# partitions plus the reserved kernel area before changing any bytes.
set -Eeuo pipefail

PKG_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
ROOTFS_TAR="$PKG_DIR/rootfs.tar"
HOME_TAR="$PKG_DIR/home.tar"
KERNEL_IMG="$PKG_DIR/android_boot_a33_panel2.img"

BOOT_OFFSET=172032
BOOT_END=262144
BOOT_SECTORS=$((BOOT_END - BOOT_OFFSET))
BOOT_BYTES=$((BOOT_SECTORS * 512))
ROOT_START_EXPECTED=262144
HOME_START_EXPECTED=1048576
MIN_DISK_BYTES=200000000000
MIN_ROOT_BYTES=$((350 * 1024 * 1024))
MIN_HOME_BYTES=$((480 * 1024 * 1024))
MAX_HOME_BYTES=$((2 * 1024 * 1024 * 1024))
SAFETY_MARGIN_BYTES=$((32 * 1024 * 1024))

WORK=""
BACKUP_DIR=""
DISK=""
ROOT_PART=""
HOME_PART=""
SUCCESS=0
ROOTFS_MODIFIED=0
HOME_MODIFIED=0
KERNEL_MODIFIED=0
ROLLBACK_FAILED=0
IS_TEST="$(env | awk -F= '$1=="GA36_AUTOMATED_TEST"{print $2; exit}')"

fail() { echo "ERRO: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Comando ausente: $1"; }

cleanup() {
  local rc=$?
  trap - EXIT INT TERM
  set +e

  if [[ -n "$WORK" ]]; then
    mountpoint -q "$WORK/home" 2>/dev/null && umount "$WORK/home"
    mountpoint -q "$WORK/linux" 2>/dev/null && umount "$WORK/linux"
  fi

  if [[ "$rc" -ne 0 && "$SUCCESS" -ne 1 && -n "$BACKUP_DIR" && -d "$BACKUP_DIR" ]]; then
    echo
    echo "A instalação falhou. Restaurando as cópias integrais anteriores..."
    if [[ "$HOME_MODIFIED" -eq 1 && -s "$BACKUP_DIR/home-before.img" && -b "$HOME_PART" ]]; then
      dd if="$BACKUP_DIR/home-before.img" of="$HOME_PART" bs=4M conv=fsync status=progress || ROLLBACK_FAILED=1
    fi
    if [[ "$KERNEL_MODIFIED" -eq 1 && -s "$BACKUP_DIR/boot-region-before.img" && -b "$DISK" ]]; then
      dd if="$BACKUP_DIR/boot-region-before.img" of="$DISK" bs=512 seek="$BOOT_OFFSET" conv=notrunc,fsync status=progress || ROLLBACK_FAILED=1
    fi
    if [[ "$ROOTFS_MODIFIED" -eq 1 && -s "$BACKUP_DIR/linux-before.img" && -b "$ROOT_PART" ]]; then
      dd if="$BACKUP_DIR/linux-before.img" of="$ROOT_PART" bs=4M conv=fsync status=progress || ROLLBACK_FAILED=1
    fi
    sync
    blockdev --flushbufs "$DISK" 2>/dev/null || ROLLBACK_FAILED=1
    if [[ "$ROLLBACK_FAILED" -eq 0 ]]; then
      echo "Restauração automática concluída. O cartão voltou ao estado anterior."
    else
      echo "ATENÇÃO: a restauração automática não pôde ser confirmada."
      echo "Não use o cartão. Preserve o backup para recuperação manual: $BACKUP_DIR"
    fi
  fi

  if [[ -n "$WORK" ]]; then rm -rf "$WORK"; fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

[[ "$EUID" -eq 0 ]] || fail "Execute com sudo/root."
[[ "$#" -eq 1 ]] || fail "Uso: sudo bash install-ga36-panel2.sh /dev/sdX (disco inteiro)."

for cmd in lsblk blkid blockdev findmnt mount umount mountpoint tar dd sha256sum python3 df awk sed readlink stat sync grep head date tr basename cat tail find cmp truncate sfdisk mktemp mv; do
  need "$cmd"
done

[[ -s "$ROOTFS_TAR" ]] || fail "rootfs.tar ausente ou vazio."
[[ -s "$HOME_TAR" ]] || fail "home.tar ausente ou vazio."
[[ -s "$KERNEL_IMG" ]] || fail "Imagem de kernel Panel 2 ausente."
[[ -s "$PKG_DIR/SHA256SUMS.txt" ]] || fail "SHA256SUMS.txt ausente."

cd "$PKG_DIR"
sha256sum -c SHA256SUMS.txt

KERNEL_BYTES="$(stat -c '%s' "$KERNEL_IMG")"
KERNEL_SECTORS=$(((KERNEL_BYTES + 511) / 512))
(( KERNEL_SECTORS > 0 && KERNEL_SECTORS <= BOOT_SECTORS )) || fail "Imagem de kernel excede a área reservada de boot."
[[ "$(head -c 8 "$KERNEL_IMG")" == "ANDROID!" ]] || fail "Imagem não possui cabeçalho Android boot esperado."

ROOTFS_UNPACKED_BYTES="$(python3 -c 'import sys,tarfile; t=tarfile.open(sys.argv[1]); print(sum(m.size for m in t.getmembers() if m.isfile()))' "$ROOTFS_TAR")"

DISK="$(readlink -f -- "$1")"
[[ -b "$DISK" ]] || fail "Destino não é um dispositivo de bloco: $DISK"
DISK_TYPE="$(lsblk -dn -o TYPE "$DISK" | tr -d '[:space:]')"
if [[ "$IS_TEST" == "1" ]]; then
  [[ "$DISK_TYPE" == "loop" ]] || fail "O modo de teste automatizado só aceita dispositivos loop."
else
  [[ "$DISK_TYPE" == "disk" ]] || fail "Informe o disco físico inteiro, nunca uma partição."
fi

DISK_BYTES="$(blockdev --getsize64 "$DISK")"
(( DISK_BYTES >= MIN_DISK_BYTES )) || fail "Este instalador aceita apenas o microSD experimental de 256 GB. O cartão original de 64 GB será recusado."
[[ "$(blockdev --getro "$DISK")" == "0" ]] || fail "O cartão está em modo somente leitura."

ROOT_MM="$(findmnt -rn -o MAJ:MIN / 2>/dev/null || true)"
if [[ -n "$ROOT_MM" ]] && lsblk -rpn -o NAME,MAJ:MIN "$DISK" | awk -v rootmm="$ROOT_MM" '$2==rootmm{found=1} END{exit !found}'; then
  fail "O disco informado contém o sistema de arquivos raiz deste computador. Operação bloqueada."
fi

PTTYPE="$(blkid -o value -s PTTYPE "$DISK" 2>/dev/null || true)"
[[ "$PTTYPE" == "dos" ]] || fail "A tabela de partições deve ser MBR/DOS, conforme o layout GoodLuckOS existente."

ROOT_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="1"{print $1; exit}')"
HOME_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="2"{print $1; exit}')"
[[ -b "$ROOT_PART" ]] || fail "Partição 1 não encontrada."
[[ -b "$HOME_PART" ]] || fail "Partição 2 não encontrada."

PART_COUNT="$(lsblk -rpn -o NAME,TYPE "$DISK" | awk '$2=="part"{n++} END{print n+0}')"
[[ "$PART_COUNT" -eq 2 ]] || fail "Esperava exatamente duas partições GoodLuckOS; encontrei $PART_COUNT."

[[ "$(blkid -o value -s TYPE "$ROOT_PART")" == "ext4" ]] || fail "Partição 1 não é ext4."
[[ "$(blkid -o value -s LABEL "$ROOT_PART")" == "linux" ]] || fail "O rótulo da partição 1 deve ser linux."
[[ "$(blkid -o value -s TYPE "$HOME_PART")" == "vfat" ]] || fail "Partição 2 não é FAT/VFAT."
[[ "$(blkid -o value -s LABEL "$HOME_PART")" == "HOME" ]] || fail "O rótulo da partição 2 deve ser HOME."

ROOT_START="$(cat "/sys/class/block/$(basename "$ROOT_PART")/start")"
HOME_START="$(cat "/sys/class/block/$(basename "$HOME_PART")/start")"
[[ "$ROOT_START" -eq "$ROOT_START_EXPECTED" ]] || fail "A partição linux não começa no setor esperado (128 MiB)."
[[ "$HOME_START" -eq "$HOME_START_EXPECTED" ]] || fail "A partição HOME não começa no setor esperado (512 MiB)."

ROOT_BYTES="$(blockdev --getsize64 "$ROOT_PART")"
HOME_BYTES="$(blockdev --getsize64 "$HOME_PART")"
(( ROOT_BYTES >= MIN_ROOT_BYTES )) || fail "Partição linux menor que 350 MiB."
(( HOME_BYTES >= MIN_HOME_BYTES )) || fail "Partição HOME menor que 480 MiB."
(( HOME_BYTES <= MAX_HOME_BYTES )) || fail "A HOME já foi ampliada. Este atualizador exige a HOME inicial pequena para fazer backup integral com segurança."
(( ROOTFS_UNPACKED_BYTES + SAFETY_MARGIN_BYTES <= ROOT_BYTES )) || fail "O rootfs não cabe na partição linux com a margem de segurança exigida."

echo
echo "=============================================================="
echo " ALVO DETECTADO — CONFIRA ANTES DE AUTORIZAR"
echo "=============================================================="
lsblk -b -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS "$DISK"
echo
echo "Disco: $DISK"
echo "Capacidade: $DISK_BYTES bytes (microSD nominal de 256 GB)"
echo "Partição linux: $ROOT_PART — $ROOT_BYTES bytes"
echo "Partição HOME:  $HOME_PART — $HOME_BYTES bytes"
echo "Layout: MBR preservada; linux começa em 128 MiB; HOME começa em 512 MiB."
echo "O instalador não redimensiona nem formata a HOME e não altera a tabela de partições."
echo "A área restante do cartão continuará livre para o utilitário Resize Home após validar o primeiro boot."
echo
if [[ "$IS_TEST" == "1" ]]; then
  echo "Modo automatizado: confirmação digitada dispensada."
else
  read -r -p "Para continuar, digite exatamente INSTALL-GA36-256GB-PANEL2: " CONFIRM
  [[ "$CONFIRM" == "INSTALL-GA36-256GB-PANEL2" ]] || fail "Confirmação incorreta. Nenhuma alteração foi feita."
fi

# Unmount only partitions belonging to this target card.
while IFS= read -r mp; do
  [[ -z "$mp" ]] && continue
  umount "$mp" || fail "Não consegui desmontar $mp. Feche janelas que estejam acessando o cartão e tente novamente."
done < <(lsblk -nrpo MOUNTPOINT "$DISK" | sed '/^[[:space:]]*$/d')

WORK="$(mktemp -d /tmp/ga36-panel2-install.XXXXXX)"
mkdir -p "$WORK/linux" "$WORK/home"

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP_DIR="$(mktemp -d "$PKG_DIR/backup-before-panel2-$STAMP.XXXXXX")"
AVAILABLE_BYTES="$(df -B1 --output=avail "$BACKUP_DIR" | awk 'END{print $1}')"
REQUIRED_BACKUP_BYTES=$((ROOT_BYTES + HOME_BYTES + BOOT_BYTES + 128 * 1024 * 1024))
(( AVAILABLE_BYTES >= REQUIRED_BACKUP_BYTES )) || fail "Espaço livre insuficiente no computador para salvar o backup integral das partições e da área de boot."

echo
echo "Criando backups integrais no computador..."
dd if="$ROOT_PART" of="$BACKUP_DIR/linux-before.img" bs=4M iflag=fullblock conv=sparse,fsync status=progress
dd if="$HOME_PART" of="$BACKUP_DIR/home-before.img" bs=4M iflag=fullblock conv=sparse,fsync status=progress
dd if="$DISK" of="$BACKUP_DIR/boot-region-before.img" bs=512 skip="$BOOT_OFFSET" count="$BOOT_SECTORS" conv=sparse,fsync status=progress
[[ "$(stat -c '%s' "$BACKUP_DIR/linux-before.img")" -eq "$ROOT_BYTES" ]] || fail "Backup integral da partição linux ficou incompleto."
[[ "$(stat -c '%s' "$BACKUP_DIR/home-before.img")" -eq "$HOME_BYTES" ]] || fail "Backup integral da partição HOME ficou incompleto."
[[ "$(stat -c '%s' "$BACKUP_DIR/boot-region-before.img")" -eq "$BOOT_BYTES" ]] || fail "Backup da área reservada de boot ficou incompleto."

sfdisk --dump "$DISK" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$BACKUP_DIR/partition-table-before.sfdisk"
printf 'disk_bytes=%s\nroot_bytes=%s\nhome_bytes=%s\nboot_offset=%s\nboot_bytes=%s\n' "$DISK_BYTES" "$ROOT_BYTES" "$HOME_BYTES" "$BOOT_OFFSET" "$BOOT_BYTES" > "$BACKUP_DIR/backup-manifest.txt"
(cd "$BACKUP_DIR" && sha256sum linux-before.img home-before.img boot-region-before.img partition-table-before.sfdisk backup-manifest.txt > SHA256SUMS.txt)
(cd "$BACKUP_DIR" && sha256sum -c SHA256SUMS.txt)
printf '%s\n' "$BACKUP_DIR" > "$PKG_DIR/last-backup-path.txt.tmp"
mv -f "$PKG_DIR/last-backup-path.txt.tmp" "$PKG_DIR/last-backup-path.txt"

echo
echo "Instalando o novo rootfs..."
mount -t ext4 "$ROOT_PART" "$WORK/linux"
ROOTFS_MODIFIED=1
find "$WORK/linux" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
tar --numeric-owner -xpf "$ROOTFS_TAR" -C "$WORK/linux"
[[ -e "$WORK/linux/sbin/init" ]] || fail "O rootfs extraído não contém /sbin/init."
[[ -f "$WORK/linux/etc/fstab" ]] || fail "O rootfs extraído não contém /etc/fstab."
[[ -f "$WORK/linux/etc/init.d/S01resize-home" ]] || fail "O rootfs não contém o serviço Resize Home."
[[ -x "$WORK/linux/usr/bin/resize-home" ]] || fail "O utilitário Resize Home não está instalado."
[[ -f "$WORK/linux/usr/share/puppy/apps.puppy" ]] || fail "O menu Puppy não foi instalado."
umount "$WORK/linux"

echo "Mesclando os arquivos do sistema na HOME sem formatar a partição..."
mount -t vfat "$HOME_PART" "$WORK/home"
HOME_MODIFIED=1
tar --no-same-owner -xf "$HOME_TAR" -C "$WORK/home"
[[ -f "$WORK/home/apps.puppy" ]] || fail "O arquivo apps.puppy não foi instalado na HOME."
[[ -f "$WORK/home/.config/retroarch/retroarch.cfg" ]] || fail "As configurações do RetroArch não foram instaladas."
umount "$WORK/home"

echo "Gravando kernel Linux 7.3.8 / A33 / Panel 2 na área reservada..."
KERNEL_MODIFIED=1
dd if="$KERNEL_IMG" of="$DISK" bs=512 seek="$BOOT_OFFSET" conv=notrunc,fsync status=progress

dd if="$DISK" of="$WORK/kernel-readback.img" bs=512 skip="$BOOT_OFFSET" count="$KERNEL_SECTORS" status=none
truncate -s "$KERNEL_BYTES" "$WORK/kernel-readback.img"
cmp -s "$KERNEL_IMG" "$WORK/kernel-readback.img" || fail "A verificação após gravar o kernel falhou."

sfdisk --dump "$DISK" | sed -E 's|/dev/[[:alnum:]_.-]+|/dev/GA36_DISK|g' > "$WORK/partition-table-after.sfdisk"
cmp -s "$BACKUP_DIR/partition-table-before.sfdisk" "$WORK/partition-table-after.sfdisk" || fail "A tabela de partições mudou inesperadamente."
sync
blockdev --flushbufs "$DISK"
SUCCESS=1

echo
echo "=============================================================="
echo " INSTALAÇÃO DO PACOTE CONCLUÍDA"
echo "=============================================================="
echo "Kernel: Linux 7.3.8 — Allwinner A33 — Panel 2"
echo "Rootfs: Buildroot 2026.11"
echo "HOME: atualizada sem formatação; backup integral preservado"
echo "Tabela de partições: preservada, sem redimensionamento"
echo "Backup de segurança no computador: $BACKUP_DIR"
echo
echo "Não execute Resize Home ainda. Primeiro valide a inicialização, tela, controles, áudio e RetroArch."
echo "Depois, com os testes aprovados, Puppy > System > Resize Home poderá usar o restante do cartão."
