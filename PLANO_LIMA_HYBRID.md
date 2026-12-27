# GoodLuckOS GA36-MB A33 Gecko / Panel 1 — diário de integração

## Sequência de desenvolvimento e validação

O baseline de hardware já foi estabelecido pelos testes e relatórios anteriores. Não é necessário instalar ou executar o GA36 Control Center no sistema atual para repetir informações que já conhecemos.

1. Integrar as melhorias diretamente na imagem Panel 1, preservando o kernel funcional Linux 7.3.8.
2. Validar código, dependências, arquitetura ARMv7, permissões, scripts, arquivos e conteúdo das partições pela compilação automatizada.
3. Corrigir falhas encontradas e recompilar o conjunto integrado, sem ciclos de teste manual por componente.
4. Solicitar uma ação física somente quando houver uma dúvida nova que não possa ser resolvida por inspeção do código ou CI — por exemplo, confirmação real de LCD, áudio, controles, aceleração Mali-400 ou Cedrus no console.

O cartão original de 64 GB permanece fora de todos os procedimentos. O cartão de teste de 256 GB será usado somente quando a imagem estiver liberada.

## O que a bateria registra

- Identificação de CPU, kernel, distribuição, RAM, CMA e swap.
- Nós DRM, driver Lima, GPU devfreq e telemetria cumulativa de GPU quando disponível.
- EGL/GLES2 em caminho GBM/surfaceless, Softpipe comparável e capacidade GLES3 separada.
- Testes de shader alpha direto e variante segura, precisão fragment highp e render off-screen.
- Na imagem integrada, decodificação de H.264 pelo V4L2 stateless/Cedrus e por OpenH264/CPU.
- Snapshots antes e depois para identificar mudanças em CMA, dispositivos e mensagens do kernel.

## Interpretação

`PASS`, `FAIL` e `SKIP` são registrados por etapa. Uma etapa ausente não recebe pontuação zero nem é tratada como sucesso. O renderer real do contexto EGL/GLES é registrado para impedir que Softpipe seja confundido com Lima.

O aplicativo é gráfico e permanece aberto durante a bateria. Não abre terminal, não altera frequências, governor, tensões, drivers, kernel ou partições. A validação física continua pendente até a execução no console.


## Artefatos da compilação

O fluxo gera o HOME completo da imagem Panel 1, incluindo o Control Center, os probes EGL/GLES, o benchmark de GPU e os testes H.264/Cedrus e OpenH264. Não é produzido nem exigido um instalador de baseline para o sistema antigo: os dados já conhecidos não serão coletados novamente.


### Correção FAT32/HOME sem permissões de execução
A partição HOME é VFAT montada com `umask=022`, portanto binários nela não mantêm bit executável. O launcher gráfico, o benchmark GPU, o probe EGL e o benchmark de vídeo agora são copiados para `/tmp` (tmpfs executável) antes de iniciar. Scripts de shell em HOME são invocados explicitamente por `/bin/sh`. A entrada `.puppy` não define `TERMINAL`, pois o parser trata qualquer campo não vazio — inclusive `TERMINAL=0` — como modo terminal.


### Progresso real na interface
O arquivo diagnostics-progress.txt transporta percentual + etapa. A interface lê esse estado para atualizar a barra; as etapas SKIP também avançam o progresso e a conclusão chega a 100%, sem barra fixa enganosa.



## Revisão profunda de integração — 22/12/2026

A revisão agora cobre o caminho completo entre os componentes, e não apenas a compilação isolada.

### Caminho de execução auditado

1. Entrada Puppy no menu System.
2. Launcher HOME chama o aplicativo e copia o executável para /tmp, pois HOME é FAT32.
3. Control Center permanece aberto e inicia a suíte de diagnóstico como processo filho.
4. A suíte gera logs por etapa, atualiza o progresso e grava o relatório TXT na raiz de HOME.
5. O runner EGL copia o probe para /tmp e testa Lima/Softpipe sem abrir uma segunda janela.
6. O benchmark GStreamer usa o mesmo vídeo H.264 baseline de 640x480/30 fps para Cedrus e OpenH264.
7. A imagem final é verificada por dentro: executáveis do rootfs, entrada Puppy, scripts e mídia no HOME.

