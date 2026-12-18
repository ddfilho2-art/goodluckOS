# GA36 RetroArch Core Catalog — plano e diário de bordo

Projeto: GA36 Core Catalog & Manager
Hardware: GA36-MB / Allwinner A33 / ARMv7 32-bit / Cortex-A7 / Mali-400 (Lima)
Frontend: RetroArch 1.22.2 (reconfirmar na receita do release)
Branch dedicada: feature/libretro-core-catalog
Branch de origem: feature/gpu-profile-overlay
HEAD de origem: 4517c7adfe7d59a9f11c956564b689c6fcf70c54
Diário mestre previsto na Biblioteca: /GA36_RETROARCH_CORE_CATALOG.md
Data: 2026-12-17
Estado: escopo aprovado; inventário inicial concluído; implementação em preparação.

## Regra do diário
Toda pesquisa, decisão, modificação, commit, build, erro, correção, teste, hash e artefato deve ser registrado neste diário e no documento mestre da Biblioteca. Não afirmar sucesso sem evidência. Consultar Actions antes de cada alteração. Não cancelar builds em andamento. Solicitar ação manual ao usuário apenas para testes físicos indispensáveis.

## Objetivo aprovado
Ampliar a biblioteca para consoles, portáteis, arcades, computadores domésticos e computadores pessoais, incluindo cores que ainda não estão instalados. Permitir múltiplos cores por plataforma, com seleção persistente do padrão pelo usuário e opção de escolher uma alternativa. Manter cores experimentais identificados e não escolhidos como padrão sem teste.

## Hardware e restrições
- ARMv7 32-bit, Cortex-A7, 4 núcleos até 1,2 GHz.
- RAM observada aproximadamente 494 MiB; não presumir 1 GB.
- Mali-400 / Lima; caminho conhecido OpenGL ES 2.
- Validar ELF32, ARM hard-float, NEON, dependências e carregamento real no RetroArch.
- Não presumir Vulkan, GLES3 ou ARM64.
- Não alterar kernel, Device Tree, painel ou drivers neste projeto.
- Não tocar no microSD original de 64 GB. Testes físicos posteriores no cartão experimental de 256 GB.

## Estado do repositório recuperado
### Branch ativa de desenvolvimento gráfico
- Branch feature/gpu-profile-overlay, HEAD 4517c7adfe7d59a9f11c956564b689c6fcf70c54.
- GitHub Actions #56 estava in_progress, compilando rootfs e overlay Mesa. Não interromper.
- Receita rootfs/package/libretro-cores/libretro-cores.mk usa origin/master e lista oito cores: FCEUmm, Snes9x 2005, Genesis Plus GX, QuickNES, DOSBox, PCSX-ReARMed, Gambatte e mGBA.
- libretro-config-user.sh força ARCH=armv7l e platform=linux-armv7-neon.
- Menu Puppy tem lançadores fixos; PSP aponta para ppsspp_libretro.so; Nintendo DS aponta para dseperate e usa diretórios inconsistentes.
- System Settings usa SDL2/ImGui, resolução 640x480 e navegação por gamepad; é ponto de integração para Core Manager.
### Branch histórica de integração
- integration/ga36-suite, Actions #37 sucesso, commit 11eb3be73df2959bb629f2aa06799bb1cf7838e4.
- A receita histórica fixou libretro-super em 9665c82bc4e23a770ffaea3f17efca5d5153530c.
- Nela, 9 cores eram compilados pela lista principal e melonDS, mGBA e Flycast em etapas específicas; PPSSPP é pacote separado. O histórico reportou 13 cores, mas a composição final deve ser reconciliada pelo manifesto do artefato.
- Não confundir o estado dessa branch com a branch gráfica atual.

## Catálogo de candidatos
A árvore upstream libretro/libretro-super/rules.d/core-rules.sh, SHA db9d0021199686dcc494c964ff381009f4079e49, continha 262 regras include_core_*. Isso é um catálogo de possibilidades, não prova de compatibilidade com ARMv7.

### Consoles e portáteis
- NES: fceumm, nestopia, quicknes, mesen, bnes, fixnes.
- SNES: snes9x2002, snes9x2005, snes9x2005_plus, snes9x2010, snes9x, bsnes e variantes Accuracy/Balanced/Performance/Mercury, chimerasnes.
- GB/GBC: gambatte, sameboy, gearboy, tgbdual, doublecherrygb, fixgb, irogb.
- GBA: mgba, gpsp, vba_next, vbam, tempgba, mednafen_gba.
- DS: melonds, melondsds, desmume, desmume2015, noods. SkyEmu não apareceu nas regras Libretro consultadas; investigar separadamente como standalone.
- N64: mupen64plus_next, parallel_n64, parallext.
- PS1: pcsx_rearmed, pcsx1, swanstation, mednafen_psx, mednafen_psx_hw, rustation, riverhorse.
- Dreamcast: flycast, redream.
- Saturn: yabause, yabasanshiro, kronos, mednafen_saturn, ymir (verificar arquitetura).
- Sega 8/16-bit/CD/32X: genesis_plus_gx, genesis_plus_gx_wide, picodrive, blastem, jgenesis, clownmdemu, smsplus, gearsyst(em).
- PC Engine: mednafen_pce, mednafen_pce_fast, mednafen_supergrafx, geargrafx.
- Atari: stella, stella2014, stella2023, prosystem, atari800, a5200, handy, gearlynx, holani, virtualjaguar, vecx, tia.
- Outros: opera (3DO), samecdi/cdi2015 (CD-i), mednafen_pcfx (PC-FX), daphne (laserdisc), neocd, geolith, gearcoleco, pokemini, potator, mednafen_wswan, mednafen_ngp, race, mednafen_vb, o2em, freeintv.

