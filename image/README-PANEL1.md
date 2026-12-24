# GoodLuckOS — GA36-MB A33 Gecko / Panel 1

Imagem de teste para GA36-MB A33 Gecko com painel Panel 1.

## Componentes
- Base oficial GoodLuckOS A33 Panel 1, mantendo MBR e geometria original.
- Bootloader recuperado do prefixo stock oficial GA36-MB A33 Gecko.
- Kernel Linux 7.3.8 e Device Tree ga36mb-a33-panel1.dtb, com alimentação VBUS do OTG ligada ao regulador AXP223 (`reg_drivevbus`).
- Rootfs Buildroot 2026.11 e HOME do mesmo commit.
- Mesa 26.2.8 Lima + Softpipe integrada isoladamente em /opt/goodluckos-gpu.
- RetroArch padrão preservado; atalho experimental separado para Lima.
- Diagnóstico EGL/GLES para Lima e Softpipe.

## Limitações
A entrada `System > Resize HOME Partition` é incluída no menu Puppy. O diretório de solicitação em `/etc/player-flags` pertence ao usuário `player`, permitindo criar e cancelar o pedido pelo aplicativo sem conceder privilégios gerais. O script de expansão só é executado pelo init do sistema como root no próximo boot.
As verificações estáticas não provam que Lima inicialize na GPU física. A aceleração Mali-400, LCD, áudio, controles, estabilidade e temperatura ainda exigem teste no console. Softpipe é renderização por CPU.
A imagem de instalação é pequena e mantém inicialmente a partição HOME reduzida. **Para cumprir o requisito de pelo menos 230 GB acessíveis pelo Windows, é obrigatório expandir a HOME no primeiro boot.** Abra `System > Resize HOME Partition`, confira o espaço indicado, escolha `Do It` e aguarde o console reiniciar. A expansão usa `fatresize`/libparted para ampliar a partição e o FAT32 em lugar, preservando os arquivos existentes: não executa `mkfs`, não apaga HOME para restaurar uma cópia e não depende de backup temporário em RAM. Em um cartão nominal de 256 GB, a rotina valida que HOME exponha pelo menos 230 GiB (aproximadamente 247 GB decimais), para que o Explorador de Arquivos do Windows mostre pelo menos cerca de 230 GB; se não atingir esse limite, registra falha em `/var/log/resize-home.log` em vez de declarar sucesso. Mantenha o console alimentado e não remova o microSD durante a operação. Execute Resize HOME no primeiro boot, antes de copiar ROMs ou arquivos grandes. A configuração de RAM não é forçada para 1 GiB.

## Extração do pacote no Windows 10

O artefato de download contém a imagem como `.img.gz` para reduzir o tamanho da transferência.

1. Baixe o artefato do GitHub Actions e extraia o ZIP externo para uma pasta.
2. Deixe juntos nessa pasta o arquivo `.img.gz`, os dois arquivos de checksum e os arquivos `EXTRAIR_IMAGEM.*`.
3. Dê dois cliques em **EXTRAIR_IMAGEM.bat**.
4. Aguarde a extração. O script confere o hash do arquivo compactado e da imagem bruta.
5. Ao terminar, deve aparecer `goodluckos_ga36mb_a33_gecko_panel1.img` na mesma pasta. É esse arquivo `.img` que será gravado no cartão.

Não grave o arquivo `.img.gz` diretamente no microSD. Se a conferência SHA-256 falhar, não use a imagem.