### Correções e reforços incorporados à revisão

- O benchmark de vídeo deixa de considerar sucesso apenas por ter decodificado um quadro: exige EOS e pelo menos 95% dos quadros esperados, sem descarte intencional pelo appsink.
- Métricas de hardware e software (decoder, quadros, cobertura, FPS, estimativa de perdas, CPU e temperatura) passam a ser registradas no TXT.
- A suíte verifica previamente se consegue gravar o relatório e os logs em HOME e acusa erro explícito se o TXT não puder ser criado.
- O teste EGL off-screen passa a validar os pixels renderizados, não apenas a ausência de erro GL.
- O Control Center identifica os drivers de todos os nós DRM (cards e render nodes), evitando esconder o driver Lima atrás do driver de display.
- A prévia do relatório na interface é limitada ao trecho final, evitando carregar um arquivo grande a cada atualização.
- O CI verifica os plugins GStreamer necessários, a arquitetura ARM dos binários, o perfil do vídeo, os arquivos do HOME e os arquivos realmente presentes nas duas partições da imagem.

### Validação do kernel de vídeo

O Device Tree A33 já contém o nó `allwinner,sun8i-a33-video-engine`; ele não declara `status = "disabled"`, portanto é habilitado por padrão. A compilação também verifica os símbolos Cedrus, V4L2 mem2mem, videobuf2 DMA-contig e SRAM. A presença do driver no kernel não comprova que o hardware decodifica corretamente; isso só será confirmado pelo teste V4L2 no console.

### Critérios para liberar a entrega

- Kernel Panel 1, DTB e configurações validados.
- Rootfs compilado e com todos os plugins e binários esperados.
- HOME integrado, Control Center opcional e arquivos de HOME verificados dentro da imagem final; nenhum instalador de baseline separado é exigido.
- Imagem montada e conteúdo das partições verificado.
- Revisão final do diff completo após a compilação, procurando inconsistências de caminho, dependência, permissões, ABI e inicialização.
- Nenhum resultado de aceleração Mali ou Cedrus será marcado como aprovado antes do teste físico.

O run #162 já concluiu com sucesso o job do kernel; o job Buildroot ainda estava em execução durante esta revisão. A validação física permanece pendente. O redimensionamento de HOME para mais de 230 GB no microSD nominal de 256 GB continua sendo uma etapa gráfica de primeiro boot, conforme o README da imagem.


### Preservação do kernel 7.3.8 — revisão de integração (22/12/2026)

A comparação com o ramo `build/ga36-panel1-recovery` confirmou que o kernel instalado/funcional do projeto é Linux v7.3.8. A imagem integrada foi ajustada para preservar essa versão, evitando downgrade para v7.2.9. Os arquivos upstream Lima `lima_devfreq.c`, `lima_devfreq.h` e `lima_drv.c` são byte a byte idênticos entre v7.2.9 e v7.3.8; o patch de telemetria continua aplicável. O patch AXP20x foi trocado pela versão já usada na build v7.3.8. Driver de painel, gamepad e DTS A33 Panel 1 também foram confirmados idênticos.


## Correção crítica do redimensionamento HOME — 22/12/2026

A revisão identificou que a rotina anterior ampliava a partição, executava `mkfs.vfat` e tentava restaurar um tar temporário em `/tmp` (tmpfs de 64 MiB). Essa sequência era desnecessariamente destrutiva e poderia perder arquivos em caso de interrupção ou falha de restauração.

A implementação foi substituída por `fatresize` (libparted), que amplia a partição FAT16/FAT32 e o sistema de arquivos em lugar, sem formatar HOME. O init valida que /home/player esteja montado a partir de /dev/mmcblk0p2, desmonta a partição, executa o redimensionamento, atualiza a tabela de partições no kernel, remonta por fstab e confere a capacidade final. Em cartão nominal de 256 GB, a rotina só declara sucesso se HOME expuser pelo menos 230 GiB (cerca de 247 GB decimais; aproximadamente 230 GB no Windows). Se houver falha após a desmontagem, tenta disponibilizar o filesystem existente somente para leitura; nunca cria um FAT novo.