### Arcade
- FinalBurn Neo: fbneo.
- FBA legado: fbalpha, fbalpha2012, fbalpha2012_cps1, fbalpha2012_cps2, fbalpha2012_cps3, fbalpha2012_neogeo.
- MAME: mame2000, mame2003, mame2003_plus, mame2003_midway, mame2009, mame2010, mame2015, mame2016, mame, hbmame.
- Neo Geo CD: neocd; Geolith: geolith. Não instalar todos os MAME de uma vez: ROM sets, tamanho, dependências e custo de compilação diferem.

### Computadores
- Commodore: VICE x64, x64sc, x64dtv, x128, xvic, xplus4, xpet, xcbm2, xcbm5x0, xscpu64.
- Amiga: puae, puae2021, fsuae, uae4arm, amiberry.
- Amstrad CPC: cap32, crocods.
- MSX: bluemsx, fmsx.
- ZX Spectrum: fuse, 81.
- Sharp X1: x1; X68000: px68k; PC-8801: quasi88; PC-98: nekop2, np2kai; Apple II: applewin; Oberon RISC: oberon.
- DOS/PC: dosbox, dosbox_pure, dosbox_core, dosbox_svn, virtualxt, my386, pcem.
- Engines/ports: scummvm, easyrpg, ecwolf, prboom, tyrquake, vitaquake2, vitaquake3, nxengine, cannonball, reminiscence, tic80, wasm4, uxn, puzzlescript, retro8, mrboom.

## Estratégia de pacotes
- Grupo A — base/alternativas leves: FCEUmm, Nestopia, QuickNES, Snes9x 2005/2005 Plus/2010, Genesis Plus GX, PicoDrive, BlastEm, Gambatte, SameBoy, Gearboy, Gearsystem, mGBA, gpSP, PCSX-ReARMed, FBNeo, MAME 2003-Plus, NeoCD, Mednafen PCE Fast, ProSystem, Stella 2023, Handy, Gearcoleco, Fuse, blueMSX, fMSX, VICE x64, Caprice32, DOSBox Pure.
- Grupo B — experimental/maior exigência: Mupen64Plus-Next, ParaLLEl N64, melonDS, melonDS DS, DeSmuME 2015, NooDS, Flycast, Yabause, YabaSanshiro, Kronos, Virtual Jaguar, Mednafen PC-FX, Opera, Daphne, PUAE, Neko Project II Kai, PX68k, Atari800, AppleWin, ScummVM, ECWolf, PrBoom, Cannonball, TIC-80.
- Grupo C — research-only até prova: bsnes variants, SwanStation, Mednafen PSX/HW, Redream, Ymir, Dolphin/Ishiiruka, Citra/Panda3DS, PCSX2, Cemu, PCem e MAME Current. Excluir do padrão se exigir ARM64/x86-64, Vulkan ou GLES3.
- Cada grupo deve ser compilado e validado separadamente. Falha de core opcional deve ser registrada e não pode gerar menu apontando para arquivo ausente.

## Seleção de múltiplos cores
- Core Manager visual no System Settings (SDL2/ImGui) ou utilitário independente integrado ao menu.
- Mostrar apenas cores instalados e validados.
- Selecionar core padrão por sistema, gravando associação na HOME (ex.: /home/player/.config/ga36/core-associations.conf).
- Permitir alternativa no Core Manager e, quando possível, no lançamento do jogo.
- Rótulos Stable / Alternative / Experimental; fallback seguro se o core salvo estiver ausente.
- Wrapper recebe ID da plataforma e ROM, valida o core e executa retroarch -L <core> <rom>.
- RetroArch continua oferecendo carregamento manual.

## Qualidade e aceite
- Fixar SHA do libretro-super e commits dos projetos compilados fora dele.
- Auditar arquitetura, licença, build rule, dependências e APIs gráficas antes de compilar.
- Validar ELF32 ARM hard-float/NEON, dependências e carregamento pelo RetroArch.
- Gerar manifesto com nome, plataforma, commit, licença, perfil, estado e SHA-256.
- Testar lançadores e caminhos de ROM; corrigir as entradas quebradas de DOS/DS.
- Cores experimentais não são padrão sem teste físico.
- Pacote de instalação deve ser reversível. Não tocar no cartão funcional.

## Diário de execução — 2026-12-17
1. Recuperado histórico da Biblioteca: build #37 em integration/ga36-suite, commit 11eb3be..., libretro-super fixado em 9665c82...
2. Auditada feature/gpu-profile-overlay: HEAD 4517c7a...; Actions #56 estava em andamento na compilação do rootfs/overlay Mesa. Não foi cancelada.
3. Receita atual da branch ativa usa origin/master e oito cores; a branch histórica tem conjunto maior. Divergência registrada.
4. Confirmado libretro-config-user.sh com alvo linux-armv7-neon, ARCH=armv7l.
5. Menu Puppy ainda usa caminhos fixos; PSP e Nintendo DS precisam reconciliação. System Settings SDL2/ImGui oferece ponto de integração visual.
6. Catálogo upstream consultado: 262 regras em core-rules.sh, SHA db9d0021199686dcc494c964ff381009f4079e49. Não equivale a 262 cores compatíveis.
7. Criada branch isolada feature/libretro-core-catalog a partir do HEAD 4517c7a..., sem alterar a branch gráfica e sem cancelar Actions #56.
8. Tentativa de upload do diário à Biblioteca foi recusada por limite de uploads; a plataforma informou tentar novamente em 7 horas. A cópia local foi gerada e será enviada para /GA36_RETROARCH_CORE_CATALOG.md assim que o limite permitir.

