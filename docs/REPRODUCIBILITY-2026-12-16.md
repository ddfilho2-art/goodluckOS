# Reprodução do experimento Mesa Lima + Softpipe — 2026-12-16

## Objetivo
Reproduzir o rootfs experimental da branch `dev/mesa-softpipe` no commit-base conhecido, preservando a configuração e verificando separadamente Lima e Softpipe.

## Referência
- Repositório: `ddfilho2-art/goodluckOS`
- Branch: `dev/mesa-softpipe`
- Commit-base antes da ficha: `36518e3d7ec0955ebd40ce27b34ee772f2d5355c`
- Workflow: `.github/workflows/rootfs-experimental.yml`
- Buildroot: tag `2026.11`
- Alvo: ARMv7 / Cortex-A7 / NEON / hard-float
- Drivers Gallium habilitados: Lima e Softpipe
- LLVM: desabilitado na configuração histórica
- Artefatos esperados: `rootfs/out/images/rootfs.tar` e `rootfs/out/.config`

## Procedimento
O push desta ficha em `docs/**` aciona o workflow sem alterar `rootfs/**`, a configuração Buildroot ou o código Mesa. O job executa:

```sh
cd rootfs
docker compose run --build --rm goodluck-builder bash -lc "/src/scripts/configure.sh && /src/scripts/build.sh"
```

## Verificações a executar após o build
1. Confirmar a conclusão do job e preservar o log integral.
2. Baixar o artifact e validar SHA-256, conteúdo ZIP e presença de `rootfs.tar` e `.config`.
3. Inspecionar o rootfs: bibliotecas EGL/GLES, módulos DRI Gallium Lima/Softpipe, dependências e caminhos do loader.
4. Confirmar as opções efetivas no `.config`, a versão exata do Mesa e os alvos ARM do binário.
5. Preparar/compilar um teste EGL/GLES que tente contextos ES 2.0 e ES 3.x, registre vendor/renderer/version/GLSL/extensions e execute um draw/readback determinístico.
6. Executar o teste primeiro em ambiente host/emulação quando possível. Teste no aparelho requer cartão de teste; não usar o cartão funcional.
7. Comparar Lima (acelerado, quando um dispositivo DRM real estiver disponível) com Softpipe (CPU/software) e não chamar Softpipe isolado de driver híbrido.

## Segurança e limites
Nenhuma imagem flashável é produzida por esse workflow. `rootfs.tar` não deve ser gravado diretamente em cartão nem instalado no sistema funcional. Nenhuma alteração de firmware, device tree, kernel, cartão ou hardware faz parte desta reprodução.

## Diário desta execução
- Estado inicial: ficha criada antes do novo build; aguarda resultado do workflow acionado pelo push.
- Resultado: pendente.
- Artifact / SHA-256: pendente.
- Testes EGL/GLES: pendentes.
