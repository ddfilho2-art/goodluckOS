# Diário técnico — GA36-MB A33 Gecko / GoodLuckOS Panel 1

Última atualização: 22/12/2026

## Objetivo

Conseguir aceleração gráfica funcional e previsível para a Mali-400 (Lima), melhorar a reprodução de vídeo no Allwinner A33 e medir o resultado por uma aplicação gráfica própria. Não alterar o objetivo; evitar mudanças de kernel, clocks, tensão ou partições antes de obter medições confiáveis.

## Base confirmada pelos relatórios do console

- Placa identificada como GA36-MB A33 Gecko; GoodLuckOS Panel 1.
- Kernel 7.2.9-dirty, ARMv7, quatro núcleos lógicos.
- Memória reportada: 505.968 kB (aprox. 494 MiB).
- Swap: 256 MiB; zram reportada nos diagnósticos anteriores.
- GPU: o DRM card0 está vinculado ao driver Lima para Mali-400; card1 é sun4i-drm, o controlador de display.
- O nó renderD128 existe.
- Display ativo: DSI 640×480 a aproximadamente 55,69 Hz.
- Devfreq da GPU: 144/240/384 MHz, governador simple_ondemand; o relatório mostra 144 MHz em repouso.
- CMA: 16 MiB no total e aproximadamente 6,2 MiB livres na amostra.
- dmesg do Lima contém `no regulator (mali) found` e `Failed to register cooling device`. Isso é pendência real de integração do regulador/thermal; não autoriza aumentar tensão ou forçar frequência.
- O kernel não expôs um caminho `load` em devfreq na amostra. Não inferir utilização da GPU apenas pela frequência.

## Releitura do diagnóstico EGL anterior

O resultado antigo não é uma comparação equivalente entre Lima e Softpipe:

1. Lima foi testado no modo GBM/DRM, mas o probe sempre exigia uma superfície EGL pbuffer. Não tentava uma janela GBM com o display sun4i-drm e também não tentava um contexto surfaceless sobre o próprio GBM display.
2. Softpipe foi testado pelo caminho EGL surfaceless, sem usar a mesma rota GBM/DRM.
3. O runner anterior gravava stdout, mas não stderr. Mensagens decisivas do EGL, como o motivo de falha de `eglChooseConfig`, `eglCreatePbufferSurface` ou `eglMakeCurrent`, podiam ficar fora do relatório.

Portanto, o log antigo demonstra que aquele probe não concluiu um contexto Lima com sua combinação de superfície/configuração; não demonstra que o hardware Lima seja incapaz de renderizar. O PASS do Softpipe comprova o caminho de software surfaceless, não o caminho de apresentação KMS.

## Correção em andamento — probe Lima/KMSRO

Commit da correção do probe: `465e983f1fc08e1f833f53ed0e59ed931274943c`.

Commit do runner: `4eaf0278f961699c034d76c84407bbdb85b382ea`.

Mudanças:
- Novo modo GBM window: abrir primeiro `/dev/dri/card1` (sun4i-drm), solicitar XRGB8888 com SCANOUT + RENDERING e criar EGL window surface. Esse é o caminho que exercita Mesa kmsro entre o display engine e o renderizador Lima.
- Novo modo surfaceless GBM para o nó de renderização; usa FBO e readback em vez de depender de pbuffer.
- Pbuffer permanece disponível como teste separado, não como o único modo.
- Comparação Softpipe passa a incluir GLES2 com o mesmo teste de FBO/readback; GLES3 é registrado separadamente como capacidade adicional.
- O runner agora captura stdout e stderr, grava os detalhes de CMA, kernel, DRM e mensagens do Lima.

A compilação de rootfs/overlay que contém esses commits ainda precisa concluir com sucesso. Mesmo com CI aprovado, a execução real no console continua pendente.

## Decisões sobre CMA e memória

Não aplicar `cma=96M` neste momento. O equipamento tem aproximadamente 506 MiB reportados e 16 MiB reservados para CMA; a baixa folga de CMA é uma hipótese plausível, mas ainda não foi isolada como causa. Reservar 96 MiB reduziria a memória disponível para o sistema e emuladores. Primeiro executar o probe corrigido. Se ele provar falha de alocação contígua, preparar um kernel alternativo de teste com reserva menor e progressiva (por exemplo 32 ou 48 MiB), sem substituir o kernel funcional até validar boot, memória e estabilidade.