A compilação passa a incluir parted + fatresize, com verificações estáticas para impedir o retorno acidental de mkfs, tar ou sfdisk à rotina. A nova compilação e a verificação do artefato ainda precisam concluir antes de liberar a imagem para gravação.


### Eliminação da coleta redundante de baseline — 22/12/2026

A etapa de instalar o pacote HOME de baseline e executar o Control Center no sistema antigo foi removida do fluxo de trabalho. O build gera somente o HOME que será integrado à imagem final. O Control Center permanece disponível na imagem como ferramenta opcional de manutenção, mas não é pré-requisito de instalação nem será usado para repetir o inventário já conhecido.


## 2026-12-24 — Falha do launcher ao selecionar Softpipe

- No primeiro teste físico da imagem Panel 1, selecionar Softpipe fez o appd entrar em ciclo de reinício: `starting launcher` seguido de `launcher exited (rc=139)`.
- `139` corresponde à saída por SIGSEGV. A análise do código identificou que `gpu-driver.sh` estava em `/etc/profile.d`, carregado tanto pela sessão de login do Puppy quanto pelas aplicações. Assim, `LD_LIBRARY_PATH`, `GALLIUM_DRIVER=softpipe` e variáveis Mesa eram aplicadas também ao launcher.
- Correção preparada: exigir `GOODLUCKOS_APPLY_GPU_PROFILE=1` para carregar o perfil e fazer o appctl aplicar esse marcador somente no processo da aplicação. O launcher volta a usar o ambiente Stock, preservando o menu mesmo que um teste gráfico falhe.
- Recuperação do cartão já gravado: editar `HOME/.local/share/goodluckos/gpu-driver-profile.txt` pelo Windows e substituir o conteúdo por `stock`; não é necessário regravar a imagem.
- Validação pendente após build e novo teste físico: abrir Puppy com perfil Softpipe selecionado, iniciar/fechar um app de teste, e confirmar retorno ao launcher. Não considerar Softpipe validado até o teste no hardware GA36-MB A33 Gecko.


## 2026-12-24 — Boot parado com MUSB VBUS_ERROR

- Foto do primeiro boot da imagem da execução #209 mostra o kernel depois do pivot_root, criação do zram e inicialização do udev. O erro repetido é `musb-hdrc.2.auto: VBUS_ERROR in a_wait_vrise`, com tentativas na porta 1.
- O aviso FAT de volume não desmontado e a mensagem `resize-home: no request flag - nothing to do` não são, isoladamente, falhas fatais: a segunda é o caminho normal quando o usuário ainda não solicitou expansão. O timestamp de 1970 indica relógio ainda não sincronizado nessa fase inicial.
- Comparação do Device Tree GA36-MB com Device Trees A33 upstream (VStar/OLinuXino e binding da PHY): nosso `&usbphy` já declarava `usb0_vbus_power-supply`, mas omitia `usb0_vbus-supply = <&reg_drivevbus>`. O regulador AXP223 `reg_drivevbus` estava habilitado, porém sem vínculo ao USB0 PHY.
- Correção: ligar `usb0_vbus-supply` a `reg_drivevbus`, mantendo `dr_mode = "otg"` e o GPIO ID, para preservar host OTG e gadget USB. Não rebaixar para `peripheral`, pois isso eliminaria o modo host e dongles USB.
- Regressão adicionada: a imagem de kernel precisa conter o phandle `usb0-vbus-supply` no nó `/soc/phy@1c19400`; o Dockerfile verifica o DTB compilado com `fdtget`, e o workflow verifica a declaração no DTS.
- A imagem #209 não deve ser reutilizada para novos testes. Próxima entrega: imagem integral nova, com kernel, rootfs e HOME reconstruídos no mesmo workflow; não enviar overlay avulso.
- Validação física ainda pendente: confirmar que o MUSB deixa de repetir VBUS_ERROR, que o boot alcança o Puppy e que host OTG/gadget MTP continuam operacionais.


