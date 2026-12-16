# Reprodução do experimento Mesa Lima + Softpipe — 2026-12-16

## Referência da reprodução concluída (run #38)
- Repositório: ddfilho2-art/goodluckOS
- Branch: dev/mesa-softpipe
- Commit executado: 09f482f2c59a39fc9629317dd134143c103678cf
- Workflow: .github/workflows/rootfs-experimental.yml
- Buildroot: tag 2026.11, commit fdd5941e9753447802dc5fdcd67da3fc31f86659
- Mesa: 26.2.8
- Alvo: ARMv7 / Cortex-A7 / NEON / hard-float; toolchain GCC 15.3.0
- Drivers Gallium: Lima + Softpipe; LLVM desabilitado
- Run #38: 49799141563; job 153426415425; conclusão success
- Artifact #17008132378: 99,184,620 bytes; expira em 2026-12-23 14:13:28 UTC
- SHA-256 do ZIP: 405401d416e1b7da16d68c08e41e5217ab383d6f3b802d2eb6ec28c4a0369e3c
- SHA-256 de images/rootfs.tar: f4759be807ce60b44949325ad87b88fa487e22754282b84539deaea46cd129bb
- O ZIP passou em unzip -t; contém images/rootfs.tar (231,546,880 bytes).

## O que o log confirmou
- Meson configurou Mesa 26.2.8 em cross-build para ARM / Cortex-A7.
- Opções efetivas: -Dgallium-drivers=lima,softpipe, -Dllvm=disabled, EGL, GLES1, GLES2 e GBM habilitados.
- Plataformas EGL: surfaceless e DRM; plataforma nativa reportada: surfaceless.
- Foram compilados os objetos Gallium de Lima e Softpipe; ambos ligados no alvo Gallium.
- Foram instalados libgallium-26.2.8.so, libEGL.so.1.0.0, libGLESv2.so.2.0.0 e libgbm no target. A inspeção ELF confirmou ARM EABI5.
- O rootfs contém bibliotecas EGL/GLES/GBM, mas não inclui headers de desenvolvimento nem ferramenta pronta de diagnóstico EGL/GLES.
- A etapa de upload registrou include-hidden-files: false e enviou apenas um arquivo. Embora o workflow listasse rootfs/out/.config, o ZIP não contém esse arquivo oculto. É um defeito de empacotamento do workflow, não uma falha da compilação.
- rootfs.tar é apenas o filesystem root; não é imagem flashável. Não houve instalação nem execução no A33 nesta reprodução.

## Probe EGL/GLES para a próxima execução
- rootfs/board/my-device/egl-gles-probe.c: programa C cross-compilado pelo Buildroot, ligado a EGL/GLESv2/GBM e instalado em /usr/bin/egl-gles-probe.
- rootfs/board/my-device/run-egl-probes.sh: coleta dados do sistema e executa dois casos:
  1. Lima: GBM/DRM, GLES 2; verifica renderer Mali400 (nome do chip reportado pelo driver Lima para esta GPU).
  2. Softpipe: EGL surfaceless, força software via LIBGL_ALWAYS_SOFTWARE=true e GALLIUM_DRIVER=softpipe, solicita GLES 3 e verifica renderer softpipe.
- Cada caso registra vendor, renderer, versões EGL/GL/GLSL, extensões EGL, erros GL e readback de pixel determinístico.
- rootfs/scripts/build.sh compila e inclui o probe somente quando a compilação completa é executada sem argumentos. Rebuilds isolados de pacote não repetem essa etapa.
- O workflow foi corrigido para incluir arquivos ocultos (include-hidden-files: true) e manter os artefatos por 30 dias.

## Execução no aparelho
Executar somente em instalação/cartão de teste, com rollback disponível:
    /usr/bin/run-egl-probes.sh [DRM_NODE] [LOG_PATH]
O script procura por padrão /dev/dri/card0, /dev/dri/card1 ou /dev/dri/renderD128. Informar outro nó DRM no primeiro argumento quando necessário. Guardar o log integral para o diário mestre.

## Segurança e limites
- Não instalar no cartão funcional nem alterar firmware, device tree, kernel ou cartão original.
- Não tratar compilação nem headers GLES3 como prova de suporte em runtime.
- Lima e Softpipe continuam sendo renderers independentes; Softpipe processa na CPU e não constitui, por si só, um renderer híbrido.
- Este teste é uma prova mínima de contexto EGL e readback, não uma suite de conformidade GLES nem benchmark.
- Nenhuma imagem flashável é produzida por este workflow.

## Estado desta reprodução
- Build rootfs (run #38): concluído.
- Inspeção do artefato e binários: concluída.
- .config no artefato #38: ausente por opção incorreta de upload; workflow corrigido para a próxima execução.
- Probe de runtime: fonte/runner adicionados ao repositório; cross-build automatizado preparado, aguardando validação do próximo CI.
- Execução no A33 físico: pendente, requer aparelho e cartão de teste.