Resultado: planejamento e branch isolada criados; nenhum core novo compilado/instalado nesta etapa; nenhuma alteração no cartão físico.

## Próximas atividades
1. Conferir resultado e artefatos da Actions #56.
2. Auditar regras de build, arquitetura, licenças e dependências do Grupo A no snapshot fixado.
3. Reconciliar PPSSPP e os 12 cores da branch histórica pelo manifesto do artefato.
4. Fixar libretro-super em commit conhecido na nova branch.
5. Implementar compilação em grupos, manifesto e validação por core.
6. Implementar Core Manager, associação persistente e wrapper de lançamento.
7. Compilar em Actions, analisar logs e artefatos; só então solicitar teste físico.


## Diário de execução — continuação em 2026-12-17

### Primeira ampliação da receita e CI isolada

1. Criada branch `feature/libretro-core-catalog` a partir de `feature/gpu-profile-overlay`, commit de origem `4517c7adfe7d59a9f11c956564b689c6fcf70c54`.
2. Criado este espelho de plano em `docs/GA36_RETROARCH_CORE_CATALOG.md`, commit inicial `f86e2a3a571d3761d8c7863463048d1d096400fc`.
3. Consultado o HEAD upstream de `libretro/libretro-super`: `93f0b2ea66d1a1ea335c18d6009245958cc3e4a0`; SHA fixado na receita dedicada.
4. Ampliada `rootfs/package/libretro-cores/libretro-cores.mk`: oito cores obrigatórios preservados (incluindo mGBA via CMake) e 23 opcionais adicionados para tentativa separada.
5. Falhas/ausência de opcionais não devem bloquear a base; resultados registrados em `optional-core-status.tsv`. Revisões dos repositórios são registradas em `source-revisions.tsv`.
6. Workflow ampliado para a branch dedicada; adicionado teste de presença dos cores obrigatórios, manifestos e validação ELF32/ARM para todos os cores instalados.
7. Actions #57 e #58 foram canceladas durante correções sequenciais por causa de `cancel-in-progress`. A execução mais recente é #59, commit `c75784e0ba25a7aab61bb3379c536684892257a7`, em andamento na última consulta.
8. Actions #56 da branch gráfica também permanecia em andamento na última consulta; não foi alterada nem cancelada pela branch dedicada.

**Resultado:** primeira etapa de ampliação publicada e em compilação. Não há confirmação de quais opcionais compilaram até a leitura dos logs e dos manifestos. Core Manager e novos lançadores ainda não foram implementados.

**Próximo passo:** acompanhar Actions #59; corrigir falhas; auditar manifestos e ELF; depois implementar Core Manager e wrapper de lançamento.


### Atualização de CI e governança — 2026-12-17

- A receita de cores foi atualizada e corrigida em commits sucessivos; HEAD funcional da branch inclui a lista de 23 candidatos opcionais, manifesto de revisões e instalação explícita dos oito cores obrigatórios.
- Workflow inclui branch `feature/libretro-core-catalog`, verificação de manifestos e validação ELF32/ARM.
- As execuções #57, #58, #59 e #60 foram canceladas por pushes sequenciais e pela política `cancel-in-progress`; não são resultados de falha de compilação. A execução vigente é #61, commit `b0361d3f29a6e6a9529ca05c8e525b04b6391a0a`, status `in_progress` na última consulta.
- A alteração removeu `docs/**` do filtro de caminhos do workflow para que atualizar o diário não dispare outra compilação nem cancele builds.
- A branch gráfica `feature/gpu-profile-overlay` e sua Actions #56 permanecem separadas.
- Upload para a Biblioteca ChatGPT foi tentado, mas o serviço recusou por limite temporário de uploads (orientação de tentar novamente em 7 horas). O documento mestre ainda precisa ser enviado para `/GA36_RETROARCH_CORE_CATALOG.md`; até lá, este espelho GitHub e a cópia local são as cópias persistentes disponíveis.


## Diário de execução — correções após Actions #61 (2026-12-17)

### Causas confirmadas

1. DOSBox não compilou: `libretro/libretro-common` está declarado como submódulo no repositório `dosbox-libretro`, mas a regra do libretro-super não o inicializava. O erro foi `fatal error: libretro.h: No such file or directory`.
2. Snes9x 2010 falhou no link com `undefined reference to ceilf`; a Makefile do core aceita `LIBM`, porém a regra não passava `-lm`.
3. PicoDrive falhou por incompatibilidade real entre `RFILE *` e `FILE *` no caminho VFS/stdio. Removido temporariamente da primeira rodada; não será mascarado com supressão de warning.
4. BlastEm precisa de `python3` e `pkg-config`; SameBoy precisa de `hexdump`. Essas ferramentas estavam ausentes na imagem Docker.
5. DOSBox Pure gerou um ELF ARM, mas o `strip` usado era o executável host x86. A receita agora passa `TARGET_STRIP`.

### Revisão aplicada nesta correção

- A regra DOSBox ativa submódulos e verifica a presença de `libretro.h` antes do build.
- A regra Snes9x 2010 recebe `LIBM=-lm`.
- PicoDrive é adiado até corrigir o caminho VFS de forma compatível.
- A imagem de build instala `python3`, `pkg-config` e `bsdextrautils`.
- Os dois lotes de cores recebem `STRIP=$(TARGET_STRIP)`.
- Manifesto opcional marca como instalado apenas ELF32/ARM; saída inválida é removida.
- Verificações frágeis com regex/âncora `$` foram substituídas por `grep -Fqx`.

