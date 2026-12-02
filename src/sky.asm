; ------------------------------------------------------------------ sky.asm
; Things in the sky: the black triangles that cross it now and then, and the
; banner message at the start of the tunnel.
;
; Neither is known to the column renderer, which believes the sky is plain
; background.  So each page remembers what was drawn there, and repairs
; what the renderer or the sprites wiped.

; ---------------------------------------------------------------- banner
MSGX    equ 14              ; first byte column
MSGY    equ 4               ; first line (16 lines: double height)
MSGW    equ 36              ; 9 characters of 4 bytes
MSGBUF  equ #BE40           ; screen hole: the banner, 8 rows of MSGW bytes

msgon:  db 0
msgtm:  db 0                ; ticks left (counted down in logic)
msgfr:  db 0
MSGTXT: db "SECTOR 00",0

; msgsector: announce the sector after this one
msgsector:
        ld a,(sector)
        inc a
        ld b,"0"-1
.t:     inc b
        sub 10
        jr nc,.t
        add a,"0"+10
        ld (MSGTXT+8),a
        ld a,b
        ld (MSGTXT+7),a
        ld hl,MSGTXT
        ; fall into msgset

; msgset: HL = 9 characters: render them (pen 15 on pen 0) and show them
msgset: ld ix,MSGBUF
.ch:    ld a,(hl)
        or a
        jr z,.done
        inc hl
        push hl
        sub 32
        ld hl,FONT1
        cp 56
        jr c,.f
        sub 56
        ld hl,FONT2
.f:     ld e,a
        ld d,0
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de               ; HL = glyph
        push ix
        pop de                  ; DE = this character's column, row 0
        ld b,8
.r:     ld c,(hl)
        inc hl
        push hl
        ex de,hl
        ld e,4
.p:     xor a
        rl c
        jr nc,.p1
        or #AA                  ; left pixel
.p1:    rl c
        jr nc,.p2
        or #55                  ; right pixel
.p2:    ld (hl),a
        inc hl
        dec e
        jr nz,.p
        ld de,MSGW-4
        add hl,de
        ex de,hl
        pop hl
        djnz .r
        ld de,4
        add ix,de
        pop hl
        jr .ch
.done:  ld a,150
        ld (msgtm),a
        xor a
        ld (msgfr),a
        inc a
        ld (msgon),a
        ret

; msgdraw: after the column renderer.  Both pages at first, then two frames
; in every 8 (repairing what sprites wiped), and in between only the columns
; a spire reaches into.  When the time is up, the renderer repaints it.
msgdraw:
        ld a,(msgon)
        or a
        ret z
        ld a,(msgtm)
        or a
        jr z,.end
        ld a,(msgfr)
        inc a
        ld (msgfr),a
        cp 3
        jr c,msgblit
        and 6
        jr z,msgblit
        ld c,MSGX
.s:     ld l,c
        ld h,hi(NEWP)
        set 7,l                 ; NSTY
        ld a,(hl)
        or a
        jr z,.n
        res 7,l                 ; NTOP
        ld a,(hl)
        cp MSGY+16
        call c,mstrip
.n:     inc c
        ld a,c
        cp MSGX+MSGW
        jr nz,.s
        ret
.end:   xor a
        ld (msgon),a
        ld h,hi(BUFA)
        call .dm
        ld h,hi(BUFB)
.dm:    ld c,MSGX
        ld b,MSGW
        ld de,(MSGY+16)*256+MSGY
        ; fall into mdirty

; mdirty: H = column state page, columns C.., B of them: lines [E, D) dirty
mdirty: ld a,c
        or #C0
        ld l,a
        ld a,(hl)
        cp e
        jr c,.d1
        ld (hl),e
.d1:    inc h
        ld l,c
        ld a,(hl)
        cp d
        jr nc,.d2
        ld (hl),d
.d2:    dec h
        inc c
        djnz mdirty
        ret

; msgblit: the whole banner on the drawn page
msgblit:
        ld hl,MSGBUF
        ld c,MSGY
.r:     call .ln
        inc c
        call .ln
        inc c
        ld de,MSGW
        add hl,de
        ld a,c
        cp MSGY+16
        jr nz,.r
        ret
.ln:    push bc
        push hl
        ld l,c
        ld h,hi(LINELO)
        ld a,(hl)
        add a,MSGX
        ld e,a
        inc h
        ld a,(pmask)
        and (hl)
        ld d,a
        pop hl
        push hl
        ld bc,MSGW
        ldir
        pop hl
        pop bc
        ret

