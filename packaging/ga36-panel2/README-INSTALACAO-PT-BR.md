# GoodLuckOS — GA36-MB A33 Gecko / Panel 2
## Pacote de atualização para o microSD de 256 GB

**Pacote:** rootfs Buildroot 2026.11 + HOME + kernel Linux 7.3.8 / A33 / Panel 2  
**Destino previsto:** cartão experimental de 256 GB com layout GoodLuckOS já existente.

> Este ZIP é um atualizador para o cartão preparado. Não é uma imagem para Rufus/Etcher e não recria a tabela de partições.

## O seu cartão de 256 GB

O layout esperado é o que já foi reconhecido no Ubuntu/WSL2:

| Partição | Sistema de arquivos | Tamanho inicial | Uso |
|---|---|---:|---|
| 1 — linux | ext4 | 384 MiB | Sistema operacional |
| 2 — HOME | FAT/VFAT | 512 MiB | Jogos, ROMs, saves e configurações |
| Restante | Não alocado inicialmente | cerca de 255 GB | Será incorporado à HOME após o primeiro boot |

Os inícios das partições são preservados: linux começa em 128 MiB e HOME em 512 MiB. O instalador verifica esse layout antes de escrever qualquer coisa. Ele também exige capacidade física de pelo menos 200 GB, de modo que o cartão original de 64 GB não seja aceito.

## Segurança e o que o instalador altera

O cartão original/funcional deve permanecer fora do leitor. Use somente o microSD experimental de 256 GB.

O instalador:
1. Confere que o destino é um disco inteiro de pelo menos 200 GB, com exatamente duas partições no layout esperado.
2. Cria uma cópia da partição linux e da área reservada de boot no computador, dentro de uma pasta backup-before-panel2-....
3. Salva os arquivos de HOME que serão substituídos.
4. Substitui o conteúdo da partição linux pelo novo rootfs.
5. Mescla os arquivos de home.tar na HOME sem formatá-la e sem apagar ROMs, BIOS ou saves que não façam parte do overlay.
6. Grava o kernel Android boot no offset reservado do disco (setor 172032), verifica a gravação e sincroniza.

**Não altera a tabela de partições, não formata a HOME, não aumenta partições e não mexe no espaço não alocado.** Se houver falha durante a atualização, o script tenta restaurar automaticamente rootfs, área de boot e arquivos HOME sobrepostos usando o backup recém-criado.

O backup local fica no computador, não no microSD. Preserve essa pasta até validar o console.

## Preparar o Ubuntu WSL2

O procedimento usa o Ubuntu WSL2 que já foi usado para reconhecer o leitor GEMBIRD. Conecte o leitor USB ao WSL com o usbipd como anteriormente; não conecte o microSD original.

No PowerShell como Administrador:
~~~powershell
usbipd list
usbipd attach --wsl --busid SEU_BUSID
~~~
Se o leitor ainda não estiver vinculado, use usbipd bind --busid SEU_BUSID antes do attach.

No Ubuntu:
~~~bash
lsblk -p -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS
~~~
Identifique o disco de aproximadamente 256 GB. O instalador mostrará novamente o disco, o modelo, o tamanho e as partições antes de pedir a confirmação.

## Instalação

1. Baixe e extraia este ZIP para uma pasta no disco do computador, **não** para o microSD.
2. Abra o Ubuntu WSL2 e entre na pasta extraída. Exemplo:
   ~~~bash
   cd /mnt/c/Users/SEU_USUARIO/Downloads/GA36-GoodLuckOS-A33-Gecko-Panel2
   ~~~
3. Confira os arquivos:
   ~~~bash
   ls
   sha256sum -c SHA256SUMS.txt
   ~~~
   Todos os arquivos devem mostrar OK.
4. Identifique o disco novamente:
   ~~~bash
   lsblk -p -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS
   ~~~
   Use o disco inteiro (exemplo /dev/sde), nunca uma partição como /dev/sde1.
5. Execute, substituindo pelo nome confirmado do disco de 256 GB:
   ~~~bash
   sudo bash ./install-ga36-panel2.sh /dev/sdX
   ~~~