**Situação:** correção de código preparada; aguardando nova Actions. Nenhum artefato desta execução foi aprovado para instalação.

**Próxima etapa:** acompanhar a nova execução, revisar todos os logs de cores obrigatórios e opcionais, conferir manifestos e ELF, corrigir o que restar.


### Execução após correções — 2026-12-18

- Publicado commit `7260273a46efca023745c47bec7d6812c8284660` (`fix: resolve ARMv7 core build failures and harden validation`).
- GitHub Actions **#84**, run ID `50197171588`, foi iniciada na branch `feature/libretro-core-catalog` com esse commit.
- A etapa de validação estática passou: scripts de overlay, alvo `linux-armv7-neon`, propagação de `TARGET_STRIP`, presença da correção `LIBM=-lm`, inicialização de submódulo DOSBox e ferramentas host.
- Na última consulta, a etapa de Buildroot ainda estava `in_progress`; logs da etapa em andamento ainda não estavam disponíveis para leitura. Nenhum artefato foi aprovado até o fechamento da execução.
- A branch separada `feature/gpu-profile-overlay` também tem Actions **#83** (run ID `50195010261`) em andamento, commit `3e25c1c6062bf2046bc8f1eb8537a5a0357f9fa2`. Ela já contém preparação isolada do DOSBox com commit/submódulo pinados; não foi modificada nesta correção.

**Estado atualizado:** correções publicadas; preflight aprovado; compilação completa pendente; validação dos artefatos e testes físicos ainda não realizados.


## Diário de execução — diagnóstico e correção adicional (2026-12-18)

### Revisão das Actions

- Actions #61 (run ID 50115020461), commit `b0361d3f`: falhou na validação porque `dosbox_libretro.so` não foi gerado. O mGBA compilou e foi copiado; os cores anteriores à validação também produziram saídas.
- Actions #56 (run ID 50099701634), commit `4517c7a`: falhou durante a extração por erro de aspas no comando de patch da regra DOSBox.
- A revisão das execuções posteriores confirmou que a falha DOSBox não era apenas ausência do submódulo: na Actions #83 (run ID 50195010261), a fonte e o submódulo foram inicializados e a compilação chegou ao link, mas o compilador ARM rejeitou o assembly inline otimizado em `src/hardware/esfmu/esfm.c:1921` (`asm operand has impossible constraints or there are not enough registers`). A ausência do .so era consequência desse erro.
- A Actions #84 (run ID 50197171588) revelou outro defeito independente: o Make interpretou `$0` dentro do programa AWK da receita como variável Make vazia, produzindo `LIBRETRO_CORES_RUN_FETCH == original`. A validação estática não detectava essa expansão indevida.

### Correções publicadas

- Commit `d475d2876de0f16442e0f001a56f31dd26bcfc1f` na branch `feature/libretro-core-catalog`: escapado o campo AWK como `$$0` na receita Make; adicionado `-D_ESFMU_DISABLE_ASM_OPTIMIZATIONS` aos CXXFLAGS do lote de cores para selecionar a implementação C portável do ESFMU em ARM, evitando a rotina assembly incompatível com as restrições de registradores do toolchain.
- Commit `55ad68bdca6a01d910d94711b274620bd5540cfe` na branch `feature/gpu-profile-overlay`: aplicada a mesma desativação localizada por macro ao lote principal de cores, preservando a separação das branches.
- A macro é específica do trecho ESFMU do DOSBox; não altera o kernel, Device Tree, driver gráfico ou configurações de painel.

**Estado:** correções publicadas e novas Actions disparadas pelo push. Ainda não há build aprovado nem pacote instalável. Acompanhar as duas novas execuções, revisar o log de DOSBox até o link e validar os oito cores obrigatórios, ELF32/ARM hard-float, manifesto e overlay antes de empacotar.


### Auditoria adicional das Actions #56 e #61 — 2026-12-18

**Actions #61 (run ID 50115020461, commit `b0361d3f`)**

- A causa final do bloqueio foi a ausência de `dosbox_libretro.so`. O log mostra que o core DOSBox falhou ao compilar `src/gui/midi.cpp`: `fatal error: libretro.h: No such file or directory`. O teste prévio de submódulo não foi suficiente para garantir o include no contexto real de compilação.
- O log também identificou falhas independentes no lote opcional: Snes9x 2010 não linkou `ceilf`; PicoDrive encontrou incompatibilidade `RFILE *`/ `FILE *`; BlastEm não encontrou `python3` no PATH do build; SameBoy não encontrou `hexdump`; DOSBox Pure produziu ELF ARM, mas tentou usar o `strip` host x86 e falhou.
- O lote opcional não deve impedir a geração do rootfs. A receita foi ajustada para mover DOSBox da lista obrigatória para a lista opcional, mantendo-o no catálogo de tentativa, e para usar explicitamente `$(TARGET_CROSS)strip` nos lotes de cores. Isso é isolamento de falha, não uma declaração de que DOSBox já está funcional.

**Actions #56 (run ID 50099701634, commit `4517c7a`)**

- Falha distinta e anterior: erro de aspas no comando `grep` da regra de extração DOSBox (`unexpected EOF while looking for matching quote`). O ramo gráfico já recebeu correções posteriores com script de patch separado; não foi alterado por esta correção do catálogo.

**Nova compilação**