; mstrip: column C of the banner (C kept)
mstrip: push bc
        ld a,c
        sub MSGX
        ld e,a
        ld d,0
        ld ix,MSGBUF
        add ix,de
        ld b,MSGY
.r:     ld a,(ix+0)
        call .pl
        inc b
        call .pl
        inc b
        ld de,MSGW
        add ix,de
        ld a,b
        cp MSGY+16
        jr nz,.r
        pop bc
        ret
.pl:    push af                 ; A at line B, column C
        ld l,b
        ld h,hi(LINELO)
        ld a,(hl)
        add a,c
        ld e,a
        inc h
        ld a,(pmask)
        and (hl)
        ld d,a
        pop af
        ld (de),a
        ret

; ---------------------------------------------------------------- triangle
; A flat black triangle, three white lights at its corners and a red one in
; the middle, flying high over the field on a straight line across the
; player's view.  Drawn column by column in pen 0 (black in every sector palette),
; clipped under the spire tops, with the edges stepped in 8.8 fixed point.
TRALT   equ 2200            ; flying height (of the middle: tilted towards the player)
TRZMIN  equ 2048            ; corners nearer than this: not drawn (off the top anyway)
TRVEL   equ 32              ; units per tick
TRLIFE  equ 800             ; ticks

TRI:    ds OSIZE            ; position, velocity, O_A = heading
trion:  db 0
trtm:   dw 400              ; ticks to the next one
trlf:   dw 0

; trtick: once per tick (logic)
trtick: ld a,(trion)
        or a
        jr nz,.fly
        ld a,(gstate)
        cp GS_TRANSIT
        ret z
        ld hl,(trtm)
        dec hl
        ld (trtm),hl
        ld a,h
        or l
        ret nz
        ld ix,TRI               ; a new one, 14000-16000 units away, just
        call rnd                ; outside the view (52-56 degrees to one
        and 3                   ; side), crossing it 8000-10000 units deep
        add a,37
        ld b,a                  ; B = bearing offset
        call rnd
        ld e,a                  ; E bit 7: which side
        and 7
        add a,64-4
        add a,b
        ld c,a                  ; C = heading - bearing: across, +-4
        bit 7,e
        jr z,.sd
        xor a                   ; the other side: mirrored
        sub b
        ld b,a
        xor a
        sub c
        ld c,a
.sd:    push bc
        ld a,(pang+1)
        sub b                   ; A = bearing
        push af
        call rnd
        and 15
        add a,112
        ld c,a
        pop af
        push af
        call placeat
        pop af
        pop bc
        add a,c                 ; heading
        ld ix,TRI
        ld (ix+O_A),a
        ld c,TRVEL
        call dirvec
        ld ix,TRI
        ld (ix+O_VX),l
        ld (ix+O_VX+1),h
        ld (ix+O_VY),e
        ld (ix+O_VY+1),d
        ld hl,TRLIFE
        ld (trlf),hl
        ld a,1
        ld (trion),a
        ret
.fly:   ld ix,TRI
        call omove
        ld hl,(trlf)
        dec hl
        ld (trlf),hl
        ld a,h
        or l
        ret nz
        ; fall into trioff

; trioff: gone (both pages erase it by themselves); the next in 15-35 s
trioff: xor a
        ld (trion),a
        call rnd
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,750
        add hl,de
        ld (trtm),hl
        ret

; per page: in a screen hole T[64] first lines (bit 7: wiped since) and
; B[64] end lines; here the first and last column and four lights (column, line)
TP_SPAN equ 0
TP_LT   equ 2
TRTBA   equ #BF80           ; the last 128 bytes of the banner's hole
NTB     equ PYLS            ; this frame's ranges, T at +c, B at +64+c (PYLS is free while drawing)
        assert MSGBUF+8*MSGW <= TRTBA
TRTBB   equ FONT2+40*8      ; the last 128 bytes of the font's hole
        assert lo(TRTBA) == #80 && lo(TRTBB) == #80
TRLA:   ds 10
TRLB:   ds 10
trlp:   dw TRLA

