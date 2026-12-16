
# GoodLuckOS — GA36-MB A33 Gecko / Panel 2
## Pacote atualizador para o microSD experimental de 256 GB

**Componentes:** rootfs Buildroot 2026.11 + HOME + kernel Linux 7.3.8 / Allwinner A33 / Panel 2.  
**Destino:** microSD experimental de 256 GB já preparado com a estrutura de partições GoodLuckOS.

> Este ZIP é um atualizador do cartão existente. Não é uma imagem .img para Rufus/Etcher e não cria nem substitui a tabela de partições ou o bootloader.

## 1. Layout esperado do cartão

O instalador confere o mesmo desenho registrado quando o cartão de 256 GB foi reconhecido no Ubuntu/WSL2:

| Partição | Formato | Tamanho inicial | Início | Uso |
|---|---|---:|---:|---|
| 1 — linux | ext4 | 384 MiB | 128 MiB | Sistema operacional |
| 2 — HOME | FAT/VFAT | 512 MiB | 512 MiB | Configurações, ROMs, saves e dados do usuário |
| Espaço restante | Não alocado | aproximadamente 255 GB | após a HOME | Será incorporado à HOME depois da validação do primeiro boot |

A tabela deve ser MBR/DOS e conter exatamente essas duas partições. O instalador exige capacidade de pelo menos 200 GB, para recusar o cartão original de 64 GB. Também verifica os rótulos linux e HOME, os formatos, os inícios e os tamanhos mínimos.

**Não formate nem recrie as partições.** O instalador não altera a tabela MBR e não redimensiona a HOME.

## 2. O que será atualizado e o que será preservado

O instalador:

1. Valida os arquivos do pacote por SHA-256.
2. Confere que o destino é um disco inteiro de pelo menos 200 GB, com o layout MBR/linux/HOME esperado.
3. Cria no computador uma cópia bruta integral da partição linux, da partição HOME e da região reservada de boot.
4. Registra a tabela de partições e os tamanhos originais no backup.
5. Substitui o conteúdo da partição linux pelo rootfs Buildroot 2026.11.
6. Mescla os arquivos do pacote na HOME, sem formatar a partição e sem apagar ROMs, BIOS ou saves que não estejam sendo substituídos pelo pacote.
7. Grava a imagem de kernel A33 Panel 2 no offset de boot já utilizado pelo projeto.
8. Confere novamente o kernel gravado e compara a tabela MBR com a cópia anterior.

A pasta de backup fica no computador, ao lado do instalador, com nome backup-before-panel2-.... O backup inclui a HOME inteira, de modo que o rollback pode repor até arquivos que tenham sido criados ou removidos durante uma instalação incompleta.

**O cartão original de 64 GB não é aceito pelo instalador.** Mesmo assim, mantenha-o fora do leitor durante toda a operação.

## 3. Aviso sobre Panel 2

O kernel incluído neste pacote é especificamente **A33 Panel 2 / Linux 7.3.8**. É uma variante experimental separada do sistema de arquivos rootfs/HOME. O identificador GA36-MB A33 Gecko confirma a família da placa, mas não identifica sozinho o LCD físico.

Use este pacote apenas no cartão experimental destinado ao teste Panel 2. Se a compatibilidade do painel físico ainda não estiver confirmada, não aplique a atualização no cartão que você usa normalmente. O cartão original deve continuar guardado.

O pacote não força a memória para 1 GB e não inclui o GA36 Control Center; esse projeto continua independente.

## 4. Preparar o Ubuntu WSL2 no Windows

O procedimento usa o Ubuntu WSL2 e o usbipd-win já utilizados para reconhecer o leitor GEMBIRD.

1. Conecte somente o leitor USB ao computador. Não coloque o cartão original de 64 GB.
2. Abra o PowerShell como Administrador.
3. Confira o leitor:

   ~~~powershell
   usbipd list
   ~~~

4. Identifique o BUSID do leitor GEMBIRD e conecte-o ao WSL:

   ~~~powershell
   usbipd attach --wsl --busid SEU_BUSID
   ~~~

   Se o Windows informar que o leitor ainda não está vinculado, execute antes:

   ~~~powershell
   usbipd bind --busid SEU_BUSID
   ~~~

5. Abra o Ubuntu WSL2 e confira os discos:

   ~~~bash
   lsblk -p -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS
   ~~~

   O nome do dispositivo pode mudar entre conexões. Não suponha que será /dev/sde.

## 5. Instalação — somente depois de baixar o ZIP aprovado

1. Baixe o ZIP publicado pelo GitHub Actions e extraia-o para uma pasta no disco do computador, por exemplo, em Downloads. Não extraia o ZIP para o microSD.
2. No Ubuntu, entre na pasta extraída. Exemplo:

   ~~~bash
   cd /mnt/c/Users/SEU_USUARIO/Downloads/GA36-GoodLuckOS-A33-Gecko-Panel2
   ~~~