## 2026-12-24 — Rebuild completo após correção USB OTG

- Commit técnico: `082f2d236a468162f1371a47725d35f9bf73428d`.
- A execução de imagem solicitada deve reconstruir kernel 7.3.8 + DTB Panel 1, Buildroot/rootfs, HOME e imagem bruta completa no mesmo workflow.
- Não publicar artefato parcial como entrega. A entrega válida é `goodluckos_ga36mb_a33_gecko_panel1.img.gz` dentro do ZIP do artefato completo, acompanhada de checksums, BUILDINFO e extrator Windows.
- Critérios estáticos: DTB compilado contém `usb0-vbus-supply` no nó `/soc/phy@1c19400`; imagem validada contra base/bootloader; payloads Rootfs e HOME presentes; checksums verificados.
- Teste físico após entrega: boot até Puppy, ausência de ciclo MUSB VBUS_ERROR, USB OTG host com periférico e USB gadget conectado ao PC. A imagem só fica homologada após esse teste.


## 2026-12-24 — Revisão da falha da execução #210 e VBUS AXP223

- A execução #210 falhou na etapa Dockerfile: uma expressão grep foi gravada sem fechamento de aspas, causando `Syntax error: Unterminated quoted string`. A falha era na validação adicionada, não na compilação C do kernel.
- A revisão do Device Tree identificou que o A33 já ligava `usb0_vbus-supply = <&reg_drivevbus>`, mas não habilitava explicitamente o boost de VBUS do AXP223.
- O Device Tree A23 de referência do próprio projeto contém `&axp22x { x-powers,drive-vbus-en; };`. A correção A33 agora replica esse requisito, mantendo o vínculo do regulador no USB PHY.
- A validação do build foi substituída por duas verificações simples sobre o DTB compilado com `fdtdump`: presença de `x-powers,drive-vbus-en` e `usb0_vbus-supply`. Isso evita caminhos de nó hardcoded e expressões shell frágeis.
- Revisão complementar: não alterar o modo OTG nem desabilitar MUSB. Validar a presença das duas propriedades no DTB final antes de montar a imagem completa.
- A correção de compilação não prova que a VBUS física está funcional; o teste de host/periférico USB continua obrigatório no hardware.

## 2026-12-25 — Segunda correção da inicialização USB OTG (PH8)

- O teste físico da imagem anterior ainda mostrou repetição de `musb-hdrc.2.auto: VBUS_ERROR in a_wait_vrise`. Isso demonstra que a ligação do regulador VBUS e a habilitação do boost AXP223, embora necessárias, não foram suficientes.
- Revisão comparativa do Device Tree identificou que o A33 declarava `usb0_id_det-gpios = <&pio 7 8 GPIO_ACTIVE_HIGH>`, mas não aplicava pinctrl explícito ao PH8. O Device Tree A23 de referência configura PH8 como `gpio_in` com `bias-pull-up` e associa esse estado ao `&usbphy`.
- Verificação do kernel Linux v7.3.8: `phy-sun4i-usb.c` obtém o GPIO pelo nome `usb0_id_det`; sem GPIO válido, o driver assume nível alto como fallback. O pino precisa estar muxado e polarizado corretamente para que a leitura represente o estado físico do conector.
- O driver `axp20x-regulator.c` confirma que `x-powers,drive-vbus-en` é suportado para AXP221 e AXP223 e registra o regulador `drivevbus`, mudando o pino N_VBUSEN para saída. Portanto, a habilitação AXP223 e o vínculo `usb0_vbus-supply = <&reg_drivevbus>` permanecem.
- Correção adicional aplicada somente ao Device Tree A33: declarar `usb0_id_det_pin` em PH8 (`gpio_in`, pull-up) e associá-lo ao `&usbphy` por `pinctrl-names`/`pinctrl-0`. Não foi alterado `dr_mode = "otg"`, o kernel MUSB, a configuração gráfica, o painel ou o driver Lima.
- A validação da pipeline foi reforçada para exigir no código A33: definição única do label PH8, função GPIO de entrada, pull-up, pinctrl associado e propriedade AXP223; também mantém a verificação de `usb0_vbus-supply` no DTS compartilhado.
- Commit funcional: `ff9b13aa8c5c71f800b0ab92c80dd324af6128b7`; commit de validação: `20ac6fc94f9909b2a4e0a3c9d2b9088481365bf6`; documentação de polaridade: `9ef7a37a88e500c7066bec5b67001175a1ce90de`.
- Pipeline de imagem completa iniciada: execução #51819730903 (`integration/ga36-suite-next`). Ela recompila kernel/DTB, Buildroot/rootfs, HOME e monta a imagem flashável completa. Não liberar artefatos de kernel isolados.
- Critério físico após a entrega: inicialização sem repetição de VBUS_ERROR, enumeração do USB OTG em host, funcionamento do gadget USB/MTP e preservação do boot Panel 1. A compilação estática não comprova alimentação física de 5 V; isso permanece pendente de teste no aparelho.

