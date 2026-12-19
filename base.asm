;==============================================================================
; base.asm - Etapa 1: codigo base (fundo escuro) + definicoes das naves/escudo
; Montagem (pasta Teste): sjasmplus.exe --nologo -I..\IA\DOC\Z80\inc base.asm
; Alcance desta fase: APENAS os dados dos desenhos (nave do jogador e escudo).
; Movimentacao, tiros e demais sprites ficam para as proximas fases.
; Sprites validados: ASCII = fonte da verdade (sprite_check.py, 0 divergencias).
;==============================================================================
        DEVICE ZXSPECTRUM48
        INCLUDE "zx48.inc"

        ORG 32768
start:
        di
        ld sp, $BFE0
        ld iy, 5C3Ah
        im 1
        ei
        call limpa_tela          ; fundo escuro: screen=0, attrs=$07
        call ay_init             ; AY mudo antes da apresentacao (sem ruido residual de sessao anterior)
        call tela_apresentacao   ; fase 19: titulo + instrucoes; qualquer tecla inicia
        call inicia_jogo         ; fase 7: inv_vivos (todos vivos) + score
        call desenha_aliens      ; fase 5: invasores estaticos (grade 5x8)
        call desenha_escudos     ; fase 9: escudos estaticos (rows 19-20, cols 4/11/18/25)

loop:
        ld a, (fim_jogo)
        or a
        jr nz, loop_fim          ; fase 10: nave eliminada -> congela
        call desenha_hud         ; fase 16: HUD no topo do loop (feixe ainda na borda) - evita tearing da row 0
        call gerencia_mae        ; fase 21: mae tb na borda (feixe na borda) - evita tearing da row 1
        ld a, (pause_f)          ; fase 15: pausa pos-abate: nave reposiciona e pisca, resto congela
        or a
        jr z, .loop_normal
        dec a
        ld (pause_f), a
        call apaga_nave
        call move_nave           ; permite reposicionar o jogador
        ld a, (pause_f)
        and $10                  ; pisca: bit4 alterna a cada 16 frames
        jr nz, .pause_hide
        call desenha_nave
.pause_hide:
        call fx_tick
        call musica
        halt
        jr loop
.loop_normal:
        call apaga_nave          ; limpa na posicao atual (antes de mover)
        call move_nave           ; atualiza nave_x (O/P, 2px)
        call desenha_nave        ; desenha na nova posicao
        call gerencia_tiro       ; dispara (space) e move o tiro
        call move_invaders       ; fase 6: marcha (TICK_INV=20) + animacao q1/q2
        call gerencia_tiro_ini   ; fase 10: tiro inimigo (move + colisao)
        call fx_tick             ; fase 12: conta frames do efeito (expira -> silencia)
        call musica              ; fase 12: marcha de fundo (passo = 16 - inv_row0)
        halt
        jr loop
loop_fim:
        call fx_tick             ; fase 12: termina efeito pendente (morte) e silencia
        call ay_init             ; silencia tudo (morte/musica) durante FIM DE JOGO + apresentacao
        call tela_fim            ; fase 19: FIM DE JOGO 5s -> apresentacao -> tecla -> reinicia
        jp loop

;------------------------------------------------------------------------------
limpa_tela:                      ; limpa screen (0) e attrs ($07)
        ld hl, SCREEN
        ld de, SCREEN+1
        ld bc, 6143
        xor a
        ld (hl), a
        ldir
        ld hl, ATTRS
        ld de, ATTRS+1
        ld bc, 767
        ld a, $07
        ld (hl), a
        ldir
        ret

;------------------------------------------------------------------------------
; Constantes da nave do jogador (desenho estatico nesta fase).
;------------------------------------------------------------------------------
NAVE_ROW  equ 22
NAVE_ATTR equ $44

;------------------------------------------------------------------------------
; Fase 13: nave mae (UFO) - cruza a row 1 (reservada).
;------------------------------------------------------------------------------
MAE_ROW   equ 1                  ; char row da UFO (row 1 reservada)
MAE_ATTR  equ $42                ; attr bright red: contraste visual c/ icones verdes da row 0
MAE_TICK  equ 500                ; fase 15: frames entre surgimentos (10s; 16 bits)
MAE_VEL   equ 2                  ; pixels por quadro
PAUSE_F   equ 60                 ; fase 15: frames de pausa apos perda de vida (~1s)

;------------------------------------------------------------------------------
cell_base:                       ; entrada: c=row, b=col; saida: hl = ender da linha de pixels de topo da celula
;公式 zxsim: 0x4000 | ((row&0x18)<<8) | ((row&7)<<5) | col
        ld a, c
        and $18
        or $40
        ld h, a                  ; h = (row&0x18)|$40 -> h<<8 = $4000 | ((row&0x18)<<8)
        ld a, c
        and $07
        add a
        add a
        add a
        add a
        add a                    ; a = (row&7)<<5
        ld l, a
        ld a, b
        or l                     ; a = col | ((row&7)<<5)
        ld l, a                  ; l = resultado (or l opera em A, nao em L)
        ret

;------------------------------------------------------------------------------
nave_x:         DB 112           ; posicao x da nave (pixels, 0-240, passo 2)
tiro_x:         DB 0             ; posicao x do tiro (pixels)
tiro_y:         DB 0             ; posicao y do tiro (pixels; 0 = topo)
tiro_ativo:     DB 0             ; 0 = inativo, 1 = ativo

;------------------------------------------------------------------------------
; Fase 6: movimento dos invasores
TICK_INV   equ 20                ; frames entre passos da formacao
inv_row0:  DB INV_ROW0           ; linha de tela da fileira 0 (descida 1row na borda)
inv_off:   DB 0                  ; deslocamento horizontal (celulas, sinalizado: -3..6)
inv_dir:   DB 1                  ; 1 = direita, -1 = esquerda
inv_tick:  DB TICK_INV           ; contador de frames ate o proximo passo
inv_frame: DB 0                  ; 0 = q1, 1 = q2 (animacao)

;------------------------------------------------------------------------------
; Fase 7: colisao tiro x invasor
inv_vivos: DS 40                  ; 1 = vivo, 0 = morto (idx = ri*8 + ci; ri = fileira 0-4, ci = coluna 0-7)
score:     DW 0                   ; pontuacao: squid=30, crab=20, octo=10
vars_marker: DEFB $DE,$AD,$C0,$DE ; sentinela unico para localizar o bloco de vars nos testes
cur_attr:  DB 0                   ; attr da fileira atual (recarregado em e a cada coluna)
cur_tabl:  DW 0                   ; ponteiro da tabela de sprite da fileira atual (recarregado em hl a cada coluna)
score_txt: DS 3                   ; fase 8: digitos decimais do score (idx 0=unidade, 1=dezena, 2=centena)
lbl_txt:   DEFB 'P','L','A','C','A','R',':' ; rotulo estatico do HUD

;------------------------------------------------------------------------------
; Fase 10: tiros inimigos (1 por vez, desce 2px/quadro) + colisao + fim de jogo
;------------------------------------------------------------------------------
TIRO_INI_VEL equ 2                ; pixels por quadro (descida do tiro inimigo)
TICK_INI     equ 60               ; frames entre tentativas de tiro
e_tiro_x:      DB 0               ; x do tiro inimigo (pixels)
e_tiro_y:      DB 0               ; y do tiro inimigo (pixels)
e_tiro_ativo:  DB 0               ; 0 = inativo, 1 = ativo
e_tick:        DB TICK_INI        ; frames ate a proxima tentativa
e_rnd:         DB 0               ; coluna sorteada (e_rnd&7; +=3 por tentativa)
fim_jogo:      DB 0               ; 1 = game over (vidas esgotadas; loop congela)
mus_idx:       DB 0               ; fase 12: nota atual da musica (0-3)
mus_cnt:       DB 0               ; fase 12: frames restantes da nota atual
fx_cnt:        DB 0               ; fase 12: frames do efeito ativo (0 = nenhum)
mae_x:        DB 0               ; fase 13: x da UFO (pixels, passo 2)
mae_ativo:    DB 0               ; fase 13: 1 = ativa (cruzando a row 1)
mae_tick:     DW MAE_TICK        ; fase 13/15: frames ate o proximo surgimento (16 bits)
vidas:        DB 3               ; fase 14: vidas restantes
pause_f:      DB 0               ; fase 15: frames de pausa pos-abate (0 = sem pausa)
hud_score:    DW 0               ; fase 23: ultimo score desenhado (guard p/ skip)
hud_vidas:    DB 0               ; fase 23: ultimas vidas desenhadas (guard p/ skip)

;------------------------------------------------------------------------------
le_tecla:                       ; le O/P (row $DF) e space (row $7F); a: bit0=P, bit1=O, bit2=space
        ld a, $DF
        out ($FE), a
        in a, ($FE)
        cpl
        and $03                 ; bit0=P, bit1=O
        ld b, a
        ld a, $7F
        out ($FE), a
        in a, ($FE)
        cpl
        and $01                 ; bit0=space
        add a
        add a                   ; bit0 -> bit2
        or b
        ret

;------------------------------------------------------------------------------
move_nave:                      ; O (bit1) -> -2px, P (bit0) -> +2px; clamp 0..240
        call le_tecla
        ld b, a
        and $02                 ; bit1 = O
        jr nz, mv_left
        ld a, b                 ; restaura A (and $02 clobberou)
        and $01                 ; bit0 = P
        jr nz, mv_right
        ret
