# Reprodução do experimento Mesa Lima + Softpipe — 2026-12-16

## Referência da reprodução concluída (run #38)
- Repositório: ddfilho2-art/goodluckOS
- Branch de origem: dev/mesa-softpipe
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

## O que o run #38 confirmou
- Meson configurou Mesa 26.2.8 em cross-build para ARM / Cortex-A7.
- Opções efetivas: `-Dgallium-drivers=lima,softpipe`, `-Dllvm=disabled`, EGL, GLES1, GLES2 e GBM habilitados.
- Foram compilados objetos Gallium de Lima e Softpipe; ambos ligados em `libgallium-26.2.8.so`.
- O target contém bibliotecas EGL/GLES/GBM, `libdrm`, `libexpat`, `libz`, `libstdc++`, `libgcc_s` e backend GBM `dri_gbm.so`. A inspeção ELF confirmou ARM EABI5.
- O artifact #38 continha apenas `rootfs.tar`, embora o workflow também listasse `.config`: `include-hidden-files` estava desligado. O workflow seguinte corrigiu isso.
- `rootfs.tar` é o sistema de arquivos raiz, não é imagem flashável nem pacote incremental.
- Não houve instalação nem execução no A33 no run #38.

## Falha confirmada no run #39
- Run #39: `49836200050`; job `153557177365`; commit `fdd99905c5adc13b3e144698fc7a20683ec699e1`; conclusão `failure`.
- Buildroot concluiu a geração do rootfs e Mesa 26.2.8 compilou os drivers Lima e Softpipe. A falha aconteceu na compilação posterior do programa de diagnóstico.
- Erro exato: `egl-gles-probe.c:56:29: error: 'O_CLOEXEC' undeclared` na chamada `open(node, O_RDWR | O_CLOEXEC)`.
- Causa: o fonte não habilitava a extensão de recursos POSIX/GNU que declara `O_CLOEXEC` para o modo de compilação C11. Correção aplicada: definir `_GNU_SOURCE` antes de qualquer header. Mantida compilação explícita `-std=c11`.
- Também foi identificado um defeito independente na geração do core DOSBox: a regra `libretro-super` selecionava `Makefile.libretro`, mas o repositório atual `libretro/dosbox-libretro` contém `libretro/Makefile` dentro de `libretro/`. O log confirmou `No rule to make target 'clean'` e depois `cp: cannot stat 'dosbox_libretro.so'`.
- A receita `libretro-cores.mk` não falhava o pacote quando um core obrigatório não era gerado, pois a instalação usava `find` e aceitava silenciosamente a ausência do arquivo. Isso permitia um rootfs incompleto apesar de o Buildroot terminar.

## Revisão corretiva preparada antes do próximo build
- `egl-gles-probe.c`: `_GNU_SOURCE` como primeira definição, antes dos headers.
- `run-egl-probes.sh`: percorre os nós `/dev/dri/renderD*` e `/dev/dri/card*` e tenta Lima em cada um, em vez de presumir que o primeiro nó DRM é a Mali. O Softpipe segue como teste EGL surfaceless independente.
- `build.sh`: define RUNPATH `$ORIGIN/../lib` para o probe; remove entradas antigas do `rootfs.tar` antes de anexar o probe, tornando a etapa repetível; chama o empacotador isolado somente após build completo.
- `libretro-config-user.sh`: define as flags Cortex-A7 / NEON / hard-float, pois a máquina do CI é x86_64 e o toolchain é cross ARM. Como `libretro-build-common.sh` carrega `rules.d/core-rules.sh` depois de ler a configuração local, o hook de extração do pacote aplica a correção de DOSBox diretamente ao arquivo de regras antes dos passos fetch/build: `libretro_dosbox_build_subdir=libretro` e `libretro_dosbox_build_makefile=Makefile`.
- `libretro-cores.mk`: passa a validar todos os cores obrigatórios, incluindo DOSBox e mGBA, antes de declarar a receita construída/instalável.
- Workflow: inclui o `.config` oculto e publica separadamente o pacote de overlay e seu checksum, além do rootfs diagnóstico.

## Estratégia de instalação no GoodLuckOS
- O procedimento oficial do GoodLuckOS para substituir um rootfs completo exige apagar o conteúdo da partição Linux antes de extrair `rootfs.tar`. Isso substitui o sistema inteiro e **não** será usado para este experimento.
- O pacote de distribuição será um overlay isolado de bibliotecas userspace, em `/opt/goodluckos-gpu/versions/26.2.8`, com link `current` e scripts de instalação/remoção.
- O pacote inclui bibliotecas Mesa/Gallium, backend GBM, dependências userspace necessárias, probe EGL/GLES e wrappers de RetroArch Lima/Softpipe. Não substitui `/usr/lib`, o executável base do RetroArch, kernel, boot, Device Tree ou HOME.
- O wrapper Lima é a opção acelerada padrão; o wrapper Softpipe é apenas um caminho de diagnóstico/compatibilidade executado na CPU.
- O instalador valida arquitetura ARMv7, checksum SHA-256 e dependências dinâmicas quando `ldd` está disponível. A primeira instalação deve ocorrer em cartão de teste.
- Rollback remove apenas `/opt/goodluckos-gpu/versions/26.2.8` e restaura o link anterior, se houver.
- Instruções completas em `docs/INSTALLATION-MESA-LIMA-OVERLAY.md`.

## Validação estática local do empacotador
- O pacote de teste gerado a partir do artifact #38 contém as bibliotecas esperadas, backend `dri_gbm.so`, `drm_info`, probe, runner e wrappers.
- O checksum SHA-256 do archive e todos os checksums dos arquivos de payload passaram.
- `sh -n` passou em todos os scripts POSIX; `bash -n` passou nos scripts de build/empacotamento; o workflow passou no parser YAML.
- O empacotamento foi exercitado com o rootfs #38 como fixture e arquivos de probe de teste. Isso valida estrutura, cópia, symlinks, checksums e tar; não substitui o próximo cross-build real nem o teste no A33.

## Limites e segurança
- Não instalar o rootfs completo como se fosse overlay.
- Não instalar no cartão funcional nem alterar firmware, kernel ou Device Tree nesta fase.
- Não tratar compilação nem uma string de versão GLES como prova de runtime ou conformidade.
- Lima e Softpipe continuam sendo renderers independentes; Softpipe processa na CPU e não constitui, por si só, um renderer híbrido.
- O teste é prova mínima de contexto EGL/readback, não suite de conformidade GLES nem benchmark.
- A execução no A33 físico continua pendente e deve ocorrer somente em cartão de teste, com rollback comprovado.

## Próxima etapa
- Submeter a revisão corretiva a um novo CI.
- Se o CI passar: inspecionar `.config`, conteúdo e checksum do overlay; verificar binários ARM, dependências e ausência de alterações em kernel/boot.
- Só depois instalar em cartão de teste e executar Lima/GLES2, Softpipe/GLES3 e benchmark comparativo.