## Instalação — somente no cartão de teste
1. Guarde o microSD original de 64 GB e mantenha-o fora do leitor.
2. Use somente o microSD novo de 256 GB.
3. Grave a imagem `.img` com **balenaEtcher** (download oficial: https://etcher.balena.io/). **Não use Rufus**: esta é uma imagem de disco Linux embarcado para o R36S/A33, não uma mídia de instalação de PC; o Rufus pode recusá-la como “Imagem não suportada”.
4. No balenaEtcher, selecione **Flash from file** e escolha o arquivo `.img` extraído.
5. Em **Select target**, escolha cuidadosamente o microSD novo de 256 GB e confira a capacidade. O Etcher apagará todo o conteúdo do cartão.
6. Clique em **Flash** e aguarde a gravação e a verificação terminarem. Não grave o arquivo `.img.gz`.
7. Ejete com segurança pelo Windows. Se o Windows pedir para formatar alguma partição, clique em **Cancelar**.
8. Com o console desligado, insira o cartão experimental e teste o boot.
9. No primeiro boot, abra `System > Resize HOME Partition`, confirme `Do It` e aguarde a reinicialização. Esta etapa é indispensável: ela expande a partição FAT32 `HOME` para ocupar o espaço restante do cartão e deve deixá-la com mais de 230 GB no Explorador do Windows em um microSD nominal de 256 GB. A ferramenta expande o FAT32 em lugar, sem formatar nem recriar HOME.
10. Depois do redimensionamento, desligue o console e ejete o cartão com segurança. Ao conectá-lo ao Windows, a partição `HOME` deverá aparecer com mais de 230 GB. O Windows pode mostrar também uma pequena partição Linux desconhecida: **cancele qualquer pedido para formatá-la**.

A geometria inicial mantém a estrutura GoodLuckOS: reserva de bootloader, partição Linux a partir de 128 MiB e HOME a partir de 512 MiB. O utilitário `Resize HOME Partition` altera a tabela de partições no próprio cartão e estende a HOME FAT32 até o fim da capacidade detectada.

## Ejeção segura
No Windows, feche o gravador e janelas do cartão, use Remover hardware com segurança/Ejetar e espere a confirmação antes de remover o leitor. No WSL, desmonte todos os volumes Linux montados, execute sync e depois destaque o dispositivo USB pelo usbipd. Não use wsl --shutdown como substituto da desmontagem.

Nunca conecte nem grave no cartão original.

A origem do prefixo de boot é o dump público GA36-MB A33 Gecko com hash SHA-256 conferido e script.bin validado contra o identificador da variante Gecko. A imagem mantém o setor MBR da base A33 Panel 1 e restaura os setores reservados de boot do dump stock; não exige leitura ou escrita no cartão original do usuário.


## Seleção do driver gráfico

A imagem oferece três perfis globais. O padrão inicial é **Stock**, para preservar a inicialização segura do GoodLuckOS.

1. Abra **System > System Settings**.
2. Em **Graphics Driver**, escolha Stock, Lima (aceleração experimental da Mali-400) ou Softpipe (renderização por CPU).
3. Pressione **Apply GPU Profile and Reboot** e confirme.
4. O perfil passa a valer para os aplicativos iniciados depois da reinicialização. O launcher Puppy permanece sempre no ambiente Stock, para que uma falha em um perfil experimental não impeça a abertura da interface. O RetroArch normal segue o perfil selecionado; a entrada explícita **RetroArch (Lima Experimental)** sempre força Lima.

**Recuperação sem terminal:** o perfil fica salvo em `.local/share/goodluckos/gpu-driver-profile.txt` na partição HOME. Se um perfil experimental causar falhas em aplicativos, conecte o microSD ao Windows, abra HOME, edite esse arquivo para conter somente `stock`, salve, ejete com segurança e reinicie o console. O launcher permanece isolado do perfil experimental.


## USB OTG — correção de VBUS

A PHY USB0 usa `usb0_vbus_power-supply` para detecção e `usb0_vbus-supply`
para acionar a alimentação de 5 V quando o conector entra em modo host.
A ausência da segunda ligação pode gerar `VBUS_ERROR in a_wait_vrise` no
MUSB. A compilação verifica a presença do phandle no DTB Panel 1 final.


### USB OTG / VBUS no A33

O Device Tree A33 mantém o vínculo `usb0_vbus-supply` com `reg_drivevbus` e habilita `x-powers,drive-vbus-en` no AXP223. O build verifica as duas propriedades no DTB Panel 1 já compilado. A validação de software não substitui o teste físico de alimentação VBUS e periféricos USB no console.
