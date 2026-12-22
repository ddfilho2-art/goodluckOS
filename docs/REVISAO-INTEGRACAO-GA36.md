# Revisão integrada — GA36-MB A33 Gecko / Panel 1

**Data:** 22/12/2026  
**Branch de trabalho:** `integration/ga36-suite-next`  
**Objetivo:** revisar a coerência entre kernel, Device Tree, Buildroot, Mesa, GStreamer, Control Center, HOME e imagem final.

## 1. Escopo da revisão

A aprovação de cada compilação isolada não é suficiente. A revisão considera a cadeia completa de execução:

`menu Puppy → launcher HOME → Control Center → suíte de diagnóstico → probes/benchmarks → relatório TXT`

Também verifica a cadeia de instalação:

`Buildroot + kernel + Device Tree + HOME → imagem → verificação das partições`

## 2. Verificações de integração

| Área | Verificação exigida |
|---|---|
| Kernel | Linux 7.3.8, Lima, Cedrus e dependências V4L2 em built-in |
| Device Tree | nó de vídeo A33 presente e não desabilitado; DTB Panel 1 |
| Mesa | bibliotecas e driver DRI Lima no prefixo isolado; Softpipe separado |
| EGL/GLES | identidade real do renderer, pixel readback, shader alpha e desenho off-screen |
| GStreamer | qtdemux/MP4, H.264 parser, appsink, conversor, V4L2 stateless e OpenH264 |
| Vídeo | mesmo clipe H.264 baseline para hardware e CPU; EOS e cobertura mínima de 95% |
| GUI | botão único, processo filho, progresso por etapa e interface aberta |
| HOME | scripts executados via shell; binários copiados para /tmp por causa do FAT32 |
| Relatório | TXT em `/home/player/GA36-diagnostics.txt`, logs por etapa e métricas JSONL anexadas |
| Imagem | verificar executáveis e arquivos reais dentro das partições Linux e HOME |

## 3. Reforços feitos durante a revisão

- O benchmark de vídeo não aprova um decoder que entrega apenas alguns quadros: exige fim de fluxo e cobertura mínima de 95% do total esperado.
- O appsink não descarta quadros intencionalmente durante a medição.
- As métricas dos dois decoders são incluídas no TXT, e falha ao gravar JSONL torna o teste uma falha explícita.
- A suíte testa a capacidade de escrita em HOME antes de iniciar e verifica novamente o relatório ao final.
- O teste EGL off-screen confere o pixel renderizado; ausência de erro GL, sozinha, não basta.
- O Control Center enumera todos os nós DRM, inclusive render nodes.
- A prévia de relatório é limitada ao trecho final para não sobrecarregar a interface.
- A revisão dos artefatos confere os plugins GStreamer no rootfs, a arquitetura ARM dos binários, o perfil do vídeo e os arquivos dentro do HOME.
- A telemetria Lima também fecha a janela de contagem antes do suspend e reinicia a base temporal após o resume, inclusive quando o dispositivo não tem tabela OPP.
- A construção da imagem verifica também o conteúdo já gravado nas duas partições, e não apenas os arquivos de entrada do empacotamento.

## 4. Baseline e comparação

O instalador HOME de baseline não instala kernel, rootfs, Mesa nem GStreamer. Ele coleta o estado do sistema atual. Recursos ausentes devem aparecer como `SKIP`, nunca como aprovação.

A imagem integrada usa o mesmo aplicativo e probe EGL, adicionando o benchmark de vídeo. Após a instalação, a mesma bateria será repetida e os relatórios comparados.

## 5. Critérios de aprovação final

1. Buildroot, kernel e empacotamento concluem sem erro.
2. Artefatos e checksums são verificados.
3. Plugins, bibliotecas, executáveis ARM e arquivos HOME estão presentes.
4. A imagem passa pela verificação de MBR, bootloader, kernel, DTB, ext4, FAT e conteúdo das partições.
5. O diff completo passa por nova revisão após a compilação, procurando incompatibilidades de ABI, dependências, caminhos, permissões, inicialização e limpeza de recursos.
6. Só então o pacote é entregue para validação física.

## 6. Limites conhecidos

A compilação não prova aceleração Mali-400, estabilidade do painel, áudio, controles ou decodificação Cedrus real. Esses pontos exigem execução no console. A HOME do cartão nominal de 256 GB é expandida no primeiro boot pela ferramenta gráfica; o README deve continuar destacando essa etapa para atingir mais de 230 GB acessíveis no Windows.

**Estado durante a revisão:** o job de kernel do run #162 terminou com sucesso; o job Buildroot ainda estava em execução. Nenhum teste físico foi declarado aprovado.


## Nota de validação do workflow

A asserção de duração do clipe foi corrigida para manter a etapa YAML válida. A próxima execução deve validar novamente os jobs completos de Buildroot, kernel, HOME e imagem; não considerar as tentativas sem jobs como aprovação.


## Estado do workflow de compilação

As tentativas #163 a #166 encerraram antes de criar jobs. Para não tratar esse problema de CI como erro de código, a definição de workflow foi restaurada para a versão que iniciou corretamente o run #162. As verificações adicionais de artefatos ficam registradas nesta revisão e serão conferidas na saída real da compilação. O código endurecido nesta revisão ainda precisa passar por uma compilação nova.


## Preservação da versão de kernel

A versão candidata foi alinhada ao kernel que já está funcionando no console: Linux v7.3.8. A comparação entre as árvores upstream v7.2.9 e v7.3.8 confirmou que `lima_devfreq.c`, `lima_devfreq.h` e `lima_drv.c` são idênticos, portanto o patch de telemetria Lima pode ser aplicado sem adaptação. Os patches MUSB e ASoC também são idênticos entre os ramos de recuperação e integração. O patch AXP20x foi substituído pela variante específica de v7.3.8, cujo contexto usa `regmap_set_bits`. O driver JD9366, driver do gamepad e DTS Panel 1 são idênticos aos da build de recuperação v7.3.8.


### Métrica de CPU do vídeo

O consumo de CPU passa a ser apresentado em duas escalas: percentual total normalizado pelo número de CPUs online (0–100%) e equivalente de núcleos (pode ultrapassar 100%). Isso evita interpretar 100% de um núcleo como 100% do processador inteiro em um A33 de quatro núcleos.
