#!/usr/bin/env bash
# Safe in-place updater for an existing 256 GB GA36-MB A33 GoodLuckOS card.
# It preserves the partition table and HOME data, backs up the old rootfs and
# reserved boot area to the PC, and supports a full rollback from that backup.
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

WORK=""
BACKUP_DIR=""
DISK=""
ROOT_PART=""
HOME_PART=""
SUCCESS=0
ROOTFS_MODIFIED=0
HOME_MODIFIED=0
KERNEL_MODIFIED=0

fail() { echo "ERRO: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Comando ausente: $1"; }

cleanup() {
  rc=$?
  trap - EXIT INT TERM
  set +e

  if [[ -n "$WORK" ]]; then
    mountpoint -q "$WORK/home" 2>/dev/null && umount "$WORK/home"
    mountpoint -q "$WORK/linux" 2>/dev/null && umount "$WORK/linux"
  fi

  if [[ "$rc" -ne 0 && "$SUCCESS" -ne 1 && -n "$BACKUP_DIR" && -d "$BACKUP_DIR" ]]; then
    echo
    echo "A instalação não terminou. Tentando restaurar o estado anterior..."
    if [[ "$HOME_MODIFIED" -eq 1 && -s "$BACKUP_DIR/home-overlay-before.tar" && -b "$HOME_PART" ]]; then
      mkdir -p "$WORK/home"
      mount -t vfat "$HOME_PART" "$WORK/home" && tar -xf "$BACKUP_DIR/home-overlay-before.tar" -C "$WORK/home" && umount "$WORK/home"
    fi
    if [[ "$KERNEL_MODIFIED" -eq 1 && -s "$BACKUP_DIR/boot-region-before.img" && -b "$DISK" ]]; then
      dd if="$BACKUP_DIR/boot-region-before.img" of="$DISK" bs=512 seek="$BOOT_OFFSET" conv=notrunc,fsync status=none
    fi
    if [[ "$ROOTFS_MODIFIED" -eq 1 && -s "$BACKUP_DIR/linux-before.img" && -b "$ROOT_PART" ]]; then
      dd if="$BACKUP_DIR/linux-before.img" of="$ROOT_PART" bs=4M conv=fsync status=none
    fi
    sync
    echo "Restauração automática tentada. Preserve esta pasta de backup:"
    echo "$BACKUP_DIR"
  fi

  if [[ -n "$WORK" ]]; then rm -rf "$WORK"; fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

[[ "$EUID" -eq 0 ]] || fail "Execute com sudo/root."
[[ "$#" -eq 1 ]] || fail "Uso: sudo bash install-ga36-panel2.sh /dev/sdX (disco inteiro)."

for cmd in lsblk blkid blockdev findmnt mount umount mountpoint tar dd sha256sum python3 df awk sed readlink stat sync env grep head date tr basename cat tail find cmp truncate; do need "$cmd"; done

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
if [[ "$DISK_TYPE" != "disk" ]]; then
  [[ "$DISK_TYPE" == "loop" && "$(env | grep -c '^GA36_AUTOMATED_TEST=1

DISK_BYTES="$(blockdev --getsize64 "$DISK")"
(( DISK_BYTES >= MIN_DISK_BYTES )) || fail "Este instalador aceita apenas o microSD experimental de 256 GB (capacidade mínima detectada: 200 GB). O cartão original de 64 GB não será aceito."
[[ "$(blockdev --getro "$DISK")" == "0" ]] || fail "O cartão está em modo somente leitura."

ROOT_MM="$(findmnt -rn -o MAJ:MIN / 2>/dev/null || true)"
if [[ -n "$ROOT_MM" ]] && lsblk -rpn -o NAME,MAJ:MIN "$DISK" | awk -v rootmm="$ROOT_MM" '$2==rootmm{found=1} END{exit !found}'; then
  fail "O disco informado contém o sistema de arquivos raiz do computador. Operação bloqueada."
fi

PTTYPE="$(blkid -o value -s PTTYPE "$DISK" 2>/dev/null || true)"
[[ "$PTTYPE" == "dos" ]] || fail "A tabela de partições deve ser MBR/DOS, conforme o layout GoodLuckOS existente."

ROOT_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="1"{print $1; exit}')"
HOME_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="2"{print $1; exit}')"
[[ -b "$ROOT_PART" ]] || fail "Partição 1 não encontrada."
[[ -b "$HOME_PART" ]] || fail "Partição 2 não encontrada."

PART_COUNT="$(lsblk -rpn -o NAME,TYPE "$DISK" | awk '$2=="part"{n++} END{print n+0}')"
[[ "$PART_COUNT" -eq 2 ]] || fail "Esperava exatamente duas partições GoodLuckOS (linux e HOME); encontrei $PART_COUNT."

[[ "$(blkid -o value -s TYPE "$ROOT_PART")" == "ext4" ]] || fail "Partição 1 não é ext4."
[[ "$(blkid -o value -s LABEL "$ROOT_PART")" == "linux" ]] || fail "Rótulo da partição 1 deve ser exatamente linux."
[[ "$(blkid -o value -s TYPE "$HOME_PART")" == "vfat" ]] || fail "Partição 2 não é FAT/VFAT."
[[ "$(blkid -o value -s LABEL "$HOME_PART")" == "HOME" ]] || fail "Rótulo da partição 2 deve ser exatamente HOME."

ROOT_START="$(cat "/sys/class/block/$(basename "$ROOT_PART")/start")"
HOME_START="$(cat "/sys/class/block/$(basename "$HOME_PART")/start")"
[[ "$ROOT_START" -eq "$ROOT_START_EXPECTED" ]] || fail "A partição linux não começa no deslocamento GoodLuckOS esperado (128 MiB)."
[[ "$HOME_START" -eq "$HOME_START_EXPECTED" ]] || fail "A partição HOME não começa no deslocamento GoodLuckOS esperado (512 MiB)."

ROOT_BYTES="$(blockdev --getsize64 "$ROOT_PART")"
HOME_BYTES="$(blockdev --getsize64 "$HOME_PART")"
(( ROOT_BYTES >= MIN_ROOT_BYTES )) || fail "Partição linux menor que 350 MiB."
(( HOME_BYTES >= MIN_HOME_BYTES )) || fail "Partição HOME menor que 480 MiB."
(( ROOTFS_UNPACKED_BYTES + 32 * 1024 * 1024 <= ROOT_BYTES )) || fail "O rootfs não cabe na partição linux com a margem de segurança exigida."

echo
echo "=============================================================="
echo " ALVO DETECTADO — CONFIRA ANTES DE AUTORIZAR"
echo "=============================================================="
lsblk -b -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS "$DISK"
echo
echo "Disco: $DISK"
echo "Capacidade: $DISK_BYTES bytes (cartão nominal de 256 GB)"
echo "Partição linux: $ROOT_PART — $ROOT_BYTES bytes"
echo "Partição HOME:  $HOME_PART — $HOME_BYTES bytes"
echo "O instalador NÃO altera a tabela de partições nem redimensiona a HOME."
echo "Ele substitui o conteúdo de linux, mescla os arquivos HOME e grava o kernel Panel 2."
echo "O restante dos 256 GB continuará disponível para o utilitário Resize Home no primeiro boot."
echo
if [[ "$(env | grep -c '^GA36_AUTOMATED_TEST=1$' || true)" -eq 1 ]]; then
  echo "Modo automatizado de teste: confirmação digitada dispensada."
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
BACKUP_DIR="$PKG_DIR/backup-before-panel2-$STAMP"
mkdir -p "$BACKUP_DIR"
AVAILABLE_BYTES="$(df -B1 --output=avail "$PKG_DIR" | tail -n 1 | tr -d ' ')"
REQUIRED_BACKUP_BYTES=$((ROOT_BYTES + BOOT_BYTES + 128 * 1024 * 1024))
(( AVAILABLE_BYTES >= REQUIRED_BACKUP_BYTES )) || fail "Espaço livre insuficiente no computador para salvar o backup de segurança (necessário cerca de $REQUIRED_BACKUP_BYTES bytes)."

echo
echo "Criando backup local no computador..."
dd if="$ROOT_PART" of="$BACKUP_DIR/linux-before.img" bs=4M iflag=fullblock conv=sparse,fsync status=progress
[[ "$(stat -c '%s' "$BACKUP_DIR/linux-before.img")" -eq "$ROOT_BYTES" ]] || fail "Backup da partição linux ficou incompleto."
dd if="$DISK" of="$BACKUP_DIR/boot-region-before.img" bs=512 skip="$BOOT_OFFSET" count="$BOOT_SECTORS" conv=sparse,fsync status=progress
[[ "$(stat -c '%s' "$BACKUP_DIR/boot-region-before.img")" -eq "$BOOT_BYTES" ]] || fail "Backup da área de boot ficou incompleto."

# Save only paths that the HOME overlay can replace; ROMs, BIOS and saves are not copied or deleted.
mount -t vfat "$HOME_PART" "$WORK/home"
: > "$BACKUP_DIR/home-overlay-paths.txt"
for rel in apps.puppy .config .local ports/kennel; do
  if [[ -e "$WORK/home/$rel" || -L "$WORK/home/$rel" ]]; then
    printf '%s\n' "$rel" >> "$BACKUP_DIR/home-overlay-paths.txt"
  fi
done
if [[ -s "$BACKUP_DIR/home-overlay-paths.txt" ]]; then
  tar -cf "$BACKUP_DIR/home-overlay-before.tar" -C "$WORK/home" -T "$BACKUP_DIR/home-overlay-paths.txt"
fi
umount "$WORK/home"

printf '%s\n' "$BACKUP_DIR" > "$PKG_DIR/last-backup-path.txt"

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

echo "Mesclando HOME sem formatar nem apagar ROMs, BIOS ou saves..."
mount -t vfat "$HOME_PART" "$WORK/home"
HOME_MODIFIED=1
tar --no-same-owner -xf "$HOME_TAR" -C "$WORK/home"
[[ -f "$WORK/home/apps.puppy" ]] || fail "O arquivo de menu pessoal apps.puppy não foi instalado."
[[ -f "$WORK/home/.config/retroarch/retroarch.cfg" ]] || fail "As configurações do RetroArch não foram instaladas."
umount "$WORK/home"

echo "Gravando kernel Linux 7.3.8 / A33 / Panel 2 no offset reservado..."
KERNEL_MODIFIED=1
dd if="$KERNEL_IMG" of="$DISK" bs=512 seek="$BOOT_OFFSET" conv=notrunc,fsync status=progress

dd if="$DISK" of="$WORK/kernel-readback.img" bs=512 skip="$BOOT_OFFSET" count="$KERNEL_SECTORS" status=none
truncate -s "$KERNEL_BYTES" "$WORK/kernel-readback.img"
cmp -s "$KERNEL_IMG" "$WORK/kernel-readback.img" || fail "A verificação de leitura após gravar o kernel falhou."

sync
blockdev --flushbufs "$DISK"
SUCCESS=1

echo
echo "=============================================================="
echo " INSTALAÇÃO DO PACOTE CONCLUÍDA"
echo "=============================================================="
echo "Kernel: Linux 7.3.8 — Allwinner A33 — Panel 2"
echo "Rootfs: Buildroot 2026.11"
echo "HOME: mesclada; conteúdo existente preservado"
echo "Tabela de partições: preservada, sem redimensionamento"
echo "Backup de segurança: $BACKUP_DIR"
echo
echo "Agora ejete o microSD com segurança e faça o primeiro teste no console."
echo "Depois do primeiro boot, abra Puppy > System > Resize Home para expandir"
echo "a partição HOME e utilizar o espaço restante do cartão de 256 GB."
 || true)" -eq 1 ]] || fail "Informe o disco físico inteiro, não uma partição."
fi

DISK_BYTES="$(blockdev --getsize64 "$DISK")"
(( DISK_BYTES >= MIN_DISK_BYTES )) || fail "Este instalador aceita apenas o microSD experimental de 256 GB (capacidade mínima detectada: 200 GB). O cartão original de 64 GB não será aceito."
[[ "$(blockdev --getro "$DISK")" == "0" ]] || fail "O cartão está em modo somente leitura."

ROOT_MM="$(findmnt -rn -o MAJ:MIN / 2>/dev/null || true)"
if [[ -n "$ROOT_MM" ]] && lsblk -rpn -o NAME,MAJ:MIN "$DISK" | awk -v rootmm="$ROOT_MM" '$2==rootmm{found=1} END{exit !found}'; then
  fail "O disco informado contém o sistema de arquivos raiz do computador. Operação bloqueada."
fi

PTTYPE="$(blkid -o value -s PTTYPE "$DISK" 2>/dev/null || true)"
[[ "$PTTYPE" == "dos" ]] || fail "A tabela de partições deve ser MBR/DOS, conforme o layout GoodLuckOS existente."

ROOT_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="1"{print $1; exit}')"
HOME_PART="$(lsblk -rpn -o NAME,PARTN "$DISK" | awk '$2=="2"{print $1; exit}')"
[[ -b "$ROOT_PART" ]] || fail "Partição 1 não encontrada."
[[ -b "$HOME_PART" ]] || fail "Partição 2 não encontrada."

PART_COUNT="$(lsblk -rpn -o NAME,TYPE "$DISK" | awk '$2=="part"{n++} END{print n+0}')"
[[ "$PART_COUNT" -eq 2 ]] || fail "Esperava exatamente duas partições GoodLuckOS (linux e HOME); encontrei $PART_COUNT."

[[ "$(blkid -o value -s TYPE "$ROOT_PART")" == "ext4" ]] || fail "Partição 1 não é ext4."
[[ "$(blkid -o value -s LABEL "$ROOT_PART")" == "linux" ]] || fail "Rótulo da partição 1 deve ser exatamente linux."
[[ "$(blkid -o value -s TYPE "$HOME_PART")" == "vfat" ]] || fail "Partição 2 não é FAT/VFAT."
[[ "$(blkid -o value -s LABEL "$HOME_PART")" == "HOME" ]] || fail "Rótulo da partição 2 deve ser exatamente HOME."

ROOT_START="$(cat "/sys/class/block/$(basename "$ROOT_PART")/start")"
HOME_START="$(cat "/sys/class/block/$(basename "$HOME_PART")/start")"
[[ "$ROOT_START" -eq "$ROOT_START_EXPECTED" ]] || fail "A partição linux não começa no deslocamento GoodLuckOS esperado (128 MiB)."
[[ "$HOME_START" -eq "$HOME_START_EXPECTED" ]] || fail "A partição HOME não começa no deslocamento GoodLuckOS esperado (512 MiB)."

ROOT_BYTES="$(blockdev --getsize64 "$ROOT_PART")"
HOME_BYTES="$(blockdev --getsize64 "$HOME_PART")"
(( ROOT_BYTES >= MIN_ROOT_BYTES )) || fail "Partição linux menor que 350 MiB."
(( HOME_BYTES >= MIN_HOME_BYTES )) || fail "Partição HOME menor que 480 MiB."
(( ROOTFS_UNPACKED_BYTES + 32 * 1024 * 1024 <= ROOT_BYTES )) || fail "O rootfs não cabe na partição linux com a margem de segurança exigida."

echo
echo "=============================================================="
echo " ALVO DETECTADO — CONFIRA ANTES DE AUTORIZAR"
echo "=============================================================="
lsblk -b -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS "$DISK"
echo
echo "Disco: $DISK"
echo "Capacidade: $DISK_BYTES bytes (cartão nominal de 256 GB)"
echo "Partição linux: $ROOT_PART — $ROOT_BYTES bytes"
echo "Partição HOME:  $HOME_PART — $HOME_BYTES bytes"
echo "O instalador NÃO altera a tabela de partições nem redimensiona a HOME."
echo "Ele substitui o conteúdo de linux, mescla os arquivos HOME e grava o kernel Panel 2."
echo "O restante dos 256 GB continuará disponível para o utilitário Resize Home no primeiro boot."
echo
if [[ "$(env | grep -c '^GA36_AUTOMATED_TEST=1$' || true)" -eq 1 ]]; then
  echo "Modo automatizado de teste: confirmação digitada dispensada."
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
BACKUP_DIR="$PKG_DIR/backup-before-panel2-$STAMP"
mkdir -p "$BACKUP_DIR"
AVAILABLE_BYTES="$(df -B1 --output=avail "$PKG_DIR" | tail -n 1 | tr -d ' ')"
REQUIRED_BACKUP_BYTES=$((ROOT_BYTES + BOOT_BYTES + 128 * 1024 * 1024))
(( AVAILABLE_BYTES >= REQUIRED_BACKUP_BYTES )) || fail "Espaço livre insuficiente no computador para salvar o backup de segurança (necessário cerca de $REQUIRED_BACKUP_BYTES bytes)."

echo
echo "Criando backup local no computador..."
dd if="$ROOT_PART" of="$BACKUP_DIR/linux-before.img" bs=4M iflag=fullblock conv=sparse,fsync status=progress
[[ "$(stat -c '%s' "$BACKUP_DIR/linux-before.img")" -eq "$ROOT_BYTES" ]] || fail "Backup da partição linux ficou incompleto."
dd if="$DISK" of="$BACKUP_DIR/boot-region-before.img" bs=512 skip="$BOOT_OFFSET" count="$BOOT_SECTORS" conv=sparse,fsync status=progress
[[ "$(stat -c '%s' "$BACKUP_DIR/boot-region-before.img")" -eq "$BOOT_BYTES" ]] || fail "Backup da área de boot ficou incompleto."

# Save only paths that the HOME overlay can replace; ROMs, BIOS and saves are not copied or deleted.
mount -t vfat "$HOME_PART" "$WORK/home"
: > "$BACKUP_DIR/home-overlay-paths.txt"
for rel in apps.puppy .config .local ports/kennel; do
  if [[ -e "$WORK/home/$rel" || -L "$WORK/home/$rel" ]]; then
    printf '%s\n' "$rel" >> "$BACKUP_DIR/home-overlay-paths.txt"
  fi
done
if [[ -s "$BACKUP_DIR/home-overlay-paths.txt" ]]; then
  tar -cf "$BACKUP_DIR/home-overlay-before.tar" -C "$WORK/home" -T "$BACKUP_DIR/home-overlay-paths.txt"
fi
umount "$WORK/home"

printf '%s\n' "$BACKUP_DIR" > "$PKG_DIR/last-backup-path.txt"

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

echo "Mesclando HOME sem formatar nem apagar ROMs, BIOS ou saves..."
mount -t vfat "$HOME_PART" "$WORK/home"
HOME_MODIFIED=1
tar --no-same-owner -xf "$HOME_TAR" -C "$WORK/home"
[[ -f "$WORK/home/apps.puppy" ]] || fail "O arquivo de menu pessoal apps.puppy não foi instalado."
[[ -f "$WORK/home/.config/retroarch/retroarch.cfg" ]] || fail "As configurações do RetroArch não foram instaladas."
umount "$WORK/home"

echo "Gravando kernel Linux 7.3.8 / A33 / Panel 2 no offset reservado..."
KERNEL_MODIFIED=1
dd if="$KERNEL_IMG" of="$DISK" bs=512 seek="$BOOT_OFFSET" conv=notrunc,fsync status=progress

dd if="$DISK" of="$WORK/kernel-readback.img" bs=512 skip="$BOOT_OFFSET" count="$KERNEL_SECTORS" status=none
truncate -s "$KERNEL_BYTES" "$WORK/kernel-readback.img"
cmp -s "$KERNEL_IMG" "$WORK/kernel-readback.img" || fail "A verificação de leitura após gravar o kernel falhou."

sync
blockdev --flushbufs "$DISK"
SUCCESS=1

echo
echo "=============================================================="
echo " INSTALAÇÃO DO PACOTE CONCLUÍDA"
echo "=============================================================="
echo "Kernel: Linux 7.3.8 — Allwinner A33 — Panel 2"
echo "Rootfs: Buildroot 2026.11"
echo "HOME: mesclada; conteúdo existente preservado"
echo "Tabela de partições: preservada, sem redimensionamento"
echo "Backup de segurança: $BACKUP_DIR"
echo
echo "Agora ejete o microSD com segurança e faça o primeiro teste no console."
echo "Depois do primeiro boot, abra Puppy > System > Resize Home para expandir"
echo "a partição HOME e utilizar o espaço restante do cartão de 256 GB."
