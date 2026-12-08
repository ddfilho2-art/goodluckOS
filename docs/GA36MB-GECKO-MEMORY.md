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


## Evidência adicional sobre placas com dois encapsulamentos

Relatos públicos recentes ajudam a refinar a hipótese, mas não permitem concluir a capacidade do console só pela fotografia:

- Um relato específico da GA36-MB V1.2-20260416 afirma que existem unidades A33 com 512 MB e outras com 1 GB: https://www.reddit.com/r/R36S/comments/1w2i8em/r36s_ga36mb_v1220260416_emuelec_no_roms/ . O autor não publicou, nesse texto, os códigos dos chips nem uma comparação controlada dos dois exemplares.
- Um relato de outra revisão, GA36-MB V1.1-20251025, afirma ter encontrado dois chips Samsung K4B4G16 e interpreta a configuração como 1 GB: https://www.reddit.com/r/R36S/comments/1uws6ni/my_experience_with_a_clone_r36s_ga36mb_v11_opened/ . Porém, esse mesmo relato afirma que o SoC seria RK3326, enquanto a identificação de software da variante A33 é incompatível com essa afirmação. Portanto, é uma pista sobre a capacidade possível de dois chips, não uma prova sobre a sua placa A33 Gecko.
- Um guia fotográfico de uma GA36-MB V1.2 mostra dois encapsulamentos na placa, mas não identifica a capacidade de cada um: https://roaster-hyun.tistory.com/entry/R36S-%ED%81%B4%EB%A1%A0-R36S-GA36-MB-V12-20260416-%EB%A9%94%EC%9D%B8%EB%B3%B4%EB%93%9C-%EC%B9%A9-%EC%97%90%EB%AE%AC%EB%A0%89-47%EB%B2%84%EC%A0%84-%ED%94%8C%EB%9E%98%EC%8B%B1-%EC%84%B8%ED%8C%85-%EA%B0%80%EC%9D%B4%EB%93%9C .

A leitura mais prudente agora é: **1 GB é uma possibilidade real para unidades GA36-MB V1.2 A33; os dois encapsulamentos tornam essa hipótese plausível, mas não a confirmam**. Devemos medir o console e, se possível, identificar o código dos chips antes de modificar o Device Tree.

## Ajuste na interface de diagnóstico

A aba Memory exibe a capacidade declarada pelo Device Tree e a RAM utilizável pelo Linux lado a lado. Foi corrigida também a tentativa de abrir o nó alternativo `memory@40000000/reg` quando `memory/reg` não existe.


## Como interpretar a marcação do chip

Se conseguirmos ler a primeira linha do encapsulamento, ela pode resolver a dúvida sem precisar dessoldar nada. Como exemplo, nas famílias Samsung DDR3:

- `K4B4G1646D`: componente de **4 Gbit, organização x16** — capacidade de 512 MiB por chip. Dois chips iguais totalizam 1 GiB.
- `K4B2G1646F`: componente de **2 Gbit, organização x16** — capacidade de 256 MiB por chip. Dois chips iguais totalizam 512 MiB.

Referências do fabricante:
- [Samsung K4B4G1646D — datasheet 4Gb DDR3L x16](https://download.semiconductor.samsung.com/resources/data-sheet/DS_K4B4G1646D_BY_M_Rev1_02-0.pdf)
- [Samsung K4B2G1646F — datasheet 2Gb DDR3L x16](https://uttc.com.tw/wp-content/uploads/2025/12/x16_2G_F_DDR3_Samsung_Spec_Rev1.0_Jan.16.pdf)

Esses são exemplos de códigos, não uma identificação dos chips instalados no console. Outras marcas e densidades também são possíveis. A capacidade indicada em Gbit é convertida para bytes dividindo por 8. A largura x16 descreve a organização do componente, não a capacidade total da placa.

Para ler sem remover os componentes: com o aparelho desligado, iluminar a região de lado com uma lanterna e usar o modo macro de outro celular, tentando fotografar a marcação em ângulo. A carcaça fumê pode ser a única barreira visual; não é necessário remover a blindagem nem dessoldar os chips.