trpg:   dw 0
tzc:    dw 0
txc:    dw 0
tang:   db 0
trzv:   dw 0
trby:   dw 0
tvp:    dw 0
TV:     ds 12               ; corners on screen: x (pixels), y (lines); sorted by x
tsac:   dw 0                ; edge slopes (lines per pixel, 8.8)
tsab:   dw 0
tsbc:   dw 0
tcb:    db 0                ; first column of the B-C part
tsend:  db 0
trc0:   db 0                ; columns this frame
trc1:   db 0
tce:    db 0
tcol:   db 0
tt0:    db 0
tb0:    db 0
tt1:    db 0
tb1:    db 0
tlim:   db 0
tdmg:   db 0
tlx:    dw 0
tly:    dw 0

; trsel: HL = this page's T/B lines, trlp = its columns and lights
trsel:  ld hl,TRLA
        ld de,TRTBA
        ld a,(drawpage)
        cp #C0
        jr z,.p
        ld hl,TRLB
        ld de,TRTBB
.p:     ld (trlp),hl
        ex de,hl
        ret

; tripre: before the renderer: mark the columns whose triangle lines are
; about to be repainted by a dirty mark (bit 7 of T)
tripre: call trsel
        ld ix,(trlp)
        ld c,(ix+TP_SPAN)       ; first column
        ld a,(ix+TP_SPAN+1)
        sub c
        ret c
        inc a
        ld b,a                  ; count
        ld a,l
        add a,c
        ld l,a
        adc a,h
        sub l
        ld h,a
        push hl
        pop ix                  ; IX = T of the first column (B at +64)
        ld a,(curbuf)
        ld d,a
.c:     ld a,c                  ; DLO < B and DHI > T: wiped
        or #C0
        ld l,a
        ld h,d
        ld a,(hl)
        cp (ix+64)
        jr nc,.n
        inc h
        ld l,c
        ld a,(ix+0)
        cp (hl)
        jr nc,.n
        set 7,(ix+0)
.n:     inc ix
        inc c
        djnz .c
        ret

; tridraw: after the renderer, before the sprites.  Pass 1 steps the edges
; into NTB, pass 2 compares each column with the page and repairs changes.
tridraw:
        call trsel
        ld (trpg),hl
        ld a,h
        ld (.pg+1),a
        ld a,64                 ; nothing new unless visible
        ld (trc0),a
        xor a
        ld (trc1),a
        ld a,(trion)
        or a
        call nz,trgeom
        ld ix,(trlp)            ; columns: old span + new span
        ld a,(ix+TP_SPAN)
        ld b,a
        ld a,(trc0)
        cp b
        jr c,.m0
        ld a,b
.m0:    ld (tcol),a
        ld a,(ix+TP_SPAN+1)
        ld b,a
        ld a,(trc1)
        cp b
        jr nc,.m1
        ld a,b
.m1:    ld (tce),a
        ld a,(trc0)
        ld (ix+TP_SPAN),a
        ld a,(trc1)
        ld (ix+TP_SPAN+1),a
        ld a,(tce)
        ld b,a
        ld a,(tcol)
        cp 64
        jp nc,trlights
        cp b
        jr z,.go
        jp nc,trlights
.go:    call trpass1
        ld a,(tcol)
        ld c,a
        ld a,(tce)
        sub c
        inc a
        ld b,a
.c2:    ld l,c
        ld h,hi(NTB)
        ld e,(hl)               ; new first line
        set 6,l
        ld d,(hl)               ; new end line
        ld a,c
        or #80
        ld l,a
.pg:    ld h,0
        ld a,(hl)               ; (bit 7: wiped, never equal)
        cp e
        jr nz,.ch
        set 6,l
        ld a,(hl)
        cp d
        jr nz,.ch
.n2:    inc c
        djnz .c2
        jp trlights
.ch:    push bc
        call trcol
        pop bc
        jr .n2

; trcol: column C changes to [E, D).  With [t0, e) the black there now
; (e = old end, at most the spire top): erase [t0, min(t1, e)) and
; [max(b1, t0), e); black over [t1, min(b1, t0)) and [max(t1, e), b1),
; or all of [t1, b1) if the column was wiped.
trcol:  ld a,c
        ld (tcol),a
        ld hl,(trpg)
        add a,l
        ld l,a
        ld a,(hl)               ; old first line (bit 7: wiped)
        ld (hl),e
        ld (tdmg),a
        and #7F
        ld b,a                  ; B = t0
        set 6,l
        ld a,(hl)               ; old end line
        ld (hl),d
        ld c,a
        ld a,(tcol)             ; C = e: not below the spire top
        or #80
        ld l,a
        ld h,hi(NEWP)
        ld a,(hl)
        or a
        jr z,.l0
        res 7,l
        ld a,(hl)
        cp c
        jr nc,.l0
        ld c,a