mv_left:
        ld a, (nave_x)
        sub $02
        jr c, mv_zero
        ld (nave_x), a
        ret
mv_zero:
        xor a
        ld (nave_x), a
        ret
mv_right:
        ld a, (nave_x)
        add $02
        cp $F1                  ; 241
        jr c, mv_store
        ld a, $F0                ; 240
        ld (nave_x), a
        ret
mv_store:
        ld (nave_x), a
        ret

;------------------------------------------------------------------------------
apaga_nave:                     ; limpa pixels + attrs $07 na posicao atual (nave_x)
        ld a, (nave_x)
        srl a
        srl a
        srl a
        ld b, a                 ; b = col
        ld c, NAVE_ROW
        call cell_base          ; hl = base(col, row)
        xor a
        ld c, 8
ap_loop:
        ld (hl), a              ; limpa col
        push hl
        inc hl
        ld (hl), a              ; limpa col+1
        pop hl
        inc h                   ; hl += $100
        dec c
        jr nz, ap_loop
        ld hl, ATTRS + NAVE_ROW*32
        ld a, b
        ld e, a
        ld d, #0
        add hl, de
        ld a, $07
        ld (hl), a
        inc hl
        ld (hl), a
        ret

;------------------------------------------------------------------------------
desenha_nave:                   ; desenha a nave (frame 0, fase o=0) em nave_x, attr $44
; 16px = 2 celulas; 2 bytes/linha (3o byte = 0, nao usado nesta fase)
        ld a, (nave_x)
        srl a
        srl a
        srl a
        ld b, a                 ; b = col
        ld c, NAVE_ROW
        call cell_base          ; hl = base(col, row)
        ld de, nave_fases       ; frame 0, fase o=0 (offset 0)
        ld c, 8
dn_loop:
        ld a, (de)              ; byte0
        ld (hl), a              ; -> celula col
        inc de
        ld a, (de)              ; byte1
        push hl
        inc hl
        ld (hl), a              ; -> celula col+1 (hl+1)
        pop hl
        inc de
        inc de                  ; de += 3
        inc h                   ; hl += $100
        dec c
        jr nz, dn_loop
        ld hl, ATTRS + NAVE_ROW*32
        ld a, b                 ; col
        ld e, a
        ld d, #0
        add hl, de
        ld a, NAVE_ATTR
        ld (hl), a
        inc hl
        ld (hl), a
        ret

;------------------------------------------------------------------------------
; Fase 13: UFO - desenha/apaga (2 celulas na row MAE_ROW) e gerencia surge/anda.
;------------------------------------------------------------------------------
desenha_mae:                     ; desenha a UFO (2 celulas) em mae_x, row MAE_ROW
        ld a, (mae_x)
        srl a
        srl a
        srl a
        ld b, a                  ; b = col
        ld c, MAE_ROW
        call cell_base
        ld de, mae_tab
        ld c, 8
.dm_loop:
        ld a, (de)
        ld (hl), a
        inc de
        ld a, (de)
        push hl
        inc hl
        ld (hl), a
        pop hl
        inc de
        inc de
        inc h
        dec c
        jr nz, .dm_loop
        ld hl, ATTRS + MAE_ROW*32
        ld a, b
        ld e, a
        ld d, #0
        add hl, de
        ld a, MAE_ATTR
        ld (hl), a
        inc hl
        ld (hl), a
        ret

apaga_mae:                       ; limpa pixels + attrs $07 na posicao atual
        ld a, (mae_x)
        srl a
        srl a
        srl a
        ld b, a
        ld c, MAE_ROW
        call cell_base
        xor a
        ld c, 8
.am_loop:
        ld (hl), a
        push hl
        inc hl
        ld (hl), a
        pop hl
        inc h
        dec c
        jr nz, .am_loop
        ld hl, ATTRS + MAE_ROW*32
        ld a, b
        ld e, a
        ld d, #0
        add hl, de
        ld a, $07
        ld (hl), a
        inc hl
        ld (hl), a
        ret

gerencia_mae:                    ; fase 13: surge (mae_tick) e anda (MAE_VEL); sai em x>240
        ld a, (pause_f)          ; fase 21: pausa pos-abate: congela a mae (como o resto do jogo)
        or a
        ret nz
        ld a, (mae_ativo)
        or a
        jr nz, .gm_move
        ld hl, (mae_tick)         ; fase 15: contagem 16 bits (MAE_TICK=500)
        dec hl
        ld (mae_tick), hl
        ld a, h
        or a
        jr nz, .gm_wait
        ld a, l
        or a
        jr nz, .gm_wait
        ld a, 1
        ld (mae_ativo), a
        xor a
        ld (mae_x), a
        call desenha_mae
        ret
.gm_wait:
        ret
.gm_move:
        call apaga_mae
        ld a, (mae_x)
        add a, MAE_VEL
        ld (mae_x), a
        cp 241                   ; x > 240: sai da tela
        jr c, .gm_draw
        xor a
        ld (mae_ativo), a
        ld hl, MAE_TICK
        ld (mae_tick), hl
        ret
.gm_draw:
        call desenha_mae
        ret

;------------------------------------------------------------------------------
; Fase 9: escudos da nave do jogador (4x, estaticos).
; 24x16 px = 3 celulas x 2 char rows; attr $07 (branco; dano futuro so limpa pixels).
; Rows 19-20 (acima da nave row 22, com a row 21 livre p/ origem do tiro);
; cols 4, 11, 18, 25 (3 celulas cada; margens e vaos de 4 colunas).
;------------------------------------------------------------------------------
ESCUDO_ROW  equ 19                ; char row do topo (escudo ocupa rows 19-20)
ESCUDO_ATTR equ $07               ; branco
ESCUDO_COL0 equ 4                 ; coluna do 1o escudo
ESCUDO_STEP equ 7                 ; espacamento (cols 4, 11, 18, 25)

desenha_escudos:                  ; desenha os 4 escudos estaticos
        ld b, ESCUDO_COL0
        ld de, escudo
        call desenha_escudo
        ld b, ESCUDO_COL0 + ESCUDO_STEP
        ld de, escudo
        call desenha_escudo
        ld b, ESCUDO_COL0 + 2*ESCUDO_STEP
        ld de, escudo
        call desenha_escudo
        ld b, ESCUDO_COL0 + 3*ESCUDO_STEP
        ld de, escudo
        call desenha_escudo
        ret

; desenha_escudo: entrada b = col c0, de = escudo (48 bytes).
; Metades separadas (bancos diferentes): 8 linhas x 3B na row ESCUDO_ROW,
; depois 8 linhas x 3B na row ESCUDO_ROW+1. Attrs: 2 rows x 3 celulas.
; Clobber: a, c, d, e, h, l (preserva b = col).
desenha_escudo:
        ld c, ESCUDO_ROW
        call cell_base            ; hl = topo da row 20
        ld c, 8                   ; contador de linhas
.de_up:
        push hl                   ; salva inicio da linha (3 bytes + inc h volta ao col)
        ld a, (de)
        ld (hl), a
        inc de
        inc hl
        ld a, (de)
        ld (hl), a
        inc de
        inc hl
        ld a, (de)
        ld (hl), a
        inc de
        pop hl
        inc h                     ; proxima linha de pixels (+$100)
        dec c
        jr nz, .de_up
        ld c, ESCUDO_ROW + 1
        call cell_base            ; hl = topo da row 21
        ld c, 8
.de_dn:
        push hl
        ld a, (de)
        ld (hl), a
        inc de
        inc hl
        ld a, (de)
        ld (hl), a
        inc de
        inc hl
        ld a, (de)
        ld (hl), a
        inc de
        pop hl
        inc h
        dec c
        jr nz, .de_dn
        ; attrs: 2 rows x 3 celulas (lineares: ATTRS + row*32 + col)
        ld a, b
        ld e, a
        ld d, #0
        ld hl, ATTRS + ESCUDO_ROW*32
        add hl, de
        ld a, ESCUDO_ATTR
        ld (hl), a
        inc hl
        ld (hl), a
        inc hl
        ld (hl), a
        ld de, 32
        add hl, de                ; proxima char row (attrs lineares)
        ld (hl), a
        inc hl
        ld (hl), a
        inc hl
        ld (hl), a
        ret

;------------------------------------------------------------------------------
; Tiro do jogador: 2 pixels (x e x+1, mesma celula pois x e par), sobe 4px/quadro;
; 1 por vez; space (bit2) dispara. Nao altera attrs (celulas do tiro ficam $07).
;------------------------------------------------------------------------------
TIRO_VEL   equ 4                 ; pixels por quadro
TIRO_Y0    equ 168               ; y inicial (row 21, logo acima da nave row 22)

pos_tiro:                        ; saida: hl = ender do pixel do tiro, c = valor do bit
        ld a, (tiro_y)
        srl a
        srl a
        srl a
        ld c, a                  ; c = row
        ld a, (tiro_x)
        srl a
        srl a
        srl a
        ld b, a                  ; b = col
        call cell_base           ; hl = base(row, col)
        ld a, (tiro_y)
        and $07
        add h                    ; h += (y&7) -> linha da celula (*$100)
        ld h, a
        ld a, (tiro_x)
        and $07
        ld b, a                  ; b = (x&7)
        ld a, $80
        ld c, a
        ld a, b
        or a
        jr z, pt_done
pt_sh:
        srl c
        dec b
        jr nz, pt_sh