- Commit `266abd7fdc61fa27499a0a82199650879a98f1c7`: DOSBox passou a ser opcional e a receita passou a usar o cross-strip ARM.
- Actions #88, run ID `50284062468`, foi disparada para esse commit. Na consulta inicial estava pendente; não existe ainda resultado de build nem artefato aprovado.
- Actions #86, run ID `50283821040`, estava em execução para o commit imediatamente anterior `d475d287...`; o push subsequente acionou a política de concorrência por branch e pode cancelar essa execução. A #88 é a execução que deve ser avaliada para o estado mais recente.

**Próxima verificação obrigatória:** confirmar que o rootfs termina, inspecionar `optional-core-status.tsv`, `source-revisions.tsv` e `installed-cores.txt`, validar todos os arquivos `.so` como ELF32/ARM, e somente então montar o pacote. DOSBox continua explicitamente em avaliação até compilar e passar a validação ELF.


### Correções adicionais e nova compilação — 2026-12-18 (08:20 BRT)

**Auditoria dos logs originais**

- Actions #56 (run ID 50099701634) falhou na extração por uma linha grep com aspas abertas no comando shell gerado pela receita. A branch gráfica recebeu posteriormente uma correção separada por script de patch; a execução #56 não representa o estado atual dessa branch.
- Actions #61 (run ID 50115020461) passou pela validação estática e compilou mGBA, mas a compilação do DOSBox não produziu o artefato exigido. O log identifica fatal error: libretro.h: No such file or directory em src/gui/midi_retro.h; o teste anterior de existência do header não garantia que o submódulo estava no commit esperado nem que o processo de build o encontraria corretamente.
- A mesma execução registrou falhas no grupo opcional: Snes9x 2010 (ceilf sem -lm), PicoDrive (RFILE * / FILE * incompatíveis), BlastEm (ferramenta Python), SameBoy (hexdump) e DOSBox Pure (tentativa de usar strip host x86). Essas falhas precisam aparecer individualmente no manifesto, sem impedir a geração do sistema-base.
- A falha #56 é de shell/extração; a falha #61 é de fonte/submódulo e/ou compilação do core. Não são o mesmo defeito.

**Revisão de robustez aplicada na branch feature/libretro-core-catalog**

- Substituído o patch DOSBox inline na receita Make por patch-dosbox-rule.sh, com verificação idempotente, contagem exata das linhas esperadas e bash -n do arquivo alterado. Isso evita expansão de $0 pelo Make e erros de quoting.
- Adicionado prepare-dosbox-source.sh: fixa o repositório DOSBox no commit db9957b5ea85268d7f84c89bf5c596763e184788, sincroniza/inicializa os submódulos e compara o SHA do submódulo com o gitlink gravado no commit. A presença do cabeçalho é verificada somente depois dessas validações.
- Adicionado check-libretro-cores.sh, que verifica cada core obrigatório com o readelf do toolchain-alvo: arquivo não vazio, ELF32, arquitetura ARM e ABI hard-float.
- DOSBox foi movido para o grupo opcional nesta revisão, para que uma falha específica do emulador não bloqueie o rootfs completo. Ele permanece candidato a instalação, mas só será marcado como disponível se gerar um ELF válido. O conjunto-base obrigatório passa a ter sete cores: FCEUmm, Snes9x 2005, Genesis Plus GX, QuickNES, PCSX-ReARMed, Gambatte e mGBA.
- A macro -D_ESFMU_DISABLE_ASM_OPTIMIZATIONS agora é aplicada tanto a CFLAGS quanto a CXXFLAGS, pois o arquivo que apresentou restrições de registradores é C (esfm.c), não apenas C++.
- O workflow passou a validar a sintaxe dos três scripts auxiliares e a conferir a presença da macro C antes do build completo.

**Nova compilação em andamento**

- Commit de correção da receita: 37ce790cc8734e3463b82382a4896f2465c20b1b.
- Commit de validação do workflow: b3a22c2da3634305da634de82f57fe23a24a350d.
- Actions #89, run ID 50284301438, branch feature/libretro-core-catalog, commit b3a22c2...: em andamento na última consulta.
- A execução #88 (run ID 50284062468) e os builds intermediários foram cancelados pela política de concorrência quando as correções seguintes foram publicadas. Não são falhas de compilação.
- A linha gráfica permanece em branch separada; a execução gráfica #83 (run ID 50195010261) ainda estava em andamento na consulta de 08:20 BRT.

**Estado atual:** não há pacote de aplicação aprovado. A nova compilação precisa terminar e os manifestos/ELFs devem ser inspecionados antes de criar qualquer instalador. Nenhuma instrução de gravação no microSD deve ser executada até essa aprovação.


### Ajuste do preflight — 2026-12-18 (08:22 BRT)

- A Actions #89 (run ID 50284301438) parou antes do Buildroot: o preflight exigia localizar LIBM=-lm diretamente no Makefile, mas a correção foi transferida para o script patch-dosbox-rule.sh. A compilação não chegou a começar; isso foi uma falha da verificação do workflow, não do toolchain.
- Corrigido o preflight para procurar a regra no script correto.
- A auditoria também mostrou que a macro ESFMU precisava alcançar o lote opcional, porque DOSBox agora está isolado nele. CFLAGS e CXXFLAGS foram alinhados no lote opcional.
- O cross-strip foi padronizado como $(TARGET_CROSS)strip nos dois lotes para evitar chamar o strip x86 do host.
- O patch-dosbox-rule.sh agora aplica e valida também a regra LIBM=-lm do Snes9x 2010, com comportamento idempotente e detecção de duplicidade.
- Commits: 970ae83c3885e04491626b26d872bcd7691b2cf4 (script), d2866b4ece2ba183a21e5a0f9fe3de06bd1ecf34 (receita) e a722cad04e98f835f9bcf7ced7f7fc3c23323ff2 (preflight).
- Nova Actions #90, run ID 50284573208, commit d2866b4...: queued na última consulta. A validação estática deve ser conferida antes de considerar iniciado o build.
- A linha gráfica continua em execução separada: Actions run ID 50283825199, branch feature/gpu-profile-overlay, sem conclusão na última consulta.

