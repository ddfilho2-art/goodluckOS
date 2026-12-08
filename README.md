# goodluckOS — workspace experimental

Este repositório é o ambiente de experimentação do proprietário do console GA36-MB A33 Gecko.

## Relação com o upstream

O projeto original é [CodeZombie/goodluckOS](https://github.com/CodeZombie/goodluckOS), licenciado sob GPL-2.0.
Este workspace não altera o repositório upstream. Os workflows obtêm uma revisão upstream explicitamente fixada e aplicam patches mantidos aqui.

## Objetivo inicial

- Avaliar Buildroot 2026.11 e Mesa 26.2.8.
- Habilitar experimentalmente o Gallium **softpipe** sem remover o driver Lima.
- Produzir um rootfs de teste em CI, sem gerar ou publicar uma imagem flashável completa.
- Manter o kernel e a imagem original do cartão fora do primeiro ciclo de testes.

## Segurança e escopo

O primeiro workflow compila somente o rootfs. Ele não grava cartões, não usa dumps privados e não produz uma imagem pronta para flash.
O patch softpipe é experimental: habilitar o driver não garante que cada aplicação consiga selecioná-lo, nem que o desempenho seja útil no A33. O Lima continua sendo o driver gráfico principal.

Consulte `docs/EXPERIMENTAL-PLAN.md` para critérios e próximos passos.


## Branches

- `main`: workspace overview.
- `upstream/main`: read-only mirror of the pinned CodeZombie upstream source, populated by GitHub Actions.
- `dev/mesa-softpipe`: active development branch based on the mirrored source; Buildroot 2026.11 + Lima/softpipe experiment and rootfs CI.
- `experimental/mesa-softpipe`: bootstrap workflow and early experiment history.

The experimental branch is not a flashable release. Use it for source review and CI artifacts only.