pt_done:
        ret                      ; hl = pixel, c = 0x80 >> (x&7)

desenha_tiro:
        call pos_tiro
        ld a, c
        srl a
        or c                     ; a = mask (2 px: x e x+1)
        ld b, a
        ld a, (hl)
        or b
        ld (hl), a
        ret

apaga_tiro:
        call pos_tiro
        ld a, c
        cpl
        ld d, a                  ; d = ~c
        ld a, c
        srl a
        cpl
        and d                    ; a = ~mask (limpa os 2 px)
        ld b, a
        ld a, (hl)
        and b
        ld (hl), a
        ret

gerencia_tiro:                   ; space + inativo -> dispara; ativo -> sobe 4px
        call le_tecla
        and $04                  ; bit2 = space
        jr z, gt_move
        ld a, (tiro_ativo)
        or a
        jr nz, gt_move           ; tiro ja ativo, nao dispara
        ld a, (nave_x)
        add a, 8
        ld (tiro_x), a
        ld a, TIRO_Y0
        ld (tiro_y), a
        ld a, 1
        ld (tiro_ativo), a
        call desenha_tiro
        call som_tiro            ; fase 12: blip de tiro (2 frames)
        ret
gt_move:
        ld a, (tiro_ativo)
        or a
        ret z
        call apaga_tiro
        ld a, (tiro_y)
        sub TIRO_VEL
        jr c, gt_off             ; y < 0 -> tiro fora da tela
        ld (tiro_y), a
        call check_colisao       ; escudo/invasores; ANTES de desenhar (o
                                 ; proprio pixel do tiro nao contamina o escudo)
        ld a, (tiro_ativo)
        or a
        ret z                    ; consumido: nao desenha
        call desenha_tiro
        ret
gt_off:
        xor a
        ld (tiro_ativo), a
        ret

;------------------------------------------------------------------------------
; Fase 10: tiro inimigo. 1 por vez; desce TIRO_INI_VEL px/quadro; tentativa a
; cada TICK_INI frames. Coluna = e_rnd&7 (e_rnd += 3); atirador = invasor vivo
; mais baixo da coluna. Colisao: escudo (rows 19-20) erosao 3B x 2 linhas (~10-15% massa); nave
; (row 22) elimina a nave -> fim_jogo. Clobber: a,b,c,d,e,h,l.
;------------------------------------------------------------------------------
pos_tiro_ini:                     ; saida: hl = pixel do tiro inimigo, c = bit
        ld a, (e_tiro_y)
        srl a
        srl a
        srl a
        ld c, a
        ld a, (e_tiro_x)
        srl a
        srl a
        srl a
        ld b, a
        call cell_base
        ld a, (e_tiro_y)
        and $07
        add h
        ld h, a
        ld a, (e_tiro_x)
        and $07
        ld b, a
        ld a, $80
        ld c, a
        ld a, b
        or a
        jr z, .pti_done
.pti_sh:
        srl c
        dec b
        jr nz, .pti_sh
.pti_done:
        ret

desenha_tiro_ini:
        call pos_tiro_ini
        ld a, c
        srl a
        or c                     ; a = mask (2 px: x e x+1)
        ld b, a
        ld a, (hl)
        or b
        ld (hl), a
        ret

apaga_tiro_ini:
        call pos_tiro_ini
        ld a, c
        cpl
        ld d, a                  ; d = ~c
        ld a, c
        srl a
        cpl
        and d                    ; a = ~mask (limpa os 2 px)
        ld b, a
        ld a, (hl)
        and b
        ld (hl), a
        ret

gerencia_tiro_ini:                ; chamada a cada frame (jogo ativo)
        ld a, (e_tiro_ativo)
        or a
        jr nz, .gti_move
        ld a, (e_tick)
        dec a
        ld (e_tick), a
        or a
        jr nz, .gti_ret          ; ainda contando
        ld a, TICK_INI
        ld (e_tick), a
        call atira_inimigo
        ld a, (e_tiro_ativo)
        or a
        jr z, .gti_ret           ; coluna sem invasor vivo
        call desenha_tiro_ini
        ret
.gti_move:
        call apaga_tiro_ini
        ld a, (e_tiro_y)
        add a, TIRO_INI_VEL
        cp 192                   ; y >= 192 -> fora da tela
        jr nc, .gti_off
        ld (e_tiro_y), a
        call check_colisao_ini
        ld a, (e_tiro_ativo)
        or a
        jr z, .gti_ret           ; colidiu: tiro consumido, nao desenha
        call desenha_tiro_ini
        ret
.gti_off:
        xor a
        ld (e_tiro_ativo), a
.gti_ret:
        ret

atira_inimigo:                    ; coluna = e_rnd&7; atira do invasor vivo mais baixo
        ld a, (e_rnd)
        and $07
        ld b, a                   ; b = ci
        ld e, 3
        ld a, (e_rnd)
        add a, e
        ld (e_rnd), a
        ld c, 4                   ; ri = 4..0 (mais baixo primeiro)
.ati_ri:
        ld a, c
        add a, a
        add a, a
        add a, a                  ; a = ri*8
        add b                     ; idx = ri*8 + ci
        ld e, a
        ld d, #0
        ld hl, inv_vivos
        add hl, de
        ld a, (hl)
        or a
        jr nz, .ati_fire          ; vivo -> atira daqui
        ld a, c
        or a
        jr z, .ati_none           ; ri=0 e coluna vazia
        dec c
        jr .ati_ri
.ati_fire:                        ; c = ri do atirador
        ld a, (inv_row0)
        add a, c
        add a, c                  ; row = inv_row0 + 2*ri
        add a, a
        add a, a
        add a, a                  ; row*8
        add a, 8
        ld (e_tiro_y), a
        ld a, b
        add a, b
        add a, b                  ; 3*ci
        add a, INV_COL0
        ld d, a
        ld a, (inv_off)
        add a, d                  ; x_cell = INV_COL0 + inv_off + 3*ci
        add a, a
        add a, a
        add a, a                  ; *8
        add a, 8
        ld (e_tiro_x), a
        ld a, 1
        ld (e_tiro_ativo), a
        ret
.ati_none:
        ret

check_colisao_ini:                ; escudo (rows 19-20) e nave (row 22)
        ld a, (e_tiro_y)
        sub 152                   ; banda do escudo: pixels 152-167
        jr c, .cci_nave
        cp 16
        jr nc, .cci_nave
        ld d, ESCUDO_COL0
        ld e, 4                   ; contador (pos_tiro_ini preserva d,e)
.cti_loop:
        ld a, d
        add a, a
        add a, a
        add a, a                  ; x0 = c0*8
        ld h, a
        ld a, (e_tiro_x)
        sub h                     ; ex - x0
        jr c, .cti_next
        cp 24
        jr nc, .cti_next
        call pos_tiro_ini         ; hl = pixel, c = bit; preserva d,e
        ld a, c                  ; gatilho: os 2 px proprios do tiro
        srl a
        or c
        ld b, a
        ld a, (hl)
        and b
        jr z, .cti_next           ; vao: atravessa
        ; erosao 3 bytes (hl-1, hl, hl+1) nas rows k e k+1: ~10-15% da massa
        ; do escudo por acerto (32-48px de 312px). Bytes fora do escudo (vao)
        ; ja sao 0; sem clamp: cols do escudo 4..27, hl-1>=3 e hl+1<=28.
        xor a
        push hl
        dec hl
        ld (hl), a
        inc hl
        ld (hl), a
        inc hl
        ld (hl), a
        pop hl
        inc h                    ; +$100: row k+1 (linha de pixels abaixo)
        push hl
        dec hl
        ld (hl), a
        inc hl
        ld (hl), a
        inc hl
        ld (hl), a
        pop hl
        xor a
        ld (e_tiro_ativo), a
        ret
.cti_next:
        ld a, d
        add a, ESCUDO_STEP
        ld d, a
        dec e
        jr nz, .cti_loop
.cci_nave:
        ld a, (e_tiro_y)
        sub 176                   ; banda da nave: pixels 176-183
        jr c, .cci_ret
        cp 8
        jr nc, .cci_ret
        ld a, (nave_x)
        ld e, a
        ld a, (e_tiro_x)
        sub e                     ; ex - nave_x
        jr c, .cci_ret
        cp 16
        jr nc, .cci_ret
        call apaga_nave           ; nave abatida
        call perde_vida           ; fase 14: vidas-- (0 -> fim_jogo; senao reset formacao/nave)
.cci_ret:
        ret

;------------------------------------------------------------------------------
; Fase 14/15: perda de vida. vidas--; som_morte; vidas=0 -> fim_jogo.
; Caso contrario: formacao volta ao topo, nave reinicia no centro e pausa de
; PAUSE_F frames (nave pisca e pode ser reposicionada).
;------------------------------------------------------------------------------
perde_vida:
        ld a, (vidas)
        dec a
        ld (vidas), a
        call som_morte            ; fase 12: explosao da nave (ruido grave, 8 frames)
        ld a, (vidas)             ; recarrega (som clobbera os flags)
        or a
        jr z, .pv_fim             ; sem vidas -> fim de jogo
        call apaga_grade          ; apaga formacao na posicao atual
        ld a, INV_ROW0
        ld (inv_row0), a
        xor a
        ld (inv_off), a
        ld a, 1
        ld (inv_dir), a           ; dir = 1 (direita)
        call desenha_aliens       ; redesenha no topo
        call apaga_nave           ; limpa nave na posicao atual
        ld a, 112
        ld (nave_x), a
        call desenha_nave
        xor a
        ld (e_tiro_ativo), a      ; consome tiro inimigo em voo
        ld a, PAUSE_F
        ld (pause_f), a           ; fase 15: pausa p/ reposicionar (nave pisca)
        ret