Não alterar governor, clock de GPU/CPU, tensão ou clock DRAM durante a fase de diagnóstico. Os avisos do regulador Mali precisam ser tratados separadamente e com base no Device Tree/PMIC real.

## Vídeo / Cedrus

- A plataforma A33 tem suporte documentado ao Cedrus V4L2 para decodificação stateless, com planos DRM suportados.
- Ainda não há prova no relatório fornecido de que o kernel em execução criou dispositivos `/dev/video*` e `/dev/media*`, nem de que o plugin userspace correspondente foi instalado.
- A configuração Buildroot atual não declara GStreamer, FFmpeg nem o plugin GStreamer v4l2codecs. Logo, não declarar a decodificação por hardware como ativa.
- A próxima trilha deve adicionar uma aplicação de teste com um clipe H.264 animado conhecido, comparar `v4l2slh264dec` (Cedrus) contra `avdec_h264` (CPU) usando o mesmo arquivo e registrar renderer/decoder real, resolução, FPS, quadros entregues, gaps de PTS, duração e uso de CPU.
- Se Cedrus não aparecer, o relatório deve distinguir claramente ausência de nó de dispositivo, driver não carregado, plugin ausente, falta de permissão e falha de negociação do formato.

## Escalonamento pelo display engine

O A33 tem um frontend de display com escala e suporte a formatos RGB/YUV. Isso pode ajudar a compor ou ampliar uma imagem com custo menor de GPU, especialmente na apresentação de vídeo. É uma trilha separada da renderização 3D Lima e só deve ser usada depois de validar os planos e formatos reais do sun4i-drm. Não anunciar ganho de largura de banda/FPS até medir no console.

## Próximas etapas

1. Concluir a compilação do probe corrigido e verificar o pacote de overlay produzido.
2. Integrar a execução ao GA36 Diagnóstico com janela persistente, etapa atual, tempo decorrido, estado final e relatório TXT na raiz da HOME. Não exigir terminal nem sessão de jogo.
3. Rodar a comparação Lima/Softpipe em GLES2 com o mesmo caminho de superfície quando possível; registrar separadamente KMSRO/GBM window e render-only/surfaceless.
4. Integrar a detecção do Cedrus e o teste de clipe H.264 hardware vs CPU quando a cadeia userspace estiver disponível.
5. Só após medições estáveis avaliar CMA alternativa, plano de escala do display e otimizações de Mesa/SDL.

## Referências técnicas

- Mesa Lima e KMSRO: https://docs.mesa3d.org/drivers/lima.html
- GStreamer V4L2 stateless codecs: https://gstreamer.freedesktop.org/documentation/v4l2codecs/
- Sunxi Cedrus e matriz A33: https://linux-sunxi.org/Sunxi-Cedrus
- Manual A33, Display Engine Front-End: https://dl.linux-sunxi.org/A33/A33%20user%20manual%20release%201.1.pdf#page=321


## Novas oportunidades — otimizações Lima/Mali-400 (22/12/2026)

Os quatro pontos enviados foram auditados. São tecnicamente possíveis, mas têm objetivos diferentes: desempenho, correção visual ou telemetria. Não serão tratados como quatro "tweaks" genéricos nem aplicados sem teste.

### 1. Shader regressions: alpha, transparência e blending

Referência auditada: XCSoar PR #3008 — https://github.com/XCSoar/XCSoar/pull/3008 (merged em 29/09/2026; workaround para Mali-400/Lima e Mesa 25+).

O PR não corrige o driver Mesa. Ele corrige padrões específicos de shaders da aplicação:
- Em shader de inversão, evita atribuir o canal alpha diretamente dentro de um novo vec4; separa a cor e o alpha e combina os vetores por adição.
- No shader que copia alpha da textura e substitui a cor, move a cor constante de um atributo/varying para um uniform.

Decisão para GoodLuckOS:
- Adicionar testes GLES2 específicos para textura com alpha, alpha blending, inversão de cor, alpha vindo da textura e cor constante via uniform.
- Reproduzir primeiro no renderer Lima e comparar com Softpipe, sem vsync e com saída/pixel readback conhecido.
- Se houver falha, aplicar workaround no ponto da aplicação/shader que usa o padrão. Não alterar todo o Mesa com base em um único caso.
- Medir se há ganho de CPU/GPU ou apenas correção visual. A expectativa inicial é compatibilidade/correção; qualquer ganho de desempenho é secundário e precisa de medição.

### 2. NEON em pan_tiling.c