6. Leia a identificação exibida. Confirme que é o microSD de 256 GB, que há uma partição linux/ext4 e outra HOME/vfat. Se qualquer dado não bater, não confirme.
7. Digite exatamente:
   ~~~
   INSTALL-GA36-256GB-PANEL2
   ~~~
8. Aguarde a mensagem **INSTALAÇÃO DO PACOTE CONCLUÍDA**. Não retire o cartão durante a cópia. A pasta de backup ficará no mesmo diretório do pacote.
9. Ejete o cartão com segurança e faça o primeiro teste no console.

Se aparecer erro de validação antes da confirmação, o script ainda não escreveu nada no cartão. Se ocorrer uma falha durante a instalação, aguarde a tentativa de restauração automática e guarde a mensagem e a pasta de backup.

## Expandir a HOME para usar os 256 GB

O cartão continuará com a partição HOME de 512 MiB após a instalação. Isso é intencional: o instalador não modifica a tabela de partições.

Depois que o GoodLuckOS iniciar corretamente:
1. Abra o menu Puppy.
2. Entre em **System**.
3. Escolha **Resize Home**.
4. Confirme a operação e aguarde o console reiniciar.

O utilitário existente no GoodLuckOS faz backup do conteúdo atual de HOME, amplia a partição 2 até o final do cartão, recria o FAT32 e restaura os arquivos. **Faça essa expansão antes de copiar muitos jogos/ROMs**: o sistema usa uma área temporária de memória para guardar o conteúdo durante a recriação. Na sessão anterior, sua HOME tinha apenas alguns MiB usados, por isso é o momento mais seguro para expandir.

Depois da expansão, a HOME deverá ocupar praticamente todo o espaço restante do microSD. O sistema continuará separado na partição linux de 384 MiB. Não redimensione nem formate a partição linux.

## Se o novo sistema não iniciar: restaurar o backup

1. Desligue o console e retire o microSD experimental.
2. Conecte-o novamente ao Ubuntu WSL2 pelo usbipd.
3. Entre na mesma pasta do pacote e confira o disco inteiro de 256 GB:
   ~~~bash
   lsblk -p -o NAME,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS
   ~~~
4. Execute com o nome correto do disco:
   ~~~bash
   sudo bash ./rollback-ga36-panel2.sh /dev/sdX
   ~~~
5. Confira o destino e digite:
   ~~~
   RESTORE-GA36-BACKUP
   ~~~

O rollback restaura o rootfs e toda a área de boot que foi salva antes da instalação; também repõe os arquivos HOME que foram substituídos pelo overlay. Não altera a tabela de partições nem apaga ROMs e saves que não faziam parte do overlay.

## Não faça

- Não conecte nem selecione o cartão original de 64 GB.
- Não use Rufus, Balena Etcher ou Win32DiskImager neste ZIP.
- Não formate, crie, apague ou redimensione partições manualmente.
- Não selecione /dev/sdX1; o instalador recebe o disco inteiro.
- Não aceite qualquer solicitação do Windows para formatar volumes ext4.
- Não retire o microSD enquanto o instalador ou o Resize Home estiver em execução.
- Não descarte o backup antes de validar o primeiro boot, controles, imagem, áudio e RetroArch.

## Componentes e proveniência

- Rootfs + HOME: workflow #37, run ID 49770105439, commit 11eb3be73df2959bb629f2aa06799bb1cf7838e4.
- Kernel: workflow #4, run ID 48781921740, commit f9320d961213d448e3af7038d440b0186d76a911.
- Variante: GA36-MB A33 Gecko.
- Kernel: Linux 7.3.8, boot image A33 Panel 2.
- Buildroot: 2026.11.
- O GA36 Control Center permanece independente e não está incluído neste pacote.
- A quantidade de RAM não foi alterada para 1 GB.

**Aviso:** o sucesso do workflow e os testes de integridade não substituem o teste físico no console. O Panel 2 é uma configuração experimental; mantenha o cartão funcional original preservado.