.pv_fim:
        ; limpa os icones da row 0 (cols 0-5): pixels 0, attrs $07
        xor a
        ld d, a                   ; col da celula (0..5)
        ld b, 6                   ; contador de celulas
.pvf_cell:
        ld h, $40
        ld l, d                   ; hl = $4000 + col
        ld e, 8                   ; 8 linhas de pixels
.pvf_row:
        ld (hl), a                ; pixels = 0
        inc h                     ; +$100
        dec e
        jr nz, .pvf_row
        inc d
        dec b
        jr nz, .pvf_cell
        ld h, $58                 ; attrs row 0: cols 0-5 = $07
        xor a
        ld l, a
        ld a, $07
        ld d, 6
.pvf_attr:
        ld (hl), a
        inc hl
        dec d
        jr nz, .pvf_attr
        ld a, 1
        ld (fim_jogo), a
        ret

;------------------------------------------------------------------------------
; Invasores (Fase 5: estaticos). Grade 5 linhas x 8 colunas.
; Linha 0: squid ($43); linhas 1-2: crab ($45); linhas 3-4: octopus ($47).
; Coluna c: celula 3 + 3*c (x = 24 + 24*c). Sprite 16x8 = 2B/linha, bit7 = esquerda.
;------------------------------------------------------------------------------
INV_ROWS   equ 5
INV_ROW0   equ 2                  ; char row do topo da fileira 0 (row 0=HUD, row 1=nave mae, formacao rows 2-10)
INV_COL0   equ 3
INV_STEP   equ 3
SQUID_ATTR equ $43
CRAB_ATTR  equ $45
OCTO_ATTR  equ $47

desenha_aliens:                   ; redesenha a formacao na posicao atual (inv_row0/inv_off/inv_frame)
        xor a
        ld b, a                   ; b = indice da linha (0-4)
.da_row:
        ld a, b
        cp 1
        jr c, .da_squid           ; linha 0
        cp 3
        jr c, .da_crab            ; linhas 1-2
        ld hl, inv_octo_q1        ; linhas 3-4
        ld a, OCTO_ATTR
        jr .da_go
.da_crab:
        ld hl, inv_crab_q1
        ld a, CRAB_ATTR
        jr .da_go
.da_squid:
        ld hl, inv_squid_q1
        ld a, SQUID_ATTR
.da_go:
        ld (cur_attr), a          ; salva attr (e sera corrompido por desenha_inv)
        ld a, (inv_frame)
        or a
        jr z, .da_tab
        ld de, 16                 ; DE = 16 (decimal)
        add hl, de                ; HL += 16 -> tabela q2 (contigua a q1)
.da_tab:
        ld (cur_tabl), hl         ; salva tabela (hl sera clobberado no laco de colunas)
.da_attr:
        ld a, (cur_attr)          ; recarrega attr em e a cada chamada
        ld e, a
.da_col0:
        xor a
        ld c, a                   ; c = indice da coluna (0-7)
.da_col:
        push bc                   ; salva row idx + col idx
        ld a, b
        add a, a
        add a, a
        add a, a                  ; rowidx*8
        add a, c                  ; idx = rowidx*8 + colidx
        ld e, a                   ; DE = idx (attr em cur_attr)
        ld d, #0
        ld hl, inv_vivos
        add hl, de
        ld a, (hl)
        or a
        jr z, .da_skip            ; fase 7: invasor morto, nao redesenha
        ld hl, (cur_tabl)         ; restaura tabela (hl foi clobberado pelo idx)
        ld a, (cur_attr)          ; recarrega attr (e foi clobberado pelo idx)
        ld e, a
        ; celula col = INV_COL0 + inv_off + 3*colidx (colidx em c, intacto)
        ld a, c
        add a, a
        add a, c                  ; 3*colidx
        add a, INV_COL0
        ld d, a                   ; d = INV_COL0 + 3*colidx
        ld a, (inv_off)
        add a, d
        ld d, a                   ; d = celula col
        ; linha de tela = inv_row0 + rowidx*2 (rowidx em b, intacto)
        ld a, b
        add a, a
        ld b, a                   ; b = rowidx*2
        ld a, (inv_row0)
        add a, b
        ld c, a                   ; c = linha de tela
        ld b, d                   ; b = celula col (entrada cell_base)
        call desenha_inv          ; c=linha, b=col, hl=tabela, e=attr
        pop bc                    ; restaura row idx + col idx
        jr .da_inc
.da_skip:
        pop bc
.da_inc:
        inc c                     ; colidx
        ld a, c
        cp 8
        jr c, .da_col
        inc b                     ; rowidx
        ld a, b
        cp INV_ROWS
        jr c, .da_row
        ret

desenha_inv:                      ; desenha 1 invasor: c=linha, b=celula col, hl=tabela, e=attr
        push hl                   ; salva tabela (HL sera reusado para attrs)
        ; attrs: hl = ATTRS + linha*32 + col
        ld a, c
        ld l, a
        ld h, #0
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl                ; hl = linha*32
        ld a, b
        add a, l
        ld l, a
        ld a, #0
        adc a, h
        ld h, a                   ; hl = linha*32 + col
        ld a, h
        add a, ATTRS>>8
        ld h, a                   ; hl = ATTRS + linha*32 + col (offset < $200, nao transborda)
        ld (hl), e
        inc hl
        ld (hl), e
        ; pixels: de = tabela (fonte), hl = base (destino); 8 linhas x 2 bytes
        pop de                    ; de = tabela
        call cell_base            ; hl = base(linha, col)
        ld c, 8                   ; contador de linhas
.di_loop:
        ld a, (de)                ; byte0
        ld (hl), a                ; -> celula col
        inc de
        ld a, (de)                ; byte1
        push hl
        inc hl
        ld (hl), a                ; -> celula col+1
        pop hl
        inc de
        inc h                     ; hl += $100 (proxima linha de pixels)
        dec c
        jr nz, .di_loop
        ret

;------------------------------------------------------------------------------
; Fase 6: marcha dos invasores
calc_bottom_ri:                   ; saida: a = fileira viva mais baixa (0-4) em inv_vivos
        ld d, #0                  ; d = bottom_ri (0 se nenhuma viva)
        ld hl, inv_vivos
        ld b, #5                  ; b = fileiras restantes (5..1)
.cb_row:
        ld c, #8                  ; c = colunas (8..1)
.cb_col:
        ld a, (hl)
        or a
        jr nz, .cb_found
        inc hl
        dec c
        jr nz, .cb_col
        dec b
        jr nz, .cb_row
        jr .cb_done
.cb_found:
        ld a, #5
        sub b                     ; a = 5 - b = ri atual
        ld d, a                   ; bottom_ri = ri atual
        ld a, c                   ; avancar hl em c bytes (resto da fileira)
        add a, l
        ld l, a
        jr nc, .cb_next
        inc h
.cb_next:
        dec b
        jr nz, .cb_row
.cb_done:
        ld a, d
        ret

move_invaders:                    ; a cada TICK_INV frames: anda 1 celula; na borda inverte e desce
        call checa_onda          ; fase 22: formacao 100% abatida -> nova onda
        ld a, (inv_tick)
        dec a
        ld (inv_tick), a
        jr nz, .mi_ret
        ld a, TICK_INV
        ld (inv_tick), a
        ; checa limites: u = off+3+dir deve ficar em [0,9]
        ld a, (inv_off)
        add a, 3
        ld b, a
        ld a, (inv_dir)
        add a, b
        cp 10
        jr c, .mi_move            ; dentro dos limites: anda
        ; borda: apaga formacao, inverte direcao e desce 1 linha
        ; fase 17: limite dinamico = 21 - 2*fileira viva mais baixa (bottom alcanca row 21);
        ; ao alcancar o limite, a nave e abatida e perde uma vida
        call apaga_grade
        ld a, (inv_dir)
        neg
        ld (inv_dir), a
        call calc_bottom_ri       ; a = fileira viva mais baixa (0-4)
        ld b, a
        add a, a                  ; a = 2*bottom_ri
        ld c, a
        ld a, 21
        sub c                     ; limite = 21 - 2*bottom_ri
        ld b, a
        ld a, (inv_row0)
        cp b
        jr nc, .mi_fim
        inc a
        ld (inv_row0), a
        cp b
        jr nz, .mi_anim
.mi_fim:
        call perde_vida           ; limite alcancado: abatida + perde vida
        ret
.mi_move:
        call apaga_grade          ; apaga na posicao antiga
        ld a, (inv_dir)
        ld e, a
        ld a, (inv_off)
        add a, e
        ld (inv_off), a
.mi_anim:
        ld a, (inv_frame)
        xor 1
        ld (inv_frame), a
        call desenha_aliens       ; redesenha na nova posicao
.mi_ret:
        ret

checa_onda:                       ; fase 22: varre inv_vivos; todos mortos -> nova_onda
        ld hl, inv_vivos
        ld d, 40
.ck_lp:
        ld a, (hl)
        or a
        jr nz, .ck_ret           ; algum vivo: marcha segue
        inc hl
        dec d
        jr nz, .ck_lp
        jp nova_onda              ; 40 abatidos: nova onda