O código `src/panfrost/shared/pan_tiling.c` não é exclusivo do Panfrost: a documentação Mesa confirma que as rotinas de tiling U-interleaved também são usadas pelo Lima e que U-interleaved é o único modo de tiling suportado em Utgard/Mali-400. Referência: https://docs.mesa3d.org/drivers/panfrost/tiling.html

Decisão:
- É um candidato legítimo de otimização de CPU para as conversões linear <-> U-interleaved usadas por texturas/buffers.
- Não presumir ganho em fill-rate, shader performance ou FPS geral: esse código trata conversão/organização de memória na CPU, não o rasterizador Mali.
- Antes de escrever intrinsics NEON, criar microbenchmark ARMv7 para 8/16/32 bpp, tile alinhado/desalinhado, upload/store e readback/load, incluindo formatos comuns e dimensões reais dos emuladores.
- Medir o caminho escalar atual, validar bit-a-bit contra a rotina de referência/teste de tiling e só aceitar a versão NEON se aumentar throughput sem regressão para blocos pequenos.
- Manter fallback escalar para outras arquiteturas e para caminhos/alinhamentos não cobertos. Como ARMv7 NEON não possui gather/scatter genérico, o desenho da otimização deve levar em conta o padrão de acesso; não basta vetorizar o cálculo do índice.

Expectativa: potencial de reduzir custo de cópia/conversão de texturas e pausas em workloads texture-heavy; ganho de FPS global permanece hipótese até medir.

### 3. Uso real da GPU: fdinfo e alternativa de baixo risco

A ideia de fdinfo é válida para telemetria por cliente, mas a primeira implementação upstream de Lima não permaneceu:
- A série Lima fdinfo de março/2023 expunha tempo ativo nos engines GP e PP.
- O patch foi revertido em abril/2023 porque dependia de `drm/scheduler: track GPU active time per entity`, que também foi revertido. Referência: https://lkml.iu.edu/2304.0/02135.html
- O kernel Linux 7.2.9 consultado continua sem `show_fdinfo` no `lima_drv.c`; não reintroduzir o patch antigo sem resolver sua dependência.

Descoberta útil no kernel 7.2.9:
- `lima_devfreq.c` já mantém `busy_time`, `idle_time`, `time_last_update` e `busy_count`.
- `lima_devfreq_get_dev_status()` entrega `busy_time` e `total_time` ao governor simple_ondemand em intervalos de polling de 50 ms e reinicia a janela após cada leitura.
- `lima_pm_busy()` e `lima_pm_idle()` já alimentam esse contador quando trabalhos GPU começam e terminam.

Decisão:
- Primeira etapa: expor contadores cumulativos read-only de busy/total do dispositivo (sysfs ou debugfs bem definido), mantendo intacta a medição do governor. O benchmark calculará a utilização por delta entre amostras, sem depender de frequência como proxy.
- Essa métrica será global — informa se a GPU está ocupada, mas não qual processo/engine a está usando.
- Segunda etapa opcional: instrumentação per-client GP/PP usando timestamps scheduled/finished dos jobs no Lima. A saída deverá distinguir GP e PP e não será chamada de utilização total sem tratar a capacidade de dois PP do Mali-400MP2.
- A saída fdinfo, se implementada, seguirá o formato DRM `drm-driver`, `drm-client-id` e `drm-engine-*` documentado pelo kernel.

Este item não aumenta FPS diretamente; aumenta a qualidade do diagnóstico e permite identificar se o jogo está usando Lima, se está limitado pela GPU ou se está apenas no Softpipe/CPU.

### 4. Precisão highp / FP16

A documentação oficial de Lima é explícita:
- Fragment shaders usam em geral FP16; declarar `highp` não cria precisão FP32.
- Inteiros são reduzidos para FP16.
- Existe um caminho de precisão superior para certas leituras de textura, mas operações matemáticas nas coordenadas podem fazer a leitura voltar a FP16.
- Mali-400/Utgard foi desenhado para GLES 2.0 e não oferece recursos de APIs mais recentes.

Referência: https://docs.mesa3d.org/drivers/lima.html

XCSoar PR #3654 — https://github.com/XCSoar/XCSoar/pull/3654 (merged em 21/12/2026) — é uma referência de correção na aplicação: detecta o comportamento Lima/Mali-400 e escolhe caminhos de shader/geometria que não dependem de precisão que o hardware não fornece.