.l0:    ld a,e                  ; erase [t0, min(t1, e))
        cp c
        jr c,.q1
        ld a,c
.q1:     cp b
        jr z,.q2
        jr c,.q2
        push bc
        push de
        ld c,a
        call tbg
        pop de
        pop bc
.q2:     ld a,d                  ; erase [max(b1, t0), e)
        cp b
        jr nc,.q3
        ld a,b
.q3:     cp c
        jr nc,.q4
        push bc
        push de
        ld b,a
        call tbg
        pop de
        pop bc
.q4:     ld a,(tdmg)
        rla
        jr c,.all
        ld a,d                  ; black [t1, min(b1, t0))
        cp b
        jr c,.q5
        ld a,b
.q5:     cp e
        jr z,.q6
        jr c,.q6
        push bc
        push de
        ld b,e
        ld c,a
        call tblk
        pop de
        pop bc
.q6:     ld a,e                  ; black [max(t1, e), b1)
        cp c
        jr nc,.q7
        ld a,c
.q7:     cp d
        ret nc
        ld b,a
        ld c,d
        jp tblk
.all:   ld a,e
        cp d
        ret nc
        ld b,e
        ld c,d
        jp tblk

; trpass1: this frame's ranges into NTB: nothing over [tcol, tce], the
; triangle over [trc0, trc1], in two parts: the short edge is A-B up to B's
; column, B-C from there
trpass1:
        ld a,(trc0)
        ld b,a
        ld a,(trc1)
        cp b
        jr nc,.vis
        ld a,(tcol)             ; nothing visible: no lines anywhere
        ld c,a
        ld a,(tce)
        jp tzero
.vis:   ld a,(tcol)             ; none left and right of the triangle
        ld c,a
        ld a,(trc0)
        or a
        jr z,.v1
        dec a
        call tzero
.v1:    ld a,(trc1)
        inc a
        ld c,a
        ld a,(tce)
        call tzero
        ld hl,(TV+4)            ; B's column: B.x >> 1 in [trc0, trc1 + 1]
        sra h
        rr l
        bit 7,h
        jr z,.b0
        ld hl,0
.b0:    ld a,h
        or a
        ld a,64
        jr nz,.b1
        ld a,l
        cp 64
        jr c,.b1
        ld a,64
.b1:    ld c,a
        ld a,(trc0)
        cp c
        jr c,.b2
        ld c,a
.b2:    ld a,(trc1)
        inc a
        cp c
        jr nc,.b3
        ld c,a
.b3:    ld a,c
        ld (tcb),a
        ld (tsend),a
        ld hl,(tsac)
        add hl,hl
        ld (tseg.sl+1),hl
        ld hl,(tsab)
        add hl,hl
        ld (tseg.ss+1),hl
        ld a,(trc0)
        ld ix,TV
        ld de,(tsac)
        call tyat
        push hl
        ld a,(trc0)
        ld ix,TV
        ld de,(tsab)
        call tyat
        ex de,hl
        pop hl
        ld a,(trc0)
        call tseg
        push hl                 ; the long edge goes on
        ld a,(trc1)
        inc a
        ld (tsend),a
        ld hl,(tsbc)
        add hl,hl
        ld (tseg.ss+1),hl
        ld a,(tcb)
        ld ix,TV+4
        ld de,(tsbc)
        call tyat
        ex de,hl
        pop hl
        ld a,(tcb)
        jp tseg

; tzero: no lines in columns [C, A]
tzero:  sub c
        ret c
        inc a
        ld b,a
        ld l,c
        ld h,hi(NTB)
        xor a
.z:     ld (hl),a
        set 6,l
        ld (hl),a
        res 6,l
        inc l
        djnz .z
        ret