3. Confira se os arquivos estão íntegros:

   ~~~bash
   sha256sum -c SHA256SUMS.txt
   ~~~

   Todos devem terminar com OK. Se algum arquivo falhar, pare.

4. Identifique novamente o cartão:

   ~~~bash
   lsblk -p -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS
   ~~~

   Escolha o disco inteiro de aproximadamente 256 GB, como /dev/sde. **Não selecione uma partição**, por exemplo /dev/sde1.

5. Execute o instalador, substituindo /dev/sdX pelo nome do disco confirmado:

   ~~~bash
   sudo bash ./install-ga36-panel2.sh /dev/sdX
   ~~~

6. Leia a identificação que aparece na tela. Confirme o tamanho, o modelo, a partição linux/ext4 e a partição HOME/vfat. Se houver qualquer divergência, não confirme.
7. Para autorizar, digite exatamente:

   ~~~text
   INSTALL-GA36-256GB-PANEL2
   ~~~

8. Aguarde a mensagem INSTALAÇÃO DO PACOTE CONCLUÍDA. Não retire o cartão durante a operação.
9. Guarde a pasta de backup gerada no computador. Ejete o cartão com segurança e faça o primeiro teste no console.

O instalador precisa de espaço livre no computador para guardar as cópias integrais das partições e da região de boot. Se o espaço for insuficiente, ele interrompe antes de modificar o cartão.

## 6. Primeiro boot e expansão da HOME

**Não execute Resize Home imediatamente após instalar.** Primeiro valide no console:

- inicialização e imagem da tela;
- controles e analógicos;
- áudio dos alto-falantes e fone;
- menu Puppy;
- RetroArch e os emuladores;
- leitura e gravação de saves.

Depois que esses testes estiverem aprovados, abra:

**Puppy → System → Resize Home**

O utilitário do sistema amplia a partição 2 para ocupar o espaço não alocado do cartão. Ele faz uma cópia temporária do conteúdo da HOME, redimensiona a partição, recria o FAT32 e restaura os arquivos.

Faça essa expansão antes de copiar muitos jogos. O /tmp do sistema tem espaço temporário limitado; a HOME estava praticamente vazia quando foi reconhecida anteriormente, portanto é mais seguro expandir antes de adicionar grandes quantidades de dados.

**Importante:** depois de executar Resize Home, a geometria da partição HOME deixa de ser a inicial. O rollback deste pacote exige que os tamanhos e a tabela de partições continuem iguais aos do backup. Portanto, não expanda a HOME enquanto ainda houver possibilidade de precisar do rollback simples.

## 7. Se o sistema não iniciar: rollback

Use o rollback antes de executar Resize Home:

1. Desligue o console e retire o microSD experimental.
2. Conecte o leitor ao Ubuntu WSL2 pelo usbipd.
3. Entre novamente na pasta do pacote e identifique o disco de 256 GB:

   ~~~bash
   lsblk -p -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS
   ~~~

4. Execute com o nome do disco inteiro:

   ~~~bash
   sudo bash ./rollback-ga36-panel2.sh /dev/sdX
   ~~~

5. Confira o destino e digite exatamente:

   ~~~text
   RESTORE-GA36-BACKUP
   ~~~

O rollback verifica a identidade e o tamanho do cartão, a geometria das partições e os checksums do backup. Em seguida restaura a partição linux, a HOME completa e a área reservada de boot. A tabela MBR não é gravada.

Se a tabela ou os tamanhos das partições tiverem sido alterados, o rollback automático recusa a operação em vez de arriscar gravar dados no lugar errado.

## 8. Não faça

- Não conecte nem selecione o cartão original de 64 GB.
- Não use Rufus, Balena Etcher ou Win32DiskImager com este ZIP.
- Não formate, crie, apague ou redimensione partições manualmente.
- Não selecione /dev/sdX1; o instalador recebe o disco inteiro.
- Não aceite solicitações do Windows para formatar volumes ext4.
- Não retire o microSD durante a instalação ou o Resize Home.
- Não apague o backup antes de validar o console.
- Não execute Resize Home antes de decidir que não precisará do rollback.

## 9. Proveniência

- Rootfs + HOME: workflow #37, run ID 49770105439, commit 11eb3be73df2959bb629f2aa06799bb1cf7838e4.
- Kernel: workflow #4, run ID 48781921740, commit f9320d961213d448e3af7038d440b0186d76a911.
- Hardware alvo: GA36-MB A33 Gecko.
- Kernel: Linux 7.3.8 / Panel 2.
- Buildroot: 2026.11.
- O pacote não altera a declaração de RAM para 1 GB.
- O GA36 Control Center não está incluído.

O teste automatizado no GitHub usa uma imagem de disco esparsa de 256 GB. Ele não toca em cartões físicos e não substitui a validação final no console.
