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