; tseg: columns [A, tsend): HL = long edge, DE = short edge (8.8 + #8080)
tseg:   ld b,a
        ld a,(tsend)
        cp b
        ret z
        ret c
        ld (.en+1),a
        ld xl,b
        ld xh,hi(NTB)
.l:     ld a,h                  ; upper and lower edge (biased: unsigned)
        cp d
        jr c,.a
        ld b,h
        ld a,d
        jr .t
.a:     ld b,d
        ld a,h
.t:     sub 128                 ; first line, at least 0
        jr nc,.t1
        xor a
.t1:    ld c,a
        ld a,b
        sub 128                 ; end line
        jr c,.ez
        jr z,.ez
        cp c
        jr z,.p
        jr nc,.ok
.p:     ld a,c                  ; at least one line
        inc a
.ok:    ld b,a
        push hl                 ; not into this column's spire
        ld a,xl
        or #80
        ld l,a
        ld h,hi(NEWP)
        ld a,(hl)
        or a
        ld a,HOR
        jr z,.nl
        res 7,l
        ld a,(hl)
.nl:    pop hl
        cp b
        jr nc,.k
        ld b,a
.k:     ld a,c
        cp b
        jr nc,.ez
        ld (ix+0),c
        ld (ix+64),b
        jr .sl
.ez:    xor a
        ld (ix+0),a
        ld (ix+64),a
.sl:    ld bc,0                 ; 2 * long slope
        add hl,bc
        ex de,hl
.ss:    ld bc,0                 ; 2 * short slope
        add hl,bc
        ex de,hl
        inc ix
        ld a,xl
.en:    cp 0
        jr nz,.l
        ret

; tyat: HL = y at the sample x of column A on the edge from corner IX with
; slope DE: y * 256 + (2A + 1 - x) * slope, + #8080 (rounding, unsigned)
tyat:   ld l,a
        ld h,0
        add hl,hl
        inc hl
        ld c,(ix+0)
        ld b,(ix+1)
        or a
        sbc hl,bc
        ld a,l
        call mula
        ld a,(ix+2)
        add a,h
        ld h,a
        ld bc,#8080
        add hl,bc
        ret

; trlights: blacken last time's lights (where the triangle still is), draw
; the new ones inside it: corners pulled in a quarter towards the middle
trlights:
        ld ix,(trlp)
        ld de,TP_LT
        add ix,de
        ld b,4
.o:     push bc
        ld c,(ix+0)
        ld a,c
        cp 64
        jr nc,.o1
        ld l,(ix+1)
        ld h,0
        xor a
        call tlit
.o1:    ld (ix+0),#FF
        inc ix
        inc ix
        pop bc
        djnz .o
        ld a,(trc0)
        ld b,a
        ld a,(trc1)
        cp b
        ret c
        ld ix,(trlp)
        ld de,TP_LT
        add ix,de
        ld hl,(TV)              ; S = sum of the corners
        ld de,(TV+4)
        add hl,de
        ld de,(TV+8)
        add hl,de
        ld (tlx),hl
        ld hl,(TV+2)
        ld de,(TV+6)
        add hl,de
        ld de,(TV+10)
        add hl,de
        ld (tly),hl
        ld iy,TV                ; corner lights: V + (S - 3V) / 8
        ld b,3
.c:     push bc
        ld e,(iy+0)
        ld d,(iy+1)
        ld hl,(tlx)
        call tin8
        push hl
        ld e,(iy+2)
        ld d,(iy+3)
        ld hl,(tly)
        call tin8
        pop de
        ld a,#FF                ; white
        call tlight
        ld de,4
        add iy,de
        pop bc
        djnz .c
        ld a,(frames)           ; the red one pulses
        and 16
        ret z
        ld a,(sector)
        dec a
        and 3
        ld e,a
        ld d,0
        ld hl,REDB
        add hl,de
        ld a,(hl)
        push af
        ld hl,(tlx)             ; middle: S * 11 / 32
        call t11
        push hl
        ld hl,(tly)
        call t11
        pop de
        pop af
        ; fall into tlight

; tlight: A = byte at pixel x DE, line HL (inside the triangle only); kept
; in the page's light list at IX
tlight: ld c,a
        ld a,d                  ; 0 <= x < 128
        or a
        ret nz
        ld a,e
        cp 128
        ret nc
        ld a,h                  ; 0 <= y < 128
        or a
        ret nz
        srl e
        ld a,c
        ld c,e
        ld (ix+0),c
        ld (ix+1),l
        inc ix
        inc ix
        ; fall into tlit

; tlit: A = byte over lines L, L+1 of column C, where the triangle is
tlit:   ld (.v+1),a
        ld a,l
        ld (.y+1),a
        ld hl,(trpg)
        ld a,c
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
        and #7F
        ld d,a                  ; D = first line
        ld a,l
        add a,64
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld e,(hl)               ; E = end line
.y:     ld b,0
        call .one
        inc b
.one:   ld a,b
        cp d
        ret c
        cp e
        ret nc
        push de
        ld l,b
        ld h,hi(LINELO)
        ld a,(hl)
        add a,c
        ld e,a
        inc h
        ld a,(pmask)
        and (hl)
        ld d,a
.v:     ld a,0
        ld (de),a
        pop de
        ret

; tin8: HL = DE + (HL - 3 DE) / 8 (signed)
tin8:   or a
        sbc hl,de
        or a
        sbc hl,de
        or a
        sbc hl,de
        sra h
        rr l
        sra h
        rr l
        sra h
        rr l
        add hl,de
        ret

; t11: HL = HL * 11 / 32 (signed, about a third)
t11:    ld d,h
        ld e,l
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,bc
        add hl,de
        ld b,5
.s:     sra h
        rr l
        djnz .s
        ret

; tadr: HL = screen address of line B, column tcol, on the drawn page (B, C, D kept)
tadr:   ld l,b
        ld h,hi(LINELO)
        ld a,(tcol)
        add a,(hl)
        ld e,a
        inc h
        ld a,(pmask)
        and (hl)
        ld h,a
        ld l,e
        ret

; tblk / tbg: lines [B, C) of column tcol black / background (1-2 lines
; written directly, longer runs with the unrolled fills)
tblk:   ld a,c
        sub b
        cp 3
        jr nc,.l
.s:     call tadr
        ld (hl),0
        inc b
        ld a,b
        cp c
        jr nz,.s
        ret
.l:     call tadr
        xor a
        jp fill_c
tbg:    ld a,c
        sub b
        cp 3
        jr nc,.l
.s:     call tadr
        ld de,BGGRAD
        ld a,b
        add a,e
        ld e,a
        adc a,d
        sub e
        ld d,a
        ld a,(de)
        ld (hl),a
        inc b
        ld a,b
        cp c
        jr nz,.s
        ret
.l:     call tadr
        jp fill_bg

; trgeom: corners on screen, sorted by x; columns trc0..trc1 and the edge
; slopes.  Leaves trc0 > trc1 if nothing is to be drawn.
trgeom: ld ix,TRI
        ld l,(ix+O_X+1)
        ld h,(ix+O_X+2)
        ld de,(px)
        or a
        sbc hl,de
        call .chk
        ret c
        ld (odx),hl
        ld l,(ix+O_Y+1)
        ld h,(ix+O_Y+2)
        ld de,(py)
        or a
        sbc hl,de
        call .chk
        ret c
        ld (ody),hl
        ld hl,(odx)             ; centre: z = (dx*S + dy*C) >> 7
        ld a,(sinv)
        call mul16s8
        push hl
        ld hl,(ody)
        ld a,(cosv)
        call mul16s8
        pop de
        add hl,de
        ld (tzc),hl
        ld hl,(odx)             ; x = (dx*C - dy*S) >> 7
        ld a,(cosv)
        call mul16s8
        push hl
        ld hl,(ody)
        ld a,(sinv)
        call mul16s8
        pop de
        ex de,hl
        or a
        sbc hl,de
        ld (txc),hl
        ld a,(TRI+O_A)          ; the corners: nose and +-120 degrees
        ld hl,pang+1
        sub (hl)
        ld (tang),a
        ld hl,TV
        ld (tvp),hl
        ld b,3
.cn:    push bc
        ld a,(tang)
        add a,64
        call s16                ; z = zc + R cos
        push hl
        ld de,(tzc)
        add hl,de
        ld (trzv),hl
        ld de,TRZMIN
        or a
        sbc hl,de
        pop de
        jp m,.rej
        sra d                   ; tilted: the far side 3/4 of the depth higher
        rr e
        ld h,d
        ld l,e
        sra h
        rr l
        add hl,de
        ex de,hl
        ld hl,EYE-TRALT
        or a
        sbc hl,de
        ld (trby),hl
        ld a,(tang)
        call s16                ; x = xc + R sin
        ld de,(txc)
        add hl,de
        ex de,hl
        ld hl,(trzv)
        ld bc,(trby)
        call oproj
        jp c,.rej
        ld hl,(osy)             ; y >= -120 (8.8 edges)
        ld de,120
        add hl,de
        bit 7,h
        jp nz,.rej
        ld hl,(osx)             ; -128 <= x < 384
        ld de,128
        add hl,de
        ld a,h
        cp 2
        jp nc,.rej
        ld hl,(tvp)
        ld de,(osx)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(osy)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (tvp),hl
        ld a,(tang)
        add a,85
        ld (tang),a
        pop bc
        dec b
        jp nz,.cn
        ld ix,TV                ; sort by x
        call tsort
        ld ix,TV+4
        call tsort
        ld ix,TV
        call tsort
        ld hl,(TV)              ; first column: A.x >> 1, at least 0
        sra h
        rr l
        bit 7,h
        jr z,.c0
        ld hl,0
.c0:    ld a,h
        or a
        ret nz
        ld a,l
        cp 64
        ret nc
        ld (trc0),a
        ld hl,(TV+8)            ; last column: (C.x - 1) >> 1, at most 63
        dec hl
        sra h
        rr l
        bit 7,h
        jp nz,.emp
        ld a,h
        or a
        ld a,63
        jr nz,.c1
        ld a,l
        cp 64
        jr c,.c1
        ld a,63
.c1:    ld (trc1),a
        ld b,a
        ld a,(trc0)
        cp b
        jr z,.sl
        jp nc,.emp
.sl:    ld hl,(TV+8)            ; slopes
        ld de,(TV)
        ld bc,(TV+10)
        ld ix,(TV+2)
        call tslope
        ld (tsac),hl
        ld hl,(TV+4)
        ld de,(TV)
        ld bc,(TV+6)
        ld ix,(TV+2)
        call tslope
        ld (tsab),hl
        ld hl,(TV+8)
        ld de,(TV+4)
        ld bc,(TV+10)
        ld ix,(TV+6)
        call tslope
        ld (tsbc),hl
        ret
.emp:   ld a,64
        ld (trc0),a
        xor a
        ld (trc1),a
        ret
.rej:   pop bc
        jr .emp
.chk:   ld a,h                  ; carry if |HL| >= 16384
        bit 7,a
        jr z,.c2
        cpl
.c2:    cp #40
        ccf
        ret

; tslope: HL = (BC - IX) * 256 / (HL - DE), 0 if HL = DE (8.8, +-16000)
tslope: or a
        sbc hl,de
        jr nz,.d
        ld hl,0
        ret
.d:     push hl
        push bc
        pop hl
        push ix
        pop de
        or a
        sbc hl,de
        ex de,hl                ; DE = dy
        pop bc                  ; BC = dx (> 0)
        ; fall into sdiv

; sdiv: HL = DE * 256 / BC (|DE| < 256, 0 < BC < 512), at most +-16000.
; With BC = m * 2^-e (m = 128..255): |DE| * T_REC(m) * 2^e / 64
sdiv:   ld a,d
        ld (.sg+1),a
        bit 7,d
        call nz,negde
        ld a,b
        or a
        jr z,.n
        srl b                   ; 256..511: m = BC / 2, >> 7
        rr c
        ld a,c
        ld b,7
        jr .t
.n:     ld b,6                  ; < 256: m = BC << e, >> (6 - e)
        ld a,c
.nl:    bit 7,a
        jr nz,.t
        add a,a
        dec b
        jr .nl
.t:     sub 128
        ld l,a
        ld h,hi(T_REC)
        ld a,(hl)
        push bc
        call mul8u              ; HL = |DE| * T_REC(m)
        pop bc
        bit 7,b
        jr z,.r
        add hl,hl               ; BC = 1
        jr .c
.r:     ld a,b
        or a
        jr z,.c
.rs:    srl h
        rr l
        djnz .rs
.c:     ld a,h
        cp #3E
        jr c,.sg
        ld hl,16000
.sg:    ld a,0
        or a
        ret p
        jp neghl

; mula: HL = DE * A (A unsigned), low 16 bits
mula:   ld hl,0
        ld b,8
.l:     add hl,hl
        rla
        jr nc,.n
        add hl,de
.n:     djnz .l
        ret

; s16: HL = 16 * sin(A) (corners 2032 units from the middle)
s16:    ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld l,a
        rla
        sbc a,a
        ld h,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ret

; tsort: swap the corners at IX and IX+4 if the first is further right
tsort:  ld l,(ix+0)
        ld h,(ix+1)
        ld e,(ix+4)
        ld d,(ix+5)
        or a
        sbc hl,de
        ret m
        ret z
        ld b,4
.s:     ld a,(ix+0)
        ld c,(ix+4)
        ld (ix+4),a
        ld (ix+0),c
        inc ix
        djnz .s
        ret
