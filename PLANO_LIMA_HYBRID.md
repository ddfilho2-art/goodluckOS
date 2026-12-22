# GA36 Control Center — baseline e integração

## Sequência de validação

A integração é construída em duas etapas de validação sem alterar o cartão original:

1. Instalar apenas o overlay HOME de baseline no sistema atualmente em uso.
2. Executar a bateria gráfica no menu System > GA36 Control Center e guardar `/home/player/GA36-diagnostics.txt`.
3. Somente depois da captura baseline, instalar a imagem integrada A33 Gecko / Panel 1.
4. Repetir a mesma bateria para comparar os resultados.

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

O fluxo gera dois artefatos separados: um instalador HOME de baseline (sem decodificador GStreamer) e o HOME completo da imagem Panel 1 (com teste H.264/Cedrus e OpenH264). Os dois usam o mesmo aplicativo, o mesmo probe EGL/GLES e o mesmo relatório para permitir comparação direta.


### Correção FAT32/HOME sem permissões de execução
A partição HOME é VFAT montada com `umask=022`, portanto binários nela não mantêm bit executável. O launcher gráfico, o benchmark GPU, o probe EGL e o benchmark de vídeo agora são copiados para `/tmp` (tmpfs executável) antes de iniciar. Scripts de shell em HOME são invocados explicitamente por `/bin/sh`. A entrada `.puppy` não define `TERMINAL`, pois o parser trata qualquer campo não vazio — inclusive `TERMINAL=0` — como modo terminal.


### Progresso real na interface
O arquivo diagnostics-progress.txt transporta percentual + etapa. A interface lê esse estado para atualizar a barra; as etapas SKIP também avançam o progresso e a conclusão chega a 100%, sem barra fixa enganosa.