.ck_ret:
        ret

nova_onda:                        ; fase 22: nova onda no topo; vidas/score intactos
        ld a, 1
        ld hl, inv_vivos
        ld d, 40
.no_lp:
        ld (hl), a
        inc hl
        dec d
        jr nz, .no_lp
        ld a, INV_ROW0
        ld (inv_row0), a
        xor a
        ld (inv_off), a
        ld a, 1
        ld (inv_dir), a
        ld a, TICK_INV
        ld (inv_tick), a
        xor a
        ld (inv_frame), a
        call desenha_aliens       ; redesenha a formacao no topo
        ret

apaga_grade:                      ; apaga a formacao na posicao atual (pixels 0, attrs $07)
        xor a
        ld b, a                   ; b = indice da linha (0-4)
.ag_row:
        ld a, b
        add a, a
        ld l, a
        ld h, #0
        ld a, (inv_row0)
        add a, l
        ld c, a                   ; c = linha de tela
        ld d, INV_COL0
        ld a, (inv_off)
        add a, d
        ld d, a                   ; d = celula col inicial
        xor a
        ld e, a                   ; e = indice da coluna (0-7)
.ag_col:
        push bc
        push de
        ; so apaga celulas de invasores VIVOS: fileiras ja abatidas nao apagam
        ; os escudos (invasor vivo sobre escudo = toque, apaga)
        ld a, b                   ; b = rowidx
        add a, a
        add a, a
        add a, a                  ; a = rowidx*8
        add a, e                  ; a = idx = rowidx*8 + colidx
        ld hl, inv_vivos
        add a, l
        ld l, a
        ld a, #0
        adc a, h
        ld h, a                   ; hl = &inv_vivos[idx]
        ld a, (hl)
        or a
        jr z, .ag_skip            ; invasor morto: nada a apagar
        ld b, d                   ; b = celula col
        call apaga_inv            ; clobbers a,d,e,hl; preserva b,c
.ag_skip:
        pop de
        pop bc
        inc d
        inc d
        inc d
        inc e
        ld a, e
        cp 8
        jr c, .ag_col
        inc b
        ld a, b
        cp INV_ROWS
        jr c, .ag_row
        ret

apaga_inv:                        ; apaga 1 invasor: c=linha, b=celula col (pixels 0, attrs $07)
        ld a, c
        ld l, a
        ld h, #0
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl                ; hl = linha*32
        ld a, b
        add a, l
        ld l, a
        ld a, #0
        adc a, h
        ld h, a
        ld a, h
        add a, ATTRS>>8
        ld h, a                   ; hl = ATTRS + linha*32 + col
        ld a, $07
        ld (hl), a
        inc hl
        ld (hl), a
        call cell_base            ; hl = base(linha, col)
        xor a
        ld c, 8
.agi_loop:
        ld (hl), a                ; pixel 0
        push hl
        inc hl
        ld (hl), a                ; pixel 1 (celula col+1)
        pop hl
        inc h
        dec c
        jr nz, .agi_loop
        ret

;------------------------------------------------------------------------------
; Fase 19: tela de apresentacao (boot) e fim de jogo.
; tela_apresentacao: titulo + instrucoes; qualquer tecla -> limpa e retorna.
; tela_fim: "FIM DE JOGO" por GO_TICK frames (5s) -> apresentacao -> tecla ->
;           reinicia o jogo (vars resetadas, formacao/escudos redesenhados).
;------------------------------------------------------------------------------
GO_TICK      equ 250               ; 5s @ 50Hz de "FIM DE JOGO"

titulo_txt:  DEFB 'S','P','A','C','E',' ','I','N','V','A','D','E','R','S',0
instr1_txt:  DEFB 'O','/','P',':',' ','M','O','V','E','R',0
instr2_txt:  DEFB 'E','S','P','A','C','O',':',' ','A','T','I','R','A','R',0
tecla_txt:   DEFB 'Q','U','A','L','Q','U','E','R',' ','T','E','C','L','A',' ','I','N','I','C','I','A',0
fim_txt:     DEFB 'F','I','M',' ','D','E',' ','J','O','G','O',0

ds_ptr:      DW 0                  ; temporarios de desenha_str
ds_col:      DB 0
ds_attr:     DB 0
ds_row:      DB 0

desenha_str:                      ; hl = texto (0-term), b = col, c = row, e = attr
        ld (ds_ptr), hl
        ld a, b
        ld (ds_col), a
        ld a, e
        ld (ds_attr), a
        ld a, c
        ld (ds_row), a
.dsx_lp:
        ld hl, (ds_ptr)
        ld a, (hl)
        or a
        ret z
        push af                   ; salva o char (a clobberado ao recarregar col)
        inc hl
        ld (ds_ptr), hl
        ld a, (ds_col)
        ld b, a                   ; b = col atual (desenha aqui)
        ld a, (ds_row)
        ld c, a
        ld a, (ds_attr)
        ld e, a
        pop af                    ; a = char
        call desenha_char         ; preserva c; clobber a,b,d,e,h,l
        ld a, (ds_col)
        inc a
        ld (ds_col), a            ; proxima coluna
        jr .dsx_lp

espera_tecla:                     ; espera qualquer tecla (8 semilinhas do teclado)
.et_lp:
        ld a, $FE
        out ($FE), a
        in a, ($FE)
        cpl
        and $1F
        ret nz
        ld a, $FD
        out ($FE), a
        in a, ($FE)
        cpl
        and $1F
        ret nz
        ld a, $FB
        out ($FE), a
        in a, ($FE)
        cpl
        and $1F
        ret nz
        ld a, $F7
        out ($FE), a
        in a, ($FE)
        cpl
        and $1F
        ret nz
        ld a, $EF
        out ($FE), a
        in a, ($FE)
        cpl
        and $1F
        ret nz
        ld a, $DF
        out ($FE), a
        in a, ($FE)
        cpl
        and $1F
        ret nz
        ld a, $BF
        out ($FE), a
        in a, ($FE)
        cpl
        and $1F
        ret nz
        ld a, $7F
        out ($FE), a
        in a, ($FE)
        cpl
        and $1F
        ret nz
        jr .et_lp

tela_apresentacao:                ; titulo (row 4) + instrucoes; tecla -> limpa
        ld c, 4
        ld b, 9
        ld hl, titulo_txt
        ld e, $07
        call desenha_str
        ld c, 8
        ld b, 11
        ld hl, instr1_txt
        ld e, $07
        call desenha_str
        ld c, 10
        ld b, 9
        ld hl, instr2_txt
        ld e, $07
        call desenha_str
        ld c, 14
        ld b, 5
        ld hl, tecla_txt
        ld e, $07
        call desenha_str
        ; ilustracao: 3 invasores (row 6) sob o titulo
        ld c, 6
        ld b, 8
        ld hl, inv_squid_q1
        ld e, SQUID_ATTR
        call desenha_inv
        ld c, 6
        ld b, 14
        ld hl, inv_crab_q1
        ld e, CRAB_ATTR
        call desenha_inv
        ld c, 6
        ld b, 20
        ld hl, inv_octo_q1
        ld e, OCTO_ATTR
        call desenha_inv
        call espera_tecla
        call limpa_tela
        ret

tela_fim:                         ; FIM DE JOGO por GO_TICK frames -> reinicia
        call limpa_tela
        ld c, 10
        ld b, 10
        ld hl, fim_txt
        ld e, $07
        call desenha_str
        ld hl, GO_TICK
.gt_lp:
        halt                      ; 1 frame por halt (IM1)
        dec hl
        ld a, h
        or l
        jr nz, .gt_lp
        call tela_apresentacao    ; titulo + instrucoes; tecla; limpa
        call inicia_jogo          ; inv_vivos, score, vidas
        ld a, INV_ROW0
        ld (inv_row0), a
        xor a
        ld (inv_off), a
        ld a, 1
        ld (inv_dir), a
        ld a, TICK_INV
        ld (inv_tick), a
        xor a
        ld (inv_frame), a
        ld a, 112
        ld (nave_x), a
        xor a
        ld (tiro_ativo), a
        ld (e_tiro_ativo), a
        ld a, TICK_INI
        ld (e_tick), a
        xor a
        ld (mae_ativo), a
        ld hl, MAE_TICK
        ld (mae_tick), hl
        xor a
        ld (pause_f), a
        ld (mus_idx), a
        ld (mus_cnt), a
        ld (fx_cnt), a
        ld (fim_jogo), a
        call desenha_aliens
        call desenha_escudos
        ret

;------------------------------------------------------------------------------
; Colisao do tiro do jogador: escudo (banda y 152-167, erosao 3B x 2 linhas) e formacao
; (Fase 7). Tiro (2 px) vs formacao: caixa do invasor = 16x8 px (2 celulas x 1 linha de tela).
; Vertical: R = ty>>3 deve estar em [row0, row0+8] par -> ri = (R-row0)/2.
; Horizontal: d = tcol - (INV_COL0+inv_off) em [0,23]; inv_map[d] = ci+1 (0 = miss).
inicia_jogo:                      ; todos vivos (1) e score = 0
        ld a, 1
        ld hl, inv_vivos
        ld d, 40
.i_lp:
        ld (hl), a
        inc hl
        dec d
        jr nz, .i_lp
        xor a
        ld (score), a
        ld (score+1), a
        ld a, 3                   ; fase 14: 3 vidas iniciais
        ld (vidas), a
        xor a                     ; fase 23: hud_vidas=0 != vidas=3 -> força redraw do HUD
        ld (hud_vidas), a         ; no (re)inicio (boot e restart pos-game-over)
        ret

