# Recuperação GA36-MB A33 Gecko — Panel 1 (somente kernel)

Este pacote foi feito para corrigir o cartão experimental de 256 GB que recebeu o kernel Panel 2. O procedimento troca **somente a imagem Android boot reservada** por um kernel Linux 7.3.8 compilado com o device tree **A33 Panel 1**.

## O que será e o que não será alterado

- Será gravada apenas a imagem `android_boot_a33_panel1.img` no offset de boot já usado pelo instalador anterior (setor 172032).
- O script cria primeiro uma cópia integral dos 44 MiB da área reservada de boot atual, no computador, em `backup-before-panel1-...`.
- Rootfs/ext4, HOME/FAT, tabela MBR e posições/tamanhos das partições não são escritos.
- Há leitura de volta e comparação byte a byte após a gravação.
- Se ocorrer erro depois de começar a gravação, o script tenta restaurar automaticamente a área de boot que acabou de salvar.

Este pacote **não é uma imagem de cartão** e não deve ser gravado com Rufus, Etcher ou ferramenta semelhante.

## Procedimento no Windows + WSL2

1. Desligue o console. Retire o cartão de 256 GB e conecte-o ao mesmo leitor USB.
2. Anexe o leitor ao WSL2 com `usbipd attach --wsl --busid 3-2`, usando o BUSID atual exibido por `usbipd list` (ele pode mudar).
3. No Ubuntu, execute `lsblk -p -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS` e confirme o cartão de 256 GB. Não assuma que ele continua sendo `/dev/sde`.
4. Confirme que as duas partições estão identificadas como `linux` (ext4) e `HOME` (vfat), e que nenhuma delas está montada.
5. Entre na pasta extraída do pacote e valide os arquivos:

```bash
sha256sum -c SHA256SUMS.txt
```

6. Identifique novamente o nome do disco inteiro (ex.: `/dev/sde`) e execute:

```bash
sudo bash ./apply-panel1-kernel.sh /dev/sdX
```

Substitua `/dev/sdX` pelo disco inteiro identificado. Leia com atenção a identificação e o tamanho impressos. O script só prossegue quando você digitar exatamente `INSTALL-GA36-A33-PANEL1`.

7. Ao terminar, use `sync`, desconecte o USB do WSL e ejete o cartão com segurança no Windows. Insira-o no slot TF1/OS do console desligado e teste.

## Voltar ao kernel que estava no cartão antes desta correção

O caminho do backup novo será mostrado pelo instalador. Para restaurar apenas os setores de boot que estavam no cartão antes da troca, execute no WSL:

```bash
sudo bash ./restore-pre-panel1-kernel.sh /dev/sdX ./backup-before-panel1-AAAA...
```

Use o nome de backup exato mostrado pelo instalador. Esta restauração também preserva rootfs, HOME e MBR.

## Backup anterior da instalação Panel 2

Não apague a pasta `backup-before-panel2-...` que foi criada pela instalação anterior. Ela contém a cópia integral pré-Panel2 das partições linux/HOME e da área de boot. O rollback completo anterior continua sendo uma opção de recuperação separada caso seja necessário.

## Limites do teste

O CI testa gravação, leitura de volta, preservação byte a byte das partições/MBR e restauração da área de boot em um disco virtual esparso de 256 GB. Isso não substitui o teste físico do LCD. A confirmação final de compatibilidade do Panel 1 depende da inicialização no console real.