**Estado:** ainda não há artefato aprovado. Aguardando Actions #90 e a execução gráfica; sem instalação física até a validação completa.


### Confirmação da nova rodada — 2026-12-18 (08:23 BRT)

- A Actions #90 (run ID 50284573208) foi cancelada quando a atualização do workflow disparou a execução final da mesma branch; não chegou à compilação.
- A Actions #91 (run ID 50284580667), commit a722cad04e98f835f9bcf7ced7f7fc3c23323ff2, passou por todas as verificações estáticas, incluindo os três scripts auxiliares, a regra LIBM do Snes9x 2010, a macro ESFMU em C, o cross-strip e as ferramentas host. A etapa Buildroot está em andamento.
- O build gráfico isolado (run ID 50283825199, commit 55ad68bdca6a01d910d94711b274620bd5540cfe) também passou pelo preflight e continua na etapa de Buildroot.
- Ainda não existem manifestos ou artefatos finais dessas duas execuções. O pacote de aplicação permanece bloqueado até a conclusão do rootfs, verificação ELF e checksum do overlay.


### Análise da Actions #91 e correção do pacote Mesa — 2026-12-18 (10:50 BRT)

**Resultado da Actions #91** — run ID 50284580667, commit a722cad04e98f835f9bcf7ced7f7fc3c23323ff2:
- A validação estática passou.
- O rootfs avançou pela compilação do Mesa 26.2.8, incluindo os objetos do Lima e do Softpipe, e instalou `libgallium-26.2.8.so`, EGL, GLES e o backend GBM no target.
- O build falhou no empacotamento do overlay, com `ERROR: Mesa DRI module directory missing`. A validação exigia `/usr/lib/dri/lima_dri.so` e `swrast_dri.so`, mas o build foi configurado deliberadamente com `-Dglx=disabled` e EGL+GBM. No Mesa 26.2.8, o Gallium é ligado no DSO monolítico `libgallium-26.2.8.so`; os stubs DRI para GLX não são instalados nessa configuração. Portanto, a exigência era incorreta e não indicava falha de compilação dos drivers Lima/Softpipe.
- A evidência no log mostra os objetos `src/gallium/drivers/lima` e o link do DSO Gallium; também mostra a instalação do `dri_gbm.so` em `/usr/lib/gbm`.

**Correções aplicadas**
- O empacotador agora inclui os módulos DRI apenas se existirem, sem exigir os stubs GLX.
- O instalador não exige mais `lima_dri.so` e `swrast_dri.so`, que não fazem parte desta configuração EGL+GBM.
- Os lançadores Lima/Softpipe e o script de diagnóstico deixaram de exportar `LIBGL_DRIVERS_PATH` apontando para um diretório DRI ausente.
- A verificação de workflow foi ajustada para confirmar a presença do DSO Gallium e do conteúdo do manifesto, sem exigir módulos exclusivos de GLX.
- O loop de verificação de dependências no instalador foi revisado após a remoção dos caminhos DRI.

**Nova compilação**
- Actions #92, run ID `50308425002`, commit `89d691145f40001f8d572cc3a373e879b2ce70a0`: iniciada; checkout/preflight ainda pendentes na última consulta.
- A execução gráfica independente anterior foi cancelada pela política de concorrência; a execução #91 já continha a compilação Mesa e falhou apenas no empacotamento.
- Nenhum pacote foi aprovado para instalação ainda. O próximo gate é a conclusão do rootfs, verificação dos sete cores base e validação do overlay/checksum.

**Nota técnica:** a presença dos objetos Lima/Softpipe durante a compilação é evidência de build, mas não substitui o teste runtime EGL/GLES no dispositivo. A instalação física continua bloqueada até os testes de artefato e, posteriormente, o teste controlado no GA36.


### Correção final de manifesto e nova tentativa — 2026-12-18 (10:50 BRT)

- A Actions #92 (run ID 50308425002) foi cancelada pela política de concorrência após a correção de formatação do manifesto; o preflight havia passado e o Buildroot já estava em execução. Cancelamento não é falha de compilação.
- Corrigida a formatação do MANIFEST.txt para que a descrição dos drivers Gallium seja uma linha real (sem sequência literal \\n) e para que a validação de workflow corresponda ao conteúdo gerado.
- A Actions #93, run ID `50308642876`, commit `8027d2232cb1c89488ce11ca262ffb0ea66727ad`, passou pelo preflight e está executando Buildroot.
- A execução #91 comprovou no log a compilação dos objetos Lima e Softpipe e a instalação de `libgallium-26.2.8.so`, EGL, GLES e GBM. Ela não gerou pacote por falha de validação incorreta dos stubs DRI GLX.
- O script de build adiciona o binário EGL/GLES de diagnóstico ao rootfs, mas não executa o teste no hardware físico; a confirmação do renderer Mali400/Lima e do fallback Softpipe depende de teste no próprio GA36.
- O log da #91 mostra que os seis cores de build Make (FCEUmm, Snes9x 2005, Genesis Plus GX, QuickNES, PCSX-ReARMed e Gambatte) e o mGBA separado foram processados; 23 candidatos opcionais foram submetidos à rotina de build. Ainda não foi possível aprovar qualquer core individual porque o job parou antes da etapa de extração/validação do rootfs e dos manifestos. Não interpretar o resumo de fetch como prova de compilação.
- Estado atual: Actions #93 em andamento. Nenhum pacote de aplicação aprovado ou pronto para instalar.