; inv_map: d (offset dentro da largura da formacao) -> ci+1; 0 = espaco entre invasores
inv_map:
        DEFB 1,1,0, 2,2,0, 3,3,0, 4,4,0, 5,5,0, 6,6,0, 7,7,0, 8,8,0

check_colisao:                    ; chamada apos mover o tiro (tiro ativo)
        ; fase 13: UFO na row 1 (banda y 8-15); acerto = bonus + explosao
        ld a, (mae_ativo)
        or a
        jp z, .cc_ufo_miss
        ld a, (tiro_y)
        sub 8
        jp c, .cc_ufo_miss       ; tiro acima da row 1
        cp 8
        jp nc, .cc_ufo_miss      ; tiro abaixo da row 1
        ld a, (mae_x)
        srl a
        srl a
        srl a
        ld b, a                  ; b = col da UFO (2 celulas)
        ld a, (tiro_x)
        srl a
        srl a
        srl a                    ; a = tcol
        cp b
        jr z, .cc_ufo_hit
        inc b
        cp b
        jr z, .cc_ufo_hit
        jp .cc_ufo_miss
.cc_ufo_hit:
        ld a, (e_rnd)            ; bonus: 100/150/300 (entropy via e_rnd)
        and $03
        cp 2
        jr z, .mb_300
        cp 1
        jr z, .mb_150
        ld d, #0
        ld e, 100
        jr .mb_add
.mb_150:
        ld d, #0
        ld e, $96
        jr .mb_add
.mb_300:
        ld d, 1
        ld e, $2C
.mb_add:
        ld hl, score
        add hl, de
        ld a, (score)
        add a, e
        ld (score), a
        ld a, (score+1)
        adc a, d
        ld (score+1), a
        ld a, (score+1)          ; clamp 999
        cp 3
        jr c, .mb_done
        jr nz, .mb_cap
        ld a, (score)
        cp $E7
        jr c, .mb_done
.mb_cap:
        ld a, $E7
        ld (score), a
        ld a, 3
        ld (score+1), a
.mb_done:
        call apaga_mae
        call som_exp             ; fase 12: explosao (ruido)
        xor a
        ld (tiro_ativo), a
        xor a
        ld (mae_ativo), a
        ld hl, MAE_TICK
        ld (mae_tick), hl
        ret
.cc_ufo_miss:
        ; escudo (banda y 152-167): erosao 3B x 2 linhas (~10-15% massa) e tiro consumido
        ld a, (tiro_y)
        sub 152
        jr c, .cc_formation
        cp 16
        jr nc, .cc_formation
        call pos_tiro            ; hl = pixel, c = bit (preserva d,e)
        ld a, c                  ; gatilho: os 2 px proprios do tiro
        srl a
        or c
        ld b, a
        ld a, (hl)
        and b
        jr z, .cc_formation      ; vao: atravessa
        ; erosao 3 bytes (hl-1, hl, hl+1) nas rows k e k+1: ~10-15% da massa
        ; do escudo por acerto (32-48px de 312px). Bytes fora do escudo (vao
        ; entre escudos) ja sao 0; sem clamp: cols do escudo 4..27, hl-1>=3 e
        ; hl+1<=28 (sem wrap de char row). Cresce com a onda por deplecao:
        ; escudos nao regeneram, cada onda comeca mais erosionada.
        xor a
        push hl
        dec hl
        ld (hl), a
        inc hl
        ld (hl), a
        inc hl
        ld (hl), a
        pop hl
        inc h                    ; +$100: row k+1 (linha de pixels abaixo)
        push hl
        dec hl
        ld (hl), a
        inc hl
        ld (hl), a
        inc hl
        ld (hl), a
        pop hl
        xor a
        ld (tiro_ativo), a
        ret
.cc_formation:
        ld a, (tiro_y)
        srl a
        srl a
        srl a                    ; a = R (linha de tela do tiro)
        ld b, a                  ; b = R
        ld a, (inv_row0)
        ld c, a                  ; c = row0 (temp)
        ld a, b
        sub c                    ; a = R - row0 (C=1 se R < row0)
        jp c, .cc_ret            ; tiro acima da formacao
        cp 9
        jp nc, .cc_ret           ; tiro abaixo (diff > 8)
        bit 0, a                 ; diff par? (Z=1 se par; nao destrói a)
        jp nz, .cc_ret           ; diff impar: fora das fileiras
        srl a                    ; a = ri (0-4)
        ld d, a                  ; d = ri
        ld a, (inv_off)
        add a, INV_COL0          ; a = base = (3+off) mod 256
        ld b, a                  ; b = base
        ld a, (tiro_x)
        srl a
        srl a
        srl a                    ; a = tcol
        sub b                    ; a = tcol - base (C=1 se tcol < base)
        jp c, .cc_ret
        cp 24
        jp nc, .cc_ret
        ld e, a                  ; e = d
        push de                  ; salva d = ri
        ld d, #0                 ; DE = d para indexar inv_map
        ld hl, inv_map
        add hl, de               ; hl = inv_map + d
        ld a, (hl)
        pop de                   ; restaura d = ri
        or a
        jp z, .cc_ret            ; espaco entre invasores
        dec a                    ; a = ci (0-7)
        ld e, a                  ; e = ci
        ; marca inv_vivos[ri*8 + ci] = 0
        ld a, d
        add a, a
        add a, a
        add a, a                 ; ri*8
        add a, e
        ld c, a                  ; c = idx
        ld hl, inv_vivos
        ld a, c
        add a, l
        ld l, a
        ld a, #0
        adc a, h
        ld h, a
        ld a, (hl)
        or a
        ret z                    ; invasor ja morto: sem colisao
        xor a
        ld (hl), a
        ; apaga o invasor: linha = row0 + 2*ri, col = base + 3*ci
        ld a, (inv_row0)
        add a, d
        add a, d
        ld c, a                  ; c = linha (apaga_inv)
        ld a, (inv_off)
        ld b, a                  ; b = inv_off (temp)
        ld a, INV_COL0
        add a, b                 ; a = base
        ld b, a                  ; b = base
        ld a, e
        add a, a
        add a, e                 ; 3*ci
        add a, b
        ld b, a                  ; b = celula col
        ; pontuacao: ri=0 -> 30 (squid); ri 1-2 -> 20 (crab); ri 3-4 -> 10 (octo)
        ld a, d
        cp 1
        jr c, .cc_squid
        cp 3
        jr c, .cc_crab
        ld a, 10
        jr .cc_pts
.cc_squid:
        ld a, 30
        jr .cc_pts
.cc_crab:
        ld a, 20
.cc_pts:
        ld e, a
        ld d, #0
        ld hl, score
        add hl, de
        ld a, (score)
        add a, e
        ld (score), a
        ld a, (score+1)
        adc a, d
        ld (score+1), a
        call apaga_inv           ; limpa pixels + attrs $07
        call som_exp             ; fase 12: explosao do invasor (ruido, 5 frames)
        xor a
        ld (tiro_ativo), a       ; tiro consumido (o HUD e redesenhado a cada frame)
.cc_ret:
        ret

;------------------------------------------------------------------------------
; Fase 8: HUD - rotulo "PLACAR:" + score no topo a direita (row 0, cols 21-31)
; Row 0 livre: formacao comeca na char row 2 (INV_ROW0=2); row 1 fica livre p/ nave mae.
; O tiro atravessa a
; row 0 na coluna da nave -> desenha_hud e chamado a cada frame do loop.
;------------------------------------------------------------------------------
SCORE_ROW  equ 0                  ; linha de tela (char row) do HUD
SCORE_COL  equ 29                 ; posicao da centena (unidade em SCORE_COL+2)
LABEL_COL  equ 21                 ; coluna do 'P' de "PLACAR:" (cols 21-27)
SCORE_ATTR equ $07                ; attr do HUD (branco sobre preto)

desenha_hud:                      ; fase 23: redesenha HUD somente se score/vidas mudam
; Evita tearing: row 0 so e' escrita (erase+redraw) quando o conteudo muda.
; Em frames estaveis nao ha write na row 0 -> feixe ve HUD estavel (sem verdeja).
        ld hl, (score)
        ld de, (hud_score)
        ld a, h
        xor d
        jr nz, .hud_draw          ; score (byte alto) mudou
        ld a, l
        xor e
        jr nz, .hud_draw          ; score (byte baixo) mudou
        ld a, (vidas)
        ld b, a
        ld a, (hud_vidas)
        cp b
        jr z, .hud_ret            ; score e vidas inalterados: skip
.hud_draw:
        ld (hud_score), hl        ; guarda estado desenhado
        ld a, (vidas)
        ld (hud_vidas), a
        call desenha_placar
        call desenha_score
        call desenha_vidas        ; fase 14: icones no canto superior esquerdo
.hud_ret:
        ret

;------------------------------------------------------------------------------
; Fase 14/15: icones de vidas - row 0, cols 0/2/4: sprite da nave (frame 0, fase 0),
; attr verde. Apaga as 6 celulas e redesenha 'vidas-1' icones a cada frame
; (a vida em uso nao tem icone).
;------------------------------------------------------------------------------
desenha_vidas:
        xor a
        ld b, a                   ; col 0
        ld c, 0                   ; row 0
        call cell_base            ; hl = base(row 0, col 0)
        ld d, 8                   ; 8 linhas de pixels
