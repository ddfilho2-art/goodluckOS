# Plano experimental — GA36-MB A33 Gecko

## Escopo do primeiro ciclo

1. Fixar o upstream em `CodeZombie/goodluckOS` commit `4598a3f911a5db88f2579b317db30e7d1064ebec`.
2. Usar Buildroot `2026.11` no container do rootfs.
3. Manter Lima habilitado e adicionar Gallium softpipe como opção experimental.
4. Compilar somente o rootfs em GitHub Actions e guardar os artefatos por sete dias.

## O que este teste pode demonstrar

- Se a árvore do goodluckOS compila com a versão Buildroot 2026.11.
- Se o Kconfig aceita Lima e softpipe juntos na configuração do A33.
- Se o rootfs resultante pode ser produzido e recuperado como artefato.

## O que ele NÃO demonstra

- Que a Mali-400 passou a oferecer GLES 3.x por hardware.
- Que softpipe terá desempenho utilizável para jogos no Cortex-A7.
- Que uma aplicação consegue alternar para softpipe sem validar a seleção do driver em runtime.
- Que o kernel foi atualizado ou compilado.
- Que USB/MTP, áudio, bateria, temperatura ou overclock foram corrigidos.
- Que o artefato é uma imagem completa ou segura para gravar no cartão.

## Critérios de validação no console

Antes de qualquer gravação em cartão, comparar no mesmo console e na mesma imagem-base:

- `glxinfo -B` ou ferramenta equivalente disponível no sistema: renderer, vendor e versões GLES reportadas.
- `kmsprint` / `drm_info` e logs do kernel para confirmar Lima.
- FPS, frame pacing, consumo de RAM e temperatura em uma aplicação de teste.
- Compatibilidade com RetroArch e com um aplicativo GLES conhecido.
- Reversão simples para a imagem original caso o teste piore a estabilidade.

A variável de ambiente `MESA_GLES_VERSION_OVERRIDE` não deve ser usada como evidência de suporte: ela pode alterar a versão anunciada sem implementar recursos ausentes.

## Próximos ciclos

1. Confirmar o resultado da compilação do rootfs.
2. Inspecionar o log do Buildroot e corrigir incompatibilidades de pacote, se houver.
3. Construir um pacote de diagnóstico de hardware (CPU, RAM, GPU/Lima, áudio, bateria, sensores e drivers).
4. Só depois avaliar alterações isoladas de kernel e USB gadget/network/MTP.
5. Não ativar swap em microSD nem overclock no primeiro ciclo.


## Estado do workflow

O primeiro ensaio identificou um erro de formatação no cabeçalho do patch unificado; o arquivo foi corrigido no commit seguinte. O próximo push repetirá a validação com o patch corrigido antes de iniciar a compilação.