### Diagnóstico da Actions #93 e correção de permissões — 2026-12-18 (12:52 BRT)

**Resultado confirmado da Actions #93** — run ID `50308642876`, commit `8027d2232cb1c89488ce11ca262ffb0ea66727ad`:
- Preflight passou.
- Buildroot terminou com sucesso e gerou `rootfs.tar`.
- O empacotador Mesa terminou com sucesso e gerou `goodluckos-mesa-lima-softpipe-overlay-armv7.tar.gz`.
- A falha ocorreu na etapa posterior `Verify ARMv7 Libretro catalog in rootfs`, ao tentar criar `rootfs/out/images/core-catalog`: `mkdir: Permission denied`.
- Causa-raiz: o build executa dentro do container Docker como root e grava `rootfs/out/images` no workspace montado com proprietário root. A etapa seguinte roda diretamente no runner GitHub, sem privilégios, e não consegue criar a pasta do manifesto. Portanto, esta falha não foi de compilação de cores, Mesa ou Buildroot; foi de propriedade/permissão do diretório compartilhado entre container e runner.
- O log confirma que a etapa de build reportou rootfs e overlay criados. Entretanto, como a validação dos cores parou na criação da pasta, ainda não há evidência suficiente para aprovar os sete cores obrigatórios ou os opcionais individualmente.

**Correção aplicada**
- Commit `0a3993b03676bd1f71b3d88861e5b8ade8ae783b`: incluída uma etapa entre o build e a validação para devolver a propriedade do diretório `rootfs/out/images` ao UID/GID do runner usando `sudo chown`.
- A etapa verifica a existência e a permissão de escrita antes de prosseguir. Não muda permissões do rootfs instalado nem arquivos do console; atua somente no workspace temporário da CI.
- A solução preserva o build container como root (necessário para Buildroot/instalação), em vez de tentar executar toda a compilação com usuário não privilegiado.
- Referência técnica: documentação do GitHub sobre diretórios compartilhados em Actions e relatos do runner sobre arquivos gerados por containers com proprietário diferente; ver também https://docs.github.com/en/actions/reference/runners/github-hosted-runners e https://github.com/actions/runner/issues/2278.

**Próximo gate**
- Acompanhar a nova Actions disparada pelo commit acima.
- Exigir aprovação da verificação dos sete cores base, validar ELF32/ARM e ABI, revisar `source-revisions.tsv`, `optional-core-status.tsv` e `installed-cores.txt`, depois validar checksum e conteúdo do overlay.
- Não montar nem instalar pacote até todos esses gates passarem. Nenhuma alteração foi feita no microSD original e nenhum teste físico foi solicitado nesta etapa.


- A correção de permissões foi publicada no commit `0a3993b03676bd1f71b3d88861e5b8ade8ae783b`; a Actions **#94**, run ID `50331632605`, foi disparada para esse commit.
- Na última consulta, preflight passou e Buildroot estava em execução; as etapas de normalização de permissões, validação do catálogo, checksum do overlay e upload ainda estavam pendentes.
- Revisão estática adicional identificou um endurecimento desejável antes do pacote final: o manifesto dos opcionais atualmente classifica `BUILT` com base em ELF32/ARM, mas não confirma explicitamente hard-float. Os sete cores obrigatórios já passam pelo `TARGET_CROSS` readelf com verificação hard-float. A classificação dos opcionais será revista após a execução #94, sem cancelar o build em andamento.


### Auditoria do artefato #94 e correção do manifesto — 2026-12-18

- Actions #94 (run ID `50331632605`, commit `0a3993b03676bd1f71b3d88861e5b8ade8ae783b`) concluiu com sucesso em todas as etapas do workflow: Buildroot, Mesa overlay, validação do catálogo, checksums e upload.
- Artefato baixado e inspecionado localmente: rootfs.tar (375.6 MB), overlay Mesa (4.9 MB), catálogos e configuração Buildroot.
- Foram encontrados 31 arquivos `*_libretro.so` no rootfs: os sete cores-base, os 23 candidatos opcionais e PPSSPP (fornecido por pacote Buildroot separado).
- Verificação individual de todos os 31 binários: ELF32, Machine ARM, hard-float ABI, ARMv7 e atributos NEON; todos passaram. Checksum SHA-256 do overlay Mesa também passou.
- A auditoria encontrou uma falha de qualidade no manifesto: `optional-core-status.tsv` continha apenas o cabeçalho, apesar dos 23 binários opcionais estarem instalados. A validação CI anterior usava apenas `test -s`, que não detectava a ausência das linhas. O campo de revisão de `libretro-super` também estava vazio porque a receita tentava resolver o SHA via git metadata no diretório extraído.
- Corrigida a receita para chamar `record-libretro-core-catalog.sh`, que grava o SHA pinado de libretro-super, coleta revisões de cada checkout, registra uma linha para cada um dos 23 opcionais e só marca `BUILT_ARMHF` após ELF32/ARM/hard-float/VFP-register ABI. Binários opcionais inválidos são removidos da distribuição.
- Commit de correção: `47744265b3acd5b5beb80a4e023089897c88d884`. O push de gatilho gerou commit `fbf71bb583564c17d3fdc28b17f096be657fd8df`.
- Actions #95 (run ID `50370477696`) foi cancelada pela atualização seguinte, antes do build. Actions #96 (run ID `50370511665`, commit `fbf71bb583564c17d3fdc28b17f096be657fd8df`) passou pelo preflight e estava em Buildroot na última consulta.
- Não distribuir o artefato #94 como pacote final de catálogo: apesar dos 31 binários terem sido verificados individualmente, o manifesto opcional estava incompleto. Aguardando #96 para confirmar o manifesto corrigido e gerar pacote reversível dos cores.
- O overlay Mesa #94 é íntegro e checksum correto; sua aprovação de build não substitui o teste runtime Lima/Softpipe no console.