.dv_rowclr:
        push hl
        ld e, 6                   ; 6 celulas (cols 0-5)
.dv_cell:
        ld (hl), a                ; pixels = 0
        inc hl
        dec e
        jr nz, .dv_cell
        pop hl
        inc h                     ; +$100: proxima linha de pixels
        dec d
        jr nz, .dv_rowclr
        ld hl, ATTRS              ; attrs row 0: cols 0-5 = $07
        ld a, $07
        ld d, 6
.dv_attr:
        ld (hl), a
        inc hl
        dec d
        jr nz, .dv_attr
        ld a, (vidas)
        or a
        ret z
        dec a                     ; exibe vidas-1 (a vida em uso nao tem icone)
        ret z                     ; vidas = 1 -> 0 icones (celulas ja limpas)
        ld b, a                   ; contador de icones
        xor a
        ld d, a                   ; col da celula (0, 2, 4)
.dv_icon:
        push bc                   ; salva contador de icones
        ld e, d                   ; copia da col
        ld h, $40                 ; row 0: pixels em $4000
        ld l, e                   ; hl = $4000 + col
        ld c, 8                   ; 8 linhas de pixels
        ld de, nave_fases         ; sprite frame 0 fase 0 (3B/linha; 3o byte = 0)
.dv_row:
        ld a, (de)                ; byte0
        ld (hl), a                ; -> celula col
        inc de
        ld a, (de)                ; byte1
        push hl
        inc hl
        ld (hl), a                ; -> celula col+1
        pop hl
        inc de
        inc de                    ; de += 3
        inc h                     ; hl += $100
        dec c
        jr nz, .dv_row
        pop bc                    ; restaura contador
        ld d, l                   ; d = col (l preservado pelo push/pop)
        ld h, $58                 ; ATTRS
        ld l, d                   ; hl = ATTRS + col
        ld a, NAVE_ATTR           ; $44 (verde, igual à nave)
        ld (hl), a
        inc hl
        ld (hl), a                ; attrs: cells col, col+1
        inc d
        inc d                     ; proxima celula (+2)
        dec b
        jr nz, .dv_icon
        ret

desenha_placar:                   ; rotulo estatico "PLACAR:" em SCORE_ROW, cols LABEL_COL..+6
        ld c, SCORE_ROW           ; desenha_char clobbera b e e -> coluna e attr explicitos
        ld b, LABEL_COL
        ld e, SCORE_ATTR
        ld a, 'P'
        call desenha_char
        ld b, LABEL_COL + 1
        ld e, SCORE_ATTR
        ld a, 'L'
        call desenha_char
        ld b, LABEL_COL + 2
        ld e, SCORE_ATTR
        ld a, 'A'
        call desenha_char
        ld b, LABEL_COL + 3
        ld e, SCORE_ATTR
        ld a, 'C'
        call desenha_char
        ld b, LABEL_COL + 4
        ld e, SCORE_ATTR
        ld a, 'A'
        call desenha_char
        ld b, LABEL_COL + 5
        ld e, SCORE_ATTR
        ld a, 'R'
        call desenha_char
        ld b, LABEL_COL + 6
        ld e, SCORE_ATTR
        ld a, ':'
        call desenha_char
        ret

desenha_score:                    ; score (0-999) a direita: centena@29, dezena@30, unidade@31
        ld de, (score)            ; de = score (16 bits)
        ld hl, score_txt
        ld b, 3                   ; 3 posicoes: unidade, dezena, centena
.st_pos:
        push bc                   ; salva contador de posicoes
        xor a
        ld c, a                   ; c = quociente (contagem de subtracoes de 10)
.st_div:
        ld a, d
        or a
        jr nz, .st_sub            ; d != 0 -> de >= 256 > 10
        ld a, e
        cp 10
        jr c, .st_end             ; e < 10 -> fim desta posicao
.st_sub:
        ld a, e
        sub 10
        ld e, a
        jr nc, .st_nodec
        dec d
.st_nodec:
        inc c
        jr .st_div
.st_end:
        ld a, e                   ; resto = digito desta posicao
        ld (hl), a
        inc hl
        ld e, c                   ; de = quociente (proxima posicao mais significativa)
        ld d, #0
        pop bc                    ; restaura contador (b)
        dec b
        jr nz, .st_pos
        ; supressao de zeros: posicoes aninhadas (score so cresce -> sem residuo)
        ld a, (score_txt + 2)     ; centena
        or a
        jr nz, .st_h
        ld a, (score_txt + 1)     ; dezena
        or a
        jr nz, .st_t
        jr .st_u
.st_h:
        ld a, (score_txt + 2)
        add a, 48                 ; codigo ASCII do digito
        ld b, SCORE_COL
        ld c, SCORE_ROW
        ld e, SCORE_ATTR
        call desenha_char
        inc b
.st_t:
        ld a, (score_txt + 1)
        add a, 48
        ld b, SCORE_COL + 1
        ld c, SCORE_ROW
        ld e, SCORE_ATTR
        call desenha_char
        inc b
.st_u:
        ld a, (score_txt)
        add a, 48
        ld b, SCORE_COL + 2
        ld c, SCORE_ROW
        ld e, SCORE_ATTR
        call desenha_char
        ret

desenha_char:                     ; entrada: a=codigo ASCII, b=col, c=row, e=attr
                                  ; clobber a,b,d,e,h,l; preserva c
        ld d, a                   ; salva codigo (cell_base preserva d)
        ; attr da celula: ATTRS + row*32 + col
        ld a, c
        ld l, a
        ld h, #0
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl                ; hl = row*32
        ld a, b
        add a, l
        ld l, a
        ld a, #0
        adc a, h
        ld h, a                   ; hl = row*32 + col
        ld a, h
        add a, ATTRS>>8
        ld h, a                   ; hl = ATTRS + row*32 + col
        ld (hl), e                ; attr
        ; destino da pixels: hl = celula_base(row, col)
        call cell_base            ; hl = dest; clobber a; preserva b,c,d,e
        push hl                   ; salva dest
        ; fonte: glifo na fonte da ROM = $3D00 + (codigo-32)*8
        ld a, d
        sub 32
        ld l, a
        ld h, #0
        add hl, hl
        add hl, hl
        add hl, hl                ; hl = (codigo-32)*8 (16 bits: ate 'Z' -> 464)
        ld de, $3D00
        add hl, de                ; hl = fonte
        pop de                    ; de = dest
        ld b, 8                   ; 8 linhas da celula
.dc_loop:
        ld a, (hl)                ; byte da fonte
        ld (de), a                ; -> celula
        inc hl                    ; proximo byte da fonte
        inc d                     ; dest += $100 (proxima linha de pixels)
        dec b
        jr nz, .dc_loop
        ret

;------------------------------------------------------------------------------
; Nave do jogador: 16x8 px, 2 frames (q1/q2) x 4 fases pre-deslocadas (o=0,2,4,6)
; 3 bytes/linha cobrindo 3 celulas; 8 fases x 24 bytes = 192 bytes.
; Indice = frame*4 + fase (frame 0 = q1, frame 1 = q2; fase 0..3).
;------------------------------------------------------------------------------
nave_fases:
        ; frame 0 (q1), fase 0
        DEFB $01,$80,$00, $01,$80,$00, $03,$C0,$00, $06,$60,$00
        DEFB $8F,$F1,$00, $BF,$FD,$00, $FF,$FF,$00, $07,$E0,$00
        ; frame 0 (q1), fase 2
        DEFB $00,$60,$00, $00,$60,$00, $00,$F0,$00, $01,$98,$00
        DEFB $23,$FC,$40, $2F,$FF,$40, $3F,$FF,$C0, $01,$F8,$00
        ; frame 0 (q1), fase 4
        DEFB $00,$18,$00, $00,$18,$00, $00,$3C,$00, $00,$66,$00
        DEFB $08,$FF,$10, $0B,$FF,$D0, $0F,$FF,$F0, $00,$7E,$00
        ; frame 0 (q1), fase 6
        DEFB $00,$06,$00, $00,$06,$00, $00,$0F,$00, $00,$19,$80
        DEFB $02,$3F,$C4, $02,$FF,$F4, $03,$FF,$FC, $00,$1F,$80
        ; frame 1 (q2), fase 0
        DEFB $01,$80,$00, $01,$80,$00, $03,$C0,$00, $06,$60,$00
        DEFB $8F,$F1,$00, $BF,$FD,$00, $FF,$FF,$00, $01,$80,$00
        ; frame 1 (q2), fase 2
        DEFB $00,$60,$00, $00,$60,$00, $00,$F0,$00, $01,$98,$00
        DEFB $23,$FC,$40, $2F,$FF,$40, $3F,$FF,$C0, $00,$60,$00
        ; frame 1 (q2), fase 4
        DEFB $00,$18,$00, $00,$18,$00, $00,$3C,$00, $00,$66,$00
        DEFB $08,$FF,$10, $0B,$FF,$D0, $0F,$FF,$F0, $00,$18,$00
        ; frame 1 (q2), fase 6
        DEFB $00,$06,$00, $00,$06,$00, $00,$0F,$00, $00,$19,$80
        DEFB $02,$3F,$C4, $02,$FF,$F4, $03,$FF,$FC, $00,$06,$00

