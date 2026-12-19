;==============================================================================
; zx48.inc - constantes e macros para ZX Spectrum 48K / TK95 (sjasmplus)
;
; Uso tipico (o programa precisa de DEVICE para o MAKE_TAP funcionar):
;
;       DEVICE ZXSPECTRUM48
;       INCLUDE "zx48.inc"
;       ORG 32768
;   start:
;       ...
;       ret
;   code_end:
;       MAKE_TAP "prog.tap", "PROG", start, start, code_end
;
; Monte com:  sjasmplus -I<pasta inc> prog.asm
;==============================================================================

;------------------------------------------------------------------------------
; Rotinas da ROM 48K (enderecos fixos; IY deve valer 5C3Ah ao chama-las)
;------------------------------------------------------------------------------
ROM_PRINT_A     EQU 0x0010  ; RST 10h: imprime o caractere em A no canal aberto
ROM_KEY_SCAN    EQU 0x028E  ; varre o teclado: E = codigo da tecla, D = shift
ROM_BEEPER      EQU 0x03B5  ; som: DE = duracao em ciclos, HL = periodo. Usa IX!
ROM_SA_BYTES    EQU 0x04C2  ; grava na fita: IX = inicio, DE = tamanho, A = flag
ROM_LD_BYTES    EQU 0x0556  ; le da fita: IX, DE, A = flag, SCF antes. CY=1 => ok
ROM_CLS         EQU 0x0D6B  ; limpa a tela inteira usando ATTR_P (23693)
ROM_CHAN_OPEN   EQU 0x1601  ; abre canal: A = 2 tela de cima, 1 de baixo, 3 impressora
ROM_BREAK_KEY   EQU 0x1F54  ; CY=0 se CAPS SHIFT + SPACE estao pressionadas
ROM_OUT_NUM_1   EQU 0x1A1B  ; imprime BC (0..9999) em decimal
ROM_PR_STRING   EQU 0x203C  ; imprime BC bytes a partir de DE (aceita codigos de controle)
ROM_PIXEL_ADD   EQU 0x22AA  ; B = y (0..175, 0 = BAIXO), C = x -> HL = endereco, A = x AND 7
ROM_PLOT_SUB    EQU 0x22E5  ; plota o ponto B = y (0 = BAIXO), C = x. Usa ATTR_T/MASK_T
ROM_DRAW_LINE   EQU 0x24BA  ; linha a partir de COORDS: B=|dy| C=|dx| D=sinal y E=sinal x (+1/-1)
ROM_STACK_BC    EQU 0x2D2B  ; poe BC na pilha do calculador
ROM_PRINT_FP    EQU 0x2DE3  ; imprime (e remove) o numero do topo da pilha do calculador
ROM_CHARSET     EQU 0x3D00  ; bitmap dos caracteres 32..127 (8 bytes cada)

;------------------------------------------------------------------------------
; Mapa de memoria
;------------------------------------------------------------------------------
SCREEN          EQU 0x4000  ; arquivo de pixels (6144 bytes, layout entrelacado)
SCREEN_LEN      EQU 6144
ATTRS           EQU 0x5800  ; atributos: 24 linhas x 32 colunas = 768 bytes
ATTRS_LEN       EQU 768
PRINTER_BUF     EQU 0x5B00  ; buffer da impressora (256 bytes)
SYSVARS         EQU 0x5C00  ; inicio das variaveis de sistema
IY_BASE         EQU 0x5C3A  ; valor que IY DEVE ter para a ROM e as interrupcoes IM 1
UDG_DEFAULT     EQU 0xFF58  ; UDGs (A..U) por padrao, 21 x 8 bytes

;------------------------------------------------------------------------------
; Variaveis de sistema (enderecos decimais conferem com o manual)
;------------------------------------------------------------------------------
SV_LAST_K       EQU 23560   ; ultima tecla lida pela interrupcao (com FLAGS bit 5)
SV_REPDEL       EQU 23561
SV_REPPER       EQU 23562
SV_ERR_NR       EQU 23610
SV_FLAGS        EQU 23611   ; bit 5 = 1 quando ha tecla nova em LAST_K
SV_TV_FLAG      EQU 23612
SV_ERR_SP       EQU 23613
SV_BORDCR       EQU 23624   ; cor da borda * 8 (+ tinta da parte de baixo)
SV_CHARS        EQU 23606   ; endereco do charset MENOS 256 (padrao 0x3C00)
SV_VARS         EQU 23627
SV_CHANS        EQU 23631
SV_CURCHL       EQU 23633
SV_PROG         EQU 23635   ; inicio do programa BASIC (23755 sem interface 1)
SV_E_LINE       EQU 23641
SV_STKEND       EQU 23653
SV_SEED         EQU 23670   ; semente do RND (2 bytes)
SV_FRAMES       EQU 23672   ; contador de quadros, 3 bytes, +1 a cada 1/50 s
SV_UDG          EQU 23675   ; endereco dos UDG
SV_COORDS       EQU 23677   ; x do ultimo PLOT; 23678 = y
SV_S_POSN       EQU 23688
SV_DF_CC        EQU 23684
SV_SCR_CT       EQU 23692   ; contador do "scroll?" - POKE 255 evita a pergunta
SV_ATTR_P       EQU 23693   ; atributo permanente (usado por CLS)
SV_MASK_P       EQU 23694
SV_ATTR_T       EQU 23695   ; atributo temporario (usado por RST 10h e PLOT)
SV_MASK_T       EQU 23696
SV_P_FLAG       EQU 23697
SV_RAMTOP       EQU 23730
SV_P_RAMT       EQU 23732