## 2026-12-25 — Build completo #51819730903 e auditoria do artefato

- GitHub Actions terminou com sucesso (4/4 jobs): kernel Linux 7.3.8/DTB; Buildroot + Mesa; HOME/diagnósticos; montagem da imagem flashável completa.
- Artefato completo: `goodluckos-ga36mb-a33-gecko-panel1-compressed-image`, 136,667,847 bytes; contém imagem `.img.gz`, checksums SHA-256, BUILDINFO, README de instalação e extratores PowerShell/BAT.
- ZIP baixado e testado integralmente (`unzip -t`: OK); stream gzip validado (`gzip -t`: OK). SHA-256 do `.img.gz` conferido: `398cbae907de2f5fcbbacac02e749e4bb909baaa4da78aa1c30c9fa08adbcca9`.
- Imagem descompactada para auditoria independente: 1,073,741,824 bytes. SHA-256 da imagem bruta confere exatamente com BUILDINFO e arquivo de checksum: `95fb2f933b257444f6a6c7cb2ec06b9a74639e1ca826553ca9aaf173766314b0`. MBR válido (assinatura 55aa); partição Linux ext4 começa em 128 MiB e ocupa 384 MiB; HOME FAT32 começa em 512 MiB e tem 512 MiB na imagem-base, aguardando expansão no primeiro boot do cartão de 256 GB.
- Auditoria direta do DTB extraído do artefato do kernel: PHY `/soc/phy@1c19400` tem `pinctrl-names = "default"`, `pinctrl-0` apontando para o grupo `usb0-id-det-pin`; grupo configura PH8 como `gpio_in` com `bias-pull-up`. O DTB também contém `x-powers,drive-vbus-en` no nó compatível com AXP223.
- Referência do phandle resolvida no DTB: `usb0_vbus-supply` da USB PHY aponta para `/soc/rsb@1f03400/pmic@3a3/regulators/drivevbus`, cujo regulador está `okay`. Portanto, as três partes da correção (ID PH8, enable AXP223 e supply USB0) estão efetivamente no DTB compilado, não apenas no código-fonte.
- Build estático aprovado; validação física continua PENDENTE: boot real, ausência de VBUS_ERROR, host OTG com periférico, gadget/MTP, LCD, áudio, controles e estabilidade. Não declarar USB ou gráficos acelerados homologados antes do teste no console.
- A imagem não foi instalada nem gravada em cartão. O cartão original de 64 GB não foi acessado. O HOME de 256 GB deve ser expandido pelo item `System > Resize HOME Partition` no primeiro boot, antes de copiar arquivos.
- Execução: https://github.com/ddfilho2-art/goodluckOS/actions/runs/51819730903

## 2026-12-25 — Boot sem periféricos externos: instrumentação e recuperação

