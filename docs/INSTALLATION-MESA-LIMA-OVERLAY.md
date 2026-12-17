# Instalação do overlay experimental Mesa/Lima/Softpipe no GoodLuckOS

## Escopo e segurança

Este pacote é um **overlay de bibliotecas userspace**, para GoodLuckOS ARMv7 hard-float. Ele não é uma imagem de sistema e não é um `rootfs.tar` para substituir a partição Linux.

O instalador coloca os arquivos em `/opt/goodluckos-gpu/versions/26.2.8` e cria o link `/opt/goodluckos-gpu/current`. Não substitui arquivos em `/usr/lib`, não modifica o RetroArch original, kernel, boot, Device Tree, HOME ou tabela de partições.

A primeira instalação e todos os testes devem ser feitos em cartão de teste. Não usar o cartão funcional nem o cartão original como ambiente inicial de validação.

## Pré-requisitos

- GoodLuckOS para Allwinner A33, Linux ARMv7 de 32 bits, ABI hard-float.
- Kernel com DRM/Lima e display DRM habilitados.
- Diretório `/dev/dri` criado em runtime.
- Acesso root via `doas`.
- Espaço livre em `/opt` na partição Linux e em `~/.cache` na HOME para o cache de shaders.

## Instalação

1. Copie `goodluckos-mesa-lima-softpipe-overlay-armv7.tar.gz` e o arquivo `.sha256` para a HOME do cartão de teste.
2. Confira o arquivo no computador antes da transferência:

   ```sh
   sha256sum -c goodluckos-mesa-lima-softpipe-overlay-armv7.tar.gz.sha256
   ```

3. No GoodLuckOS, extraia o pacote em uma pasta temporária:

   ```sh
   mkdir -p ~/mesa-overlay-test
   tar -xzf goodluckos-mesa-lima-softpipe-overlay-armv7.tar.gz -C ~/mesa-overlay-test
   ```

4. Execute o instalador:

   ```sh
   cd ~/mesa-overlay-test
   doas sh ./install-mesa-overlay.sh
   ```

5. Confira o resultado:

   ```sh
   ls -l /opt/goodluckos-gpu/current
   /opt/goodluckos-gpu/current/usr/bin/goodluckos-gpu-probe
   ```

## Teste de renderer

Executar primeiro o diagnóstico, sem iniciar jogos:

```sh
/opt/goodluckos-gpu/current/usr/bin/goodluckos-gpu-probe
```

O programa tentará os nós DRM disponíveis até encontrar Mali400/Lima. Também testará Softpipe via EGL surfaceless. O relatório padrão será gravado em `/tmp/goodluckos-lima-egl-probe.log`.

O resultado esperado é independente por caminho:

- Lima: contexto GLES 2, renderer identificado como Mali400, readback de pixel correto.
- Softpipe: contexto GLES 3 se esse recurso estiver disponível nessa compilação/runtime, renderer identificado como softpipe, readback correto.

Softpipe executa na CPU. Não deve ser selecionado como perfil padrão de jogos.

## Executar RetroArch com o overlay

O overlay instala dois wrappers. Eles não substituem `/usr/bin/retroarch`:

```sh
/opt/goodluckos-gpu/current/usr/bin/goodluckos-retroarch-lima
```

Esse wrapper seleciona Lima e mantém o cache de shaders limitado a 32 MiB por padrão.

```sh
/opt/goodluckos-gpu/current/usr/bin/goodluckos-retroarch-softpipe
```

Esse segundo comando força Softpipe e serve apenas para diagnóstico de compatibilidade. Pode ser muito mais lento porque a renderização é feita pela CPU.

## Cache e diagnóstico

O cache de shaders fica em `~/.cache/goodluckos-mesa-*`, limitado por padrão a 32 MiB. O cache pode reduzir pausas causadas pela recompilação de shaders; não aumenta a capacidade física da GPU nem garante aumento de FPS sustentado.

Para perfil de desempenho, registrar FPS, uso de CPU, frequência, temperatura, resolução e filtros utilizados. `GALLIUM_HUD=help` pode listar métricas suportadas pela versão do Mesa; usar HUD apenas durante a medição e desativá-lo para comparar o desempenho normal.

## Remoção / rollback

```sh
doas sh /opt/goodluckos-gpu/uninstall-mesa-overlay.sh
```

A remoção apaga somente `/opt/goodluckos-gpu/versions/26.2.8` e restaura o link `current` anterior, se houver. Como o instalador não substitui bibliotecas globais, a remoção do overlay não requer restaurar `/usr/lib`.

## Limites conhecidos

- A presença de Lima e Softpipe no mesmo `libgallium` não cria um renderer híbrido.
- A Mali-400 permanece limitada aos recursos que o hardware suporta; o alvo acelerado inicial é GLES 2.
- Softpipe é uma alternativa de software para testes/compatibilidade, não aceleração da Mali.
- O pacote não atualiza kernel nem instala módulos DRM. Se o kernel GoodLuckOS não expuser `/dev/dri` e suporte Lima, o overlay userspace sozinho não resolverá isso.
- Nenhuma instalação deve ser considerada aprovada antes de concluir os testes no cartão de teste e registrar o rollback.