Decisão:
- Incluir no benchmark `glGetShaderPrecisionFormat` para vertex/fragment e um teste de precisão com valores grandes/coordenadas além de 256 pixels.
- Comparar a informação reportada pela Mesa com o comportamento calculado na GPU.
- Implementar workarounds por aplicativo/shader quando necessário (por exemplo, usar mediump/fallback, pré-calcular coordenadas ou mover cálculos para vertex/CPU).
- Não tentar emular FP32 no Lima nem forçar `MESA_*_VERSION_OVERRIDE`. Isso não adiciona capacidade física e pode esconder incompatibilidades.
- Classificar este ponto prioritariamente como correção de qualidade/compatibilidade, não como aumento de FPS.

### Ordem de execução escolhida

1. Terminar e validar o probe KMSRO/GBM corrigido. Nenhum microbenchmark de otimização vale se ainda não tivermos um contexto Lima real e comprovado.
2. Adicionar teste de uso da GPU baseado em busy/idle já contabilizados pelo driver; primeiro global e read-only.
3. Adicionar os testes GLES2 de alpha/blending e precisão FP16/highp ao benchmark gráfico.
4. Criar microbenchmark ARMv7 para pan_tiling e perfilá-lo com workloads do RetroArch; só então escrever NEON.
5. Avaliar fdinfo GP/PP por cliente como aprimoramento posterior, se a telemetria global não for suficiente.
6. Medir em condições idênticas (renderer, resolução, VSync, duração, temperatura e estado do cache) antes/depois de cada patch.

Nenhum destes passos requer aumentar clock, tensão, DRAM ou reservar 96 MiB de CMA. Esses ajustes continuam fora de escopo até a cadeia gráfica estável e medidas comparáveis.


## 2026-12-22 — Baseline comparável e suíte GA36 integrada

### Objetivo
Registrar primeiro o estado do GoodLuckOS já instalado e, depois, repetir a mesma bateria na imagem integrada Panel 1. A imagem atual não será substituída antes da captura de baseline.

### Aplicativo gráfico
- GA36 Control Center fica no menu System, sem terminal.
- Uma única ação em Diagnóstico mantém a janela aberta, exibe a etapa em andamento e grava /home/player/GA36-diagnostics.txt na raiz de HOME.
- Logs por etapa ficam em ~/.local/share/ga36-control-center/logs/; falhas independentes não interrompem as demais etapas.
- O pacote HOME de baseline não inclui bibliotecas de vídeo novas; a etapa de vídeo é marcada como SKIP quando não há decodificador compatível.

### Bateria de comparação
1. Snapshot de kernel, CPU, RAM/CMA, DRM, devfreq, vídeo/V4L2 e mensagens dos drivers.
2. EGL/GLES2 Lima via render node GBM/surfaceless, Softpipe GLES2 comparável e Softpipe GLES3 como capacidade separada.
3. Testes de shader alpha direto e variante corrigida, precisão highp/FP16 e desenho off-screen.
4. Quando o pacote novo estiver instalado: decodificação H.264 curta por V4L2 stateless/Cedrus e por OpenH264/CPU, com frames, FPS, lacunas, uso de CPU e temperatura.
5. Snapshot final para medir retorno de CMA e estado dos dispositivos.

### Alterações integradas planejadas
- Expor contadores cumulativos busy_ns e total_ns da Lima sob sysfs, sem alterar o intervalo de amostragem do devfreq.
- Habilitar Cedrus V4L2 stateless no kernel A33 como built-in, mantendo Panel 1 e sem alterar OPPs/voltagens/GPU clock.
- Adicionar o pacote GStreamer mínimo necessário para MP4/H.264, V4L2 stateless e fallback OpenH264.
- Criar clip sintético original 640x480@30, perfil H.264 Baseline, usado pelas duas trilhas.

### Critérios de aceitação
- Build ARMhf, rootfs, kernel e imagem Panel 1 concluem e passam validações estáticas.
- O baseline pode ser executado como overlay HOME sem substituir kernel/rootfs.
- A mesma versão do app e dos probes é usada no baseline e na imagem integrada; somente os componentes do sistema são diferentes.
- Nenhum número de FPS é atribuído a Lima sem o GL_RENDERER confirmar Mali400/Lima.
- Falhas/indisponibilidades aparecem como FAIL/SKIP no relatório, nunca como zero ou sucesso presumido.
- Validação física de boot, tela, controles, GPU e Cedrus permanece pendente até o usuário testar o pacote no console.

### Estado nesta data
Código e integração em preparação na branch integration/ga36-suite-next. Nenhuma das novas alterações foi validada fisicamente no console. A captura baseline será a primeira ação manual solicitada após a compilação do instalador HOME.