- O novo teste físico foi feito sem periférico conectado à porta USB OTG. A tela não mostra kernel panic nem VBUS_ERROR; o último trecho visível ocorre depois de `udevd` iniciar e durante a leitura de descritores/strings USB. Portanto, não atribuir a pausa a um dispositivo USB externo.
- Auditoria do rootfs realmente produzido na build #51819730903 confirmou que `rcS` executa todos os serviços `S??*` em série. O serviço Buildroot `S10udevd` chama `udevadm settle --timeout=30` antes de devolver controle a `rcS`. Se uma identificação USB ficar pendente, isso pode atrasar o restante do boot por até 30 segundos.
- A mesma auditoria confirmou que `S30usb-gadget` montava configfs/FunctionFS, iniciava MTP, esperava os endpoints e fazia bind do UDC dentro do próprio `rcS`, antes de `S99appd`. Uma espera ou bloqueio USB nessa etapa podia impedir a abertura da interface.
- Correção: `post-build.sh` reduz o limite de settle do udev para 8 segundos; o overlay fornece `rcS` instrumentado, que grava START/END e código de retorno de cada serviço em `/var/log/boot-sequence.log` e também no kernel log. O post-build torna `rcS` executável.
- Correção USB: `S30usb-gadget start` agora agenda um worker em segundo plano, grava `/var/log/usb-gadget.log`, registra as etapas em `/dev/kmsg`, valida a presença de UDC e limita a espera por descritores FunctionFS a cinco segundos. MTP mantém seu funcionamento normal quando disponível; na ausência de MTP, a configuração continua com serial-only em vez de bloquear o início da interface.
- Correção gráfica: Puppy e `glos-setup` tentam primeiro SDL acelerado e recorrem ao renderer SDL por software quando a criação acelerada falha. `glos-setup` também verifica falha de criação da janela antes de usar o ponteiro.
- Regressões adicionadas no workflow: `sh -n` para `rcS` e `S30usb-gadget`; verificações das duas rotas de fallback SDL; conferência de que o rootfs contém `rcS` executável e `S10udevd` com timeout reduzido.
- A primeira tentativa de edição dessas verificações deixou um comando de workflow incompleto; esse workflow inválido foi descartado e substituído por uma versão restaurada do commit anterior, com as verificações reaplicadas sem substituições de string que alterem o restante do YAML. A build final válida é a execução #51842162677.
- Execução atual: https://github.com/ddfilho2-art/goodluckOS/actions/runs/51842162677. Kernel e Buildroot ainda em execução/validação; não há imagem nova liberada nesta etapa.
- Teste físico permanece pendente após a build: observar se a interface chega ao setup/Puppy e, caso pare, ler `/var/log/boot-sequence.log` e `/var/log/usb-gadget.log` para identificar precisamente o serviço/etapa. A correção não altera o kernel, o DTB USB, o perfil gráfico padrão Stock ou o painel Panel 1.

### Acesso aos diagnósticos sem interface gráfica

Os arquivos de rastreamento agora são espelhados também na raiz da partição FAT32 HOME, já montada antes do `rcS`:
- `/home/player/boot-sequence.log`
- `/home/player/usb-gadget.log`

Se a próxima inicialização ainda parar antes do Puppy, esses dois TXT poderão ser lidos no Windows ao conectar somente o cartão experimental. A mesma informação continua em `/var/log` e no kernel log. O workflow verifica a presença do espelhamento nos scripts antes da compilação.

## 2026-12-25 — Diagnóstico do boot após a correção USB (rc=126)