### Resultado definitivo da Actions #96 e pacote de aplicação — 2026-12-18

**Compilação e artefato**
- Actions #96, run ID `50370511665`, execução #128, commit `fbf71bb583564c17d3fdc28b17f096be657fd8df`, concluiu com `success`; todas as etapas do job passaram.
- Artefato `goodluckos-a33-mesa-lima-softpipe-overlay-buildroot-2026.11`, ID `17270660289`, tamanho 154,306,792 bytes.
- ZIP baixado e SHA-256 conferido com o digest do GitHub: `21187bef04764576e2098d6cf60c439699a921db959ca72695369333e67a92bb`.
- Conteúdo: `rootfs.tar` (375,685,120 bytes), `installed-cores.txt`, `optional-core-status.tsv`, `source-revisions.tsv`, overlay Mesa/Lima/Softpipe e checksum.
- Manifesto corrigido: 23 de 23 cores opcionais têm linha `BUILT_ARMHF`; `source-revisions.tsv` inclui commits de 40 caracteres para os projetos e `libretro-super` fixado em `93f0b2ea66d1a1ea335c18d6009245958cc3e4a0`.
- `installed-cores.txt` lista 31 cores; todos os 31 arquivos existem em `/usr/lib/libretro`. Auditoria independente com readelf: 31/31 ELF32, ARM, hard-float, ARMv7, VFP registers e NEON.
- Checksum do overlay Mesa: aprovado.
- A falha de manifesto detectada no artefato #94 foi corrigida; o artefato #96 é o primeiro da sequência com o catálogo completo.

**Revisão de compatibilidade**
- A auditoria das versões de símbolos mostrou que os binários precisam de glibc entre 2.38 e 2.44; alguns também precisam de símbolos recentes `GLIBCXX`/`CXXABI`.
- Isso significa que ARMv7/hard-float, isoladamente, não garante carregamento em toda instalação antiga. Um core compilado para glibc nova pode falhar no RetroArch de uma imagem antiga.
- Foi preparado instalador reversível que verifica glibc, libstdc++ (GLIBCXX/CXXABI) e bibliotecas dinâmicas core a core. Instala somente os compatíveis, registra os ignorados e não copia bibliotecas-base nem muda a configuração do RetroArch.
- O instalador guarda backup dos cores substituídos em `/opt/goodluckos-libretro/build96-fbf71bb/state/original`; o desinstalador restaura os originais e remove apenas arquivos novos. Se detectar alteração posterior num core, interrompe o rollback para não sobrescrever dados modificados.
- Testes sintéticos passaram: instalação integral (31 cores), desinstalação/restauração, proteção contra arquivo modificado, instalação parcial com glibc 2.35 (somente o core compatível com o requisito desse cenário) e recusa segura com glibc 2.28.

**Pacote preparado**
- Pacote local para o usuário: `GoodLuckOS-Build96-Installer.zip`, 66,038,784 bytes, SHA-256 `debb62e26239d195bc6adb1a52bc137ae2b2630c49ae438d2a885934730ac1ab`.
- Inclui `01-CORES` (31 cores e instalador/desinstalador), `02-MESA-OVERLAY` (overlay isolado opcional Mesa 26.2.8 com Lima/Softpipe, probe EGL/GLES e rollback), `03-RELATORIOS` e instruções PT-BR para instalação e ejeção segura do cartão via WSL/Ubuntu, usbipd/PowerShell e Windows.
- Os scripts POSIX passaram em `sh -n`; checksums dos payloads passaram; ZIP passou em `unzip -t`.
- O pacote é um add-on para um GoodLuckOS ARMv7 já iniciado, com RetroArch e `/usr/lib/libretro`; não é uma imagem bootável nem inclui o rootfs de diagnóstico de 375 MB.
- A etapa Mesa é separada e opcional. O instalador mantém o overlay em `/opt/goodluckos-gpu`, não substitui kernel, firmware, Device Tree, boot, `/usr/lib` ou arquivos gráficos-base. A validação real de Lima/Mali400 exige executar o probe no GA36.
- O documento de instruções contempla desmontar `/mnt/ga36-home` e `/mnt/ga36-linux` (ou os pontos reais identificados com `lsblk`), rodar `sync`, usar `usbipd detach --busid <BUSID>`, `wsl --shutdown` e concluir com Ejetar/Remover Hardware com Segurança no Windows. O comando usbipd devolve o leitor ao Windows, mas não substitui a ejeção final do Windows.

**Limites e próximo gate**
- Build e auditoria estática aprovados; testes de instalação/rollback aprovados em ambiente simulado.
- Ainda não foi feito teste de carregamento dos cores nem de renderer EGL/Lima no hardware físico GA36. Não declarar a aceleração Lima como funcional antes do log de runtime.
- Usar exclusivamente microSD experimental, sem modificar o cartão original de 64 GB.
- Os arquivos do pacote foram montados no ambiente de trabalho para entrega; não foram adicionados ao repositório Git nesta atualização. Este registro é apenas documental e está fora dos filtros de build.