;------------------------------------------------------------------------------
; Nave mae (UFO): 16x8 px, 2B/linha. Fase 13: cruza a row 1.
;------------------------------------------------------------------------------
mae_tab:
        DEFB $03,$C0             ; linha 0: ....001111000000
        DEFB $0F,$F0             ; linha 1: ....111111110000
        DEFB $3F,$FC             ; linha 2: ..11111111111100
        DEFB $7F,$FE             ; linha 3: .1111111111111110
        DEFB $FF,$FF             ; linha 4: 1111111111111111
        DEFB $FF,$FF             ; linha 5: 1111111111111111
        DEFB $18,$18             ; linha 6: ...1100000011000 (pods)
        DEFB $00,$00             ; linha 7: (vazia)

;------------------------------------------------------------------------------
; Escudo: 24x16 px, 3 bytes/linha x 16 linhas = 48 bytes.
; Linhas 0-10 cheias (24 px); linhas 11-15 com arco central (portal).
;------------------------------------------------------------------------------
escudo:
        DEFB $03,$FF,$C0          ; linha 0
        DEFB $0F,$FF,$F0          ; linha 1
        DEFB $3F,$FF,$FC          ; linha 2
        DEFB $7F,$FF,$FE          ; linha 3
        DEFB $FF,$FF,$FF          ; linha 4
        DEFB $FF,$FF,$FF          ; linha 5
        DEFB $FF,$FF,$FF          ; linha 6
        DEFB $FF,$FF,$FF          ; linha 7
        DEFB $FF,$FF,$FF          ; linha 8
        DEFB $FF,$FF,$FF          ; linha 9
        DEFB $FF,$FF,$FF          ; linha 10
        DEFB $FE,$00,$7F          ; linha 11
        DEFB $FE,$00,$7F          ; linha 12
        DEFB $FE,$00,$7F          ; linha 13
        DEFB $FE,$00,$7F          ; linha 14
        DEFB $FE,$00,$7F          ; linha 15

;------------------------------------------------------------------------------
; Invasores: 3 tipos x 2 frames, 16x8 = 2B/linha (16 bytes/frame).
; Dados validados (sprite_check.py: 0 divergencias). Fase 5 usa apenas q1;
; q2 entra na Fase 6 (animacao).
;------------------------------------------------------------------------------
inv_squid_q1: DEFB $01,$80,$03,$C0,$07,$E0,$0D,$B0,$0F,$F0,$02,$40,$05,$A0,$0A,$50
inv_squid_q2: DEFB $01,$80,$03,$C0,$07,$E0,$0D,$B0,$0F,$F0,$05,$A0,$08,$10,$04,$20
inv_crab_q1:  DEFB $08,$20,$04,$40,$0F,$E0,$1B,$B0,$3F,$F8,$2F,$E8,$28,$28,$06,$C0
inv_crab_q2:  DEFB $08,$20,$24,$48,$2F,$E8,$3B,$B8,$3F,$F8,$1F,$F0,$08,$20,$10,$10
inv_octo_q1:  DEFB $03,$C0,$1F,$F8,$3F,$FC,$39,$9C,$3F,$FC,$06,$60,$0D,$B0,$38,$1C
inv_octo_q2:  DEFB $03,$C0,$1F,$F8,$3F,$FC,$39,$9C,$3F,$FC,$0E,$70,$19,$98,$0C,$30

;------------------------------------------------------------------------------
; Fase 12: som AY-3-8912 (TK95 / Spectrum 48K)
; Portas (ESPectrum, AY48 para TK90X/TK95): $FFFD = latch de registro,
; $BFFD = escrita de dados. Mapa de hardware: R0/R1 = periodo do tom A,
; R6 = periodo do ruido, R7 = mixer (ativo em baixo: bit0/1/2 = tom A/B/C,
; bit3/4/5 = ruido, bit6/7 = I/O), R8/R9/R10 = volumes A/B/C (bit4 = selecao
; de envelope; 0 = volume direto, sem envelope). f_tom = 1773400/(16*periodo).
; Efeitos no canal B (blip = tom B, explosao = ruido B): a marcha no canal A
; nunca pausa. fx_cnt conta frames no fx_tick (1x/frame); ao expirar silencia
; o canal B (R9=0) e devolve o mixer ao canal A. Musica: marcha de 4 notas no
; canal A, passo = MUS_BASE - inv_row0 (acelera conforme a formacao desce).
;------------------------------------------------------------------------------
AY_SEL   equ $FFFD
AY_DAT   equ $BFFD
AY_MIX   equ $FE                 ; mixer: so tom A (musica), B/C/ruido off
AY_MIXT  equ $FC                 ; mixer: tom A + tom B (blip), ruido off
AY_MIXN  equ $EE                 ; mixer: tom A + ruido B (explosao), tom B off
AY_VOL   equ 12                  ; volume dos efeitos (0-15; bit4=0 -> direto)
MUS_VOL  equ 8                   ; fase 15: volume da marcha (canal A) - mais baixo q os efeitos
MUS_BASE equ 16                  ; passo = MUS_BASE - inv_row0 (4..14 frames)

mus_tab  DW 252, 282, 317, 336 ; A4, G4, F4, E4 (subida 2 oitavas: 331-439 Hz)

ay_init:                         ; AY mudo: mixer + volumes A/B = 0
        ld a, 7
        call ay_reg
        ld a, AY_MIX
        call ay_val
        xor a
        ld b, a
        ld a, 8
        call ay_reg
        ld a, b
        call ay_val
        ld a, 9                   ; R9 = 0: mata ruido residual do canal B
        call ay_reg
        xor a
        call ay_val
        ret

ay_reg:                          ; a = numero do registro (latch em $FFFD)
        push bc
        ld bc, AY_SEL
        out (c), a
        pop bc
        ret

ay_val:                          ; a = valor do registro selecionado ($BFFD)
        push bc
        ld bc, AY_DAT
        out (c), a
        pop bc
        ret

ay_tone:                         ; hl = periodo (12 bits) -> R1 (hi) / R0 (lo)
        ld a, h
        and $0F
        ld b, a
        ld a, 1
        call ay_reg
        ld a, b
        call ay_val
        ld a, 0
        call ay_reg
        ld a, l
        call ay_val
        ret

ay_tone_b:                       ; hl = periodo (12 bits) -> R3 (hi) / R2 (lo)
        ld a, h
        and $0F
        ld b, a
        ld a, 3
        call ay_reg
        ld a, b
        call ay_val
        ld a, 2
        call ay_reg
        ld a, l
        call ay_val
        ret

fx_tone:                         ; hl = periodo; blip no canal B (fx_cnt pelo chamador)
        call ay_tone_b
        ld a, 9
        call ay_reg
        ld a, AY_VOL
        call ay_val
        ld a, 7
        call ay_reg
        ld a, AY_MIXT
        call ay_val
        ret

fx_noise:                        ; hl = periodo do ruido (R6); ruido no canal B
        ld a, 6
        call ay_reg
        ld a, l
        call ay_val
        ld a, 9
        call ay_reg
        ld a, AY_VOL
        call ay_val
        ld a, 7
        call ay_reg
        ld a, AY_MIXN
        call ay_val
        ret

fx_tick:                         ; 1x/frame: conta o efeito; ao expirar silencia B
        ld a, (fx_cnt)
        or a
        ret z
        dec a
        ld (fx_cnt), a
        ret nz
        ld a, 9                   ; R9 = 0 (silencia o canal B)
        call ay_reg
        xor a
        call ay_val
        ld a, 7
        call ay_reg
        ld a, AY_MIX              ; mixer de volta: so tom A (musica)
        call ay_val
        ret

musica:                          ; 1x/frame (jogo ativo): marcha de fundo
        ld a, 8                   ; R8 = MUS_VOL reafirmado todo frame: volume
        call ay_reg               ; estavel do 1o frame (sem rampa/envelope)
        ld a, MUS_VOL
        call ay_val
        ld a, (mus_cnt)
        or a
        jr z, .mu_new
        dec a
        ld (mus_cnt), a
        ret
.mu_new:
        ld a, (inv_row0)
        ld b, a
        ld a, MUS_BASE
        sub b                     ; passo = 16 - row0 (4..14)
        ld (mus_cnt), a
        ld a, (mus_idx)
        add a, a                  ; *2 (tabela DW)
        ld e, a
        ld d, #0
        ld hl, mus_tab
        add hl, de
        ld a, (hl)                ; periodo: byte baixo
        ld b, a
        inc hl
        ld a, (hl)                ; periodo: byte alto
        and $0F
        ld c, a
        ld a, 1
        call ay_reg
        ld a, c
        call ay_val
        ld a, 0
        call ay_reg
        ld a, b
        call ay_val
        ld a, 8
        call ay_reg
        ld a, MUS_VOL
        call ay_val
        ld a, (mus_idx)
        inc a
        and $03
        ld (mus_idx), a
        ret

som_tiro:                        ; blip agudo (A4, 2 frames) no canal B
        ld hl, 252
        call fx_tone
        ld a, 2
        ld (fx_cnt), a
        ret

som_exp:                         ; explosao de invasor: ruido (R6=30, 5 frames)
        ld hl, 30
        call fx_noise
        ld a, 5
        ld (fx_cnt), a
        ret

som_morte:                       ; explosao da nave: ruido grave (R6=45, 8 frames)
        ld hl, 45
        call fx_noise
        ld a, 8
        ld (fx_cnt), a
        ret

code_end:

        MAKE_TAP "base.tap", "BASE", start, start, code_end