- Evidência física enviada: o USB/MTP agora conclui. O log mostra FunctionFS descriptors ready, binding gadget to UDC musb-hdrc.2.auto e MTP gadget bound; S30usb-gadget termina com rc=0. A espera anterior na etapa USB foi resolvida.
- A sequência rcS alcança rcS complete; portanto, não é mais um bloqueio do kernel/udev nem uma parada geral do script de inicialização.
- Falha principal identificada: S99appd termina com rc=126 ao chamar /usr/local/bin/appctl start. Na árvore Git correspondente à imagem #51842358103, appctl estava armazenado como modo 100644 (não executável), embora tenha shebang válido e o script de init o execute diretamente. O status 126 é consistente com execução negada por permissão.
- Correção aplicada no branch integration/ga36-suite-next: o mesmo blob appctl foi preservado, mas o modo Git foi corrigido para 100755. O workflow agora também exige test -x rootfs/board/my-device/rootfs-overlay/usr/local/bin/appctl, além de sh -n, para impedir regressão.
- Commit de correção: 55fdd6e4d91fdad6b5acacfd4f18ad2c650fd749. A árvore remota foi consultada após o commit e confirmou appctl como 100755 e o teste de executabilidade presente no workflow.
- Nova compilação integral acionada automaticamente: execução #51869800250. Não reutilizar a imagem anterior para novo teste; aguardar esta build terminar e validar o rootfs antes de gravar.
- Falha secundária: S40alsa retorna rc=99 durante alsactl restore -f /var/lib/alsa/asound.state. O serviço não interrompe rcS, que continua. A causa exata (arquivo de estado ausente/incompatível ou dispositivo ALSA não enumerado) requer o log completo e inspeção do hardware; não alterar às cegas.
- S99triggerhappy termina rc=0 e S99appd é a única falha fatal aparente no trecho final. O rc=126 é a prioridade imediata para recuperar a interface.

## 2026-12-27 — Falha de aplicativos após selecionar Softpipe; isolamento por aplicativo

- Relato físico: ao selecionar Softpipe e abrir Doom, System Settings ou GA36 Control Center, a tela fica preta por instantes e retorna ao menu. O boot e o Puppy iniciam normalmente. Esse comportamento indica que o processo do aplicativo está encerrando/crashando, não uma falha de boot.
- Causa arquitetural confirmada no código: `appctl::spawn()` aplicava `GOODLUCKOS_APPLY_GPU_PROFILE=1` e carregava `gpu-driver.sh` em TODO processo com papel `app`. Isso propagava `GALLIUM_DRIVER=softpipe`, `LIBGL_ALWAYS_SOFTWARE`, `MESA_PREFIX` e especialmente `LD_LIBRARY_PATH` para System Settings, Control Center, jogos e demais aplicações indistintamente.
- Falha de robustez confirmada em `system-settings.cpp`: o código não verificava o retorno de `SDL_CreateWindow` nem de `SDL_CreateRenderer` acelerado e passava um renderer possivelmente nulo aos backends ImGui. Foi adicionado fallback explícito `SDL_RENDERER_SOFTWARE`, limpeza de recursos e mensagens de erro para o log.
- O Control Center já tentava um segundo renderer, mas não exigia explicitamente o backend software. Foi alterado para fallback explícito `SDL_RENDERER_SOFTWARE`, com mensagens de erro SDL registradas pelo launcher em HOME.
- Correção de isolamento: `appctl` não injeta mais o perfil experimental nos aplicativos comuns. Um wrapper opt-in `/usr/local/bin/goodluckos-gpu-run` carrega o perfil persistido somente para comandos explicitamente iniciados por ele. A entrada padrão do RetroArch passa a usar esse wrapper. Chocolate Doom permanece em ambiente Stock porque seu caminho SDL/software não necessita do override Gallium. System Settings, GA36 Control Center, Puppy e comandos de manutenção permanecem Stock.
- O log do último aplicativo não terminal também é copiado para `/home/player/application-last.log`, permitindo recuperá-lo pelo MTP mesmo após reiniciar. O Control Center já mantém `logs/control-center.log` dentro da HOME.
- O workflow foi reforçado para validar sintaxe/permissão do wrapper, ausência de injeção global no appctl, comandos da lista Puppy e presença/permissões do wrapper dentro do rootfs final; valida também a presença do fallback SDL nos dois aplicativos de configuração.
- Essa alteração não muda kernel 7.3.8, DTB PH8/VBUS, painel Panel 1 nem a versão Mesa 26.2.8. Mantém a escolha Softpipe disponível, mas restringe sua aplicação aos programas marcados explicitamente.
- A compilação integral e o teste físico continuam pendentes. Não marcar Doom/RetroArch/Lima/Softpipe como homologados antes de verificar os logs de processo e abrir os aplicativos no GA36-MB A33 Gecko.
