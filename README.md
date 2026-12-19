# Space Invaders Z80 — ZX Spectrum 48K / TK95

Copyright (C) 2026 EvandroMassini. Licença: [AGPL-3.0](LICENSE).

Space Invaders completo em **assembly Z80** para ZX Spectrum 48K e TK95
(TAP de ~3,5 KB, som AY-3-8912), **escrito integralmente por um agente de
código local operando com um modelo de linguagem de pesos abertos de ~35B
parâmetros** — sem modelos comerciais e sem nuvem no fluxo de desenvolvimento.

## O jogo

- Enxame de **40 invasores** (5 fileiras × 8 colunas): squid (30 pts),
  crab (20 pts) e octopus (10 pts).
- A formação marcha de um lado ao outro e **desce e acelera conforme é
  dizimada** — a fileira viva mais baixa define a velocidade da marcha e o
  compasso da música.
- **4 escudos** que absorvem tiros, com **erosão cumulativa**: cada tiro que
  os atinge remove pixels (~10–16% da massa do escudo atingido) e a erosão
  **persiste entre ondas** — a dificuldade cresce com o desgaste real dos
  escudos, não com um contador de ondas.
- **Nave-mãe (UFO)** cruza o topo periodicamente e vale bônus aleatório de
  100/150/300 pontos.
- **3 vidas**, pausa breve pós-abate (a nave reposiciona e pisca), placar
  limitado a 999.
- **Ondas infinitas**: ao abater os 40 invasores, uma nova onda reinicia a
  formação (score e vidas preservados; escudos mantêm a erosão).
- Game over após perder as 3 vidas → tela "FIM DE JOGO" (5 s) → tela de
  apresentação → qualquer tecla reinicia.

### Controles

| Tecla    | Ação                                 |
| -------- | ------------------------------------ |
| `O`      | mover para a esquerda                |
| `P`      | mover para a direita                 |
| `SPACE`  | atirar (um tiro por vez)             |
| qualquer | inicia o jogo (a partir da abertura) |

## Recursos técnicos

- **Vídeo**: 256×192, bitmap em `$4000–$57FF` (layout ZX), atributos em
  `$5800–$5AFF`, PAPER 0, borda preta. Sprites 16×8 (naves), 24×16 (escudos)
  e 8×8 (tiros/explosões), todos validados byte a byte.
- **Som**: AY-3-8912 (portas `$FFFD`/`$BFFD`). Marcha musical no canal A com
  volume estável do início ao fim; efeitos no canal B (blip de tiro, explosão
  com ruído), mixer reconfigurado por efeito; AY mudo na abertura e no game over.
- **HUD**: placar e vidas na linha 0, redesenhados somente quando mudam
  (evita tearing/piscar do feixe).
- **Tamanho**: ~3,5 KB de TAP (código + dados), com loader BASIC
  (`LOAD "" CODE` + `RANDOMIZE USR`).

## Autoria: modelo local de pesos abertos

Todo o código (`base.asm`, ~2.400 linhas) foi escrito por **um agente de
código (OpenCode) operando com um modelo local de pesos abertos — Qwen
35B-A3B, quantizado IQ3_XXS, servido pelo Ollama na máquina do autor**.
Nenhum modelo comercial ou de nuvem foi usado para escrever o jogo.

O desenvolvimento foi **incremental, em 23 fases pequenas e verificadas**:
cada fase era montada com o sjasmplus e testada contra um simulador de ZX
Spectrum em Python (zxsim) como ground truth — vídeo, teclado, interrupções
IM 1 e writes do AY — com validação final no emulador Speccy 5.9.

**Ajuda externa pontual (modelo Claude Sonnet):**

- "desenho" das naves (sprites);
- diagnóstico de um bug de áudio em que uma instrução desativava o som em vez
  de ativá-lo (inversão entre "3E" e "3F", transmitida ao agente via prompt).

**A mensagem do projeto:** modelos de pesos abertos e pequenos (~35B) são
capazes de produzir código funcional para plataformas antigas (Z80), com
vídeo e som reais, quando combinados a um fluxo de trabalho verificado em
etapas pequenas.

## Como compilar e executar

Pré-requisito: [sjasmplus](https://github.com/z00m128/sjasmplus) (assembler
Z80, licença BSD — binário de terceiros, não incluído neste repositório).

        sjasmplus.exe base.asm        ; gera base.tap (0 erros / 0 avisos)

Execute `base.tap` em qualquer emulador de ZX Spectrum 48K/TK95 (ex.: Speccy
5.9) ou carregue em hardware real via fita.

## Estrutura do repositório

| Arquivo    | Descrição                                               |
| ---------- | ------------------------------------------------------- |
| `base.asm` | fonte completo do jogo (assembly Z80 para sjasmplus)    |
| `base.tap` | binário pronto para executar                            |
| `zx48.inc` | constantes/macros do ZX Spectrum 48K (incl. `MAKE_TAP`) |
| `LICENSE`  | AGPL-3.0                                                |

## Licença

AGPL-3.0 — copyleft: works derivadas (inclusive versões modificadas
executadas como serviço de rede) devem ser mantidas sob a mesma licença.
