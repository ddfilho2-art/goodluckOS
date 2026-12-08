# GA36-MB A33 Gecko — identificação e memória

## Identificação da variante

O firmware builder upstream `docs/download.html` identifica o SHA-256 abaixo como:

- Variante: `GA36-MB A33 Gecko`
- SoC: `A33`
- Situação: suportada

```text
f6b72e9705f528c42ca5bef7ee39fddfd9ddc5369d365c17324ca6d9f8770898
```

O mesmo cadastro distingue a variante `GA36-MB A33 Rhododendron`, que usa outro hash:

```text
4bdfa6b7deacf59d821063accdd5bf7789c70d240dc695fffa3e16f2e83dba6c
```

O dump original analisado para este console já havia produzido o hash Gecko acima. Portanto, a identificação atual mais bem sustentada é **GA36-MB A33 Gecko**. A identificação decorre do hash do `script.bin`, não da cor da carcaça nem da quantidade de encapsulamentos DRAM.

## Dois chips não significam automaticamente 1 GB

A quantidade de encapsulamentos não determina, isoladamente, a capacidade. É necessário conhecer a densidade e a organização de cada componente (e como estão ligados ao controlador). A carcaça fumê/preta dificulta a leitura das marcações, então não devemos adivinhar o part number.

## O que o código atual declara

O Device Tree upstream `kernel/dts/ga36mb.dtsi` contém:

```dts
memory@40000000 {
    device_type = "memory";
    reg = <0x40000000 0x20000000>;
};
```

O tamanho `0x20000000` equivale a 512 MiB de RAM declarada ao Linux. Isso demonstra o limite da descrição usada pela build atual, mas não prova, por si só, que a memória física seja exatamente essa: um Device Tree incorreto ou genérico pode subdeclarar a RAM.

Há também um relato público de outro GA36-MB A33 Gecko que reporta aproximadamente 493 MB de RAM utilizável pelo Linux (issue upstream #139). É uma evidência adicional de que 512 MiB é plausível nessa variante, mas não substitui a medição do console específico.

## Medição necessária no aparelho

A tela System Settings > Hardware Information > Memory agora mostrará lado a lado:

1. **RAM declared by Device Tree** — capacidade declarada no Device Tree em execução.
2. **RAM usable by Linux** — `MemTotal` de `/proc/meminfo`.
3. Memória disponível/livre, swap e ZRAM.

O relatório complementar `/home/player/GA36-diagnostics.txt` também registra o valor bruto da propriedade Device Tree `memory/reg`.

Interpretação:
- Se o Device Tree declarar 512 MiB e o Linux mostrar cerca de 493 MiB, isso confirma que a build atual está expondo uma configuração de 512 MiB ao kernel.
- Se a firmware original mostrar cerca de 1 GB, será necessário comparar a configuração DRAM da firmware original antes de alterar o Device Tree.
- Se ambas mostrarem cerca de 493 MiB, a hipótese de RAM física de 512 MiB ganha força.
- Não alterar o Device Tree para 1 GiB apenas porque a placa possui dois encapsulamentos.

## Evidência física ainda necessária

Para concluir a capacidade física, precisamos do part number legível de cada DRAM ou de uma leitura/relatório confiável do controlador/bootloader original. Como a carcaça é fumê e dificulta a leitura, uma foto macro com luz rasante ou o relatório de memória da firmware original podem ajudar. Não é necessário desmontar ou remover componentes.