;------------------------------------------------------------------------------
; Portas de E/S
;------------------------------------------------------------------------------
PORT_ULA        EQU 0xFE    ; OUT: bits 0-2 borda, bit 3 MIC, bit 4 alto-falante
PORT_KEMPSTON   EQU 0x1F    ; IN: bit0 dir, 1 esq, 2 baixo, 3 cima, 4 fogo (1 = ativo)

; Semilinhas do teclado: LD A,KB_xxx / IN A,(0xFE). Bit = 0 => tecla pressionada.
; Bit 0 e a tecla mais externa (listada primeiro).
KB_CAPS_V       EQU 0xFE    ; CAPS SHIFT, Z, X, C, V
KB_A_G          EQU 0xFD    ; A, S, D, F, G
KB_Q_T          EQU 0xFB    ; Q, W, E, R, T
KB_1_5          EQU 0xF7    ; 1, 2, 3, 4, 5
KB_0_6          EQU 0xEF    ; 0, 9, 8, 7, 6
KB_P_Y          EQU 0xDF    ; P, O, I, U, Y
KB_ENTER_H      EQU 0xBF    ; ENTER, L, K, J, H
KB_SPACE_B      EQU 0x7F    ; SPACE, SYMBOL SHIFT, M, N, B

;------------------------------------------------------------------------------
; Cores e atributos: atributo = FLASH*128 + BRIGHT*64 + PAPEL*8 + TINTA
;------------------------------------------------------------------------------
BLACK           EQU 0
BLUE            EQU 1
RED             EQU 2
MAGENTA         EQU 3
GREEN           EQU 4
CYAN            EQU 5
YELLOW          EQU 6
WHITE           EQU 7
A_BRIGHT        EQU 0x40
A_FLASH         EQU 0x80

; Codigos de controle aceitos por RST 10h / PR_STRING
CC_ENTER        EQU 13
CC_INK          EQU 16      ; seguido de 0..9
CC_PAPER        EQU 17
CC_FLASH        EQU 18
CC_BRIGHT       EQU 19
CC_INVERSE      EQU 20
CC_OVER         EQU 21
CC_AT           EQU 22      ; seguido de linha (0..21), coluna (0..31)
CC_TAB          EQU 23

;------------------------------------------------------------------------------
; MAKE_TAP - gera um TAP com loader BASIC + bloco CODE.
;
;   MAKE_TAP "arquivo.tap", "NOME", entrada, inicio, fim
;
;   entrada: endereco chamado por RANDOMIZE USR
;   inicio : primeiro byte do codigo (normalmente o ORG)
;   fim    : endereco logo apos o ultimo byte (um label no fim do programa)
;
; O loader gerado e:  10 CLEAR inicio-1: LOAD "" CODE : RANDOMIZE USR entrada
; Exige DEVICE ZXSPECTRUM48. Use como ULTIMA linha do programa.
; O loader e montado temporariamente no buffer da impressora (0x5B00) apenas
; na memoria do assembler; isso nao afeta o programa em execucao.
;------------------------------------------------------------------------------
        MACRO MAKE_TAP tapfile, tapname, entry, cstart, cend
        ASSERT (cstart) >= 0x5E00, "MAKE_TAP: o codigo deve comecar em 0x5E00 (24064) ou acima; use ORG 32768"
        ASSERT (cend) > (cstart), "MAKE_TAP: o fim do codigo deve ser maior que o inicio"
        ASSERT (cend) <= 0x10000, "MAKE_TAP: o codigo passa de 0xFFFF"
        ASSERT (entry) >= (cstart) && (entry) < (cend), "MAKE_TAP: entrada fora do bloco de codigo"
        ORG 0x5B00
.bas:
        DB 0, 10                        ; numero da linha (big endian)
        DW .l10e - .l10s                ; tamanho da linha
.l10s:
        DB 0xFD                         ; CLEAR
        _ZX_NUM5 (cstart)-1
        DB ':', 0xEF, '"', '"', 0xAF    ; : LOAD "" CODE
        DB ':', 0xF9, 0xC0              ; : RANDOMIZE USR
        _ZX_NUM5 (entry)
        DB 0x0D
.l10e:
        EMPTYTAP tapfile
        SAVETAP tapfile, BASIC, tapname, .bas, .l10e - .bas, 10
        SAVETAP tapfile, CODE, tapname, cstart, (cend) - (cstart)
        ENDM

; Numero BASIC: 5 digitos ASCII + 0x0E + forma inteira de 5 bytes (0..65535).
; Zeros a esquerda sao validos (o valor real esta nos 5 bytes ocultos).
        MACRO _ZX_NUM5 n
        DB '0' + ((n) / 10000) % 10, '0' + ((n) / 1000) % 10, '0' + ((n) / 100) % 10
        DB '0' + ((n) / 10) % 10, '0' + (n) % 10
        DB 0x0E, 0, 0, low (n), high (n), 0
        ENDM
