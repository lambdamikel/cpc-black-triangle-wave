; ------------------------------------------------------------------ hud.asm
; Instruments: char rows 18-24 in mode 1 (row 17 stays blank: the mode and
; palette switch happens there).  Text uses the CPC ROM font copied at start.
;
;   SCORE            (radar)            SECTOR
;   000000                                01
;   HIGH                               TARGETS
;   005000                                06
;   SHIPS 3

RADX    equ 128             ; radar centre (mode 1 pixels, lines)
RADY    equ 172
RADR    equ 26

tpen16: db 16               ; pen*16 (offset into M1NIB)

; printat: string HL (0 terminated) at column B (0-31), row C, pen A, both pages
printat:
        add a,a
        add a,a
        add a,a
        add a,a
        ld (tpen16),a
.ch:    ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        push bc
        call putch
        pop bc
        pop hl
        inc b
        jr .ch

; putch: char A at column B, row C, both pages, pen from tpen16
putch:  sub 32
        ld de,FONT1
        cp 56
        jr c,.f
        sub 56
        ld de,FONT2
.f:     ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de
        push hl
        pop ix
        ld l,c
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,b
        add a,a
        add a,l
        ld e,a
        ld a,h
        or #C0
        ld d,a                  ; DE = screen address, page #C000
        ld b,8
.l:     ld a,(ix+0)
        inc ix
        ld c,a
        rrca
        rrca
        rrca
        rrca
        and 15
        ld hl,tpen16
        add a,(hl)
        add a,lo(M1NIB)
        ld l,a
        ld h,hi(M1NIB)
        ld a,(hl)
        ld (de),a
        res 6,d
        ld (de),a
        set 6,d
        inc e
        ld a,c
        and 15
        ld hl,tpen16
        add a,(hl)
        add a,lo(M1NIB)
        ld l,a
        ld h,hi(M1NIB)
        ld a,(hl)
        ld (de),a
        res 6,d
        ld (de),a
        set 6,d
        dec e
        ld a,d
        add a,8
        ld d,a
        djnz .l
        ret

; putdig: digit A (0-9) at column B, row C, pen in tpen16
putdig: add a,'0'
        jp putch

; putbcd: BCD byte A as two digits at column B, row C (B += 2)
putbcd: push af
        rrca
        rrca
        rrca
        rrca
        and 15
        push bc
        call putdig
        pop bc
        inc b
        pop af
        and 15
        push bc
        call putdig
        pop bc
        inc b
        ret

; putbin: A (0-99) as two digits at column B, row C
putbin: ld e,0
.t:     cp 10
        jr c,.u
        sub 10
        inc e
        jr .t
.u:     push af
        ld a,e
        push bc
        call putdig
        pop bc
        inc b
        pop af
        jp putdig

; hud_init: static parts of the instruments (both pages)
hud_init:
        ld hl,HUDTXT
        call ptexts
        ld b,0                  ; dotted radar ring
.ring:  push bc
        ld a,b
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld e,RADR
        call smul               ; 2 * sin * 26
        ld a,h                  ; >> 8 -> +-26
        add a,RADX
        ld d,a
        pop bc
        push bc
        ld a,b
        add a,64
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        push de
        ld e,RADR
        call smul
        pop de
        ld a,RADY
        sub h
        ld e,a
        ld a,1
        call plot2
        pop bc
        ld a,b
        add a,8
        ld b,a
        jr nz,.ring
        ld de,RADX*256+RADY     ; the player
        ld a,2
        call plot2
        ld de,RADX*256+RADY-RADR-1
        ld a,2
        call plot2
        ld a,#FF
        ld (hudchg),a
        ret

HUDTXT: db 1,18,1,"SCORE",0
        db 1,21,1,"HIGH",0
        db 1,24,1,"SHIPS",0
        db 24,18,1,"SECTOR",0
        db 23,24,1,"SHIELD",0
        db #FF

; hud_labels: the label that depends on the state
hud_labels:
        ld hl,txt_targets
        ld a,(gstate)
        cp GS_TRANSIT
        jr nz,.t
        ld hl,txt_bonus
.t:     cp GS_GATE
        jr nz,.t2
        ld hl,txt_gate
.t2:    ld bc,#1815
        ld a,1
        jp printat
txt_targets: db "TARGETS",0
txt_bonus:   db "BONUS  ",0
txt_gate:    db "GATE   ",0
txt_open:    db "OPEN",0

; hud_clear: blank instrument rows 17-24 on both pages, forget the radar dots
hud_clear:
        xor a
        ld (RDOTA),a
        ld (RDOTB),a
        ld c,136
.l:     ld l,c
        ld h,hi(LINELO)
        ld e,(hl)
        inc h
        ld d,(hl)
        ld h,d
        ld l,e
        ld b,64
.b:     ld (hl),0
        res 6,h
        ld (hl),0
        set 6,h
        inc l
        djnz .b
        inc c
        ld a,c
        cp 200
        jr nz,.l
        ret

; hud_title: the attract screen's text
hud_title:
        ld hl,TITLETXT
        call ptexts
        ld a,48
        ld (tpen16),a
        ld bc,#1316
        ld a,(hiscore+2)
        call putbcd
        ld a,(hiscore+1)
        call putbcd
        ld a,(hiscore)
        call putbcd
hud_tlevel:                     ; the difficulty
        ld a,(tlevel)
        ld l,a
        add a,a
        add a,a
        add a,a
        add a,l                 ; * 9
        ld e,a
        ld d,0
        ld hl,TLNAMES
        add hl,de
        ld bc,#0F17
        ld a,3
        jp printat
TLNAMES: db "BEGINNER",0," NORMAL ",0,"  HARD  ",0
COPYG:  db #3C,#42,#99,#A1,#A1,#99,#42,#3C   ; the copyright sign (char 127)
TITLETXT:
        db 6,18,2,"BLACK TRIANGLE WAVE",0
        db 2,19,3,127," 2026 CLAUDE & LAMBDAMIKEL",0
        db 6,21,1,"PRESS FIRE TO START",0
        db 8,22,1,"HIGH SCORE",0
        db 7,23,1,"LEVEL  <        >",0
        db 2,24,1,"JOYSTICK OR CURSORS + SPACE",0
        db #FF

; hud_over: game over panel
hud_over:
        call hud_clear
        ld hl,OVERTXT
        call ptexts
        ld a,32
        ld (tpen16),a
        ld bc,#1015
        ld a,(score+2)
        call putbcd
        ld a,(score+1)
        call putbcd
        ld a,(score)
        call putbcd
        ld a,48
        ld (tpen16),a
        ld bc,#1017
        ld a,(hiscore+2)
        call putbcd
        ld a,(hiscore+1)
        call putbcd
        ld a,(hiscore)
        jp putbcd
OVERTXT:
        db 11,18,3,"GAME OVER",0
        db 9,21,1,"SCORE",0
        db 9,23,1,"HIGH",0
        db #FF

; ptexts: list of (column, row, pen, text, 0) ... #FF
ptexts: ld a,(hl)
        cp #FF
        ret z
        ld b,a
        inc hl
        ld c,(hl)
        inc hl
        ld a,(hl)
        inc hl
        call printat
        inc hl
        jr ptexts

; plot2: pixel (D = x, E = line) in pen A on both pages (mode 1)
plot2:  ld (.pen+1),a
        ld l,e
        ld h,hi(LINELO)
        ld a,d
        srl a
        srl a
        add a,(hl)
        ld c,a
        inc h
        ld b,(hl)               ; BC = page #C000 address
        ld a,d
        and 3
        ld l,a
        ld a,#88                ; pixel 0: bits 7 and 3
.s:     dec l
        jp m,.p
        rrca
        jr .s
.p:     ld e,a                  ; E = both bits of the pixel
        cpl
        ld d,a                  ; D = keep mask
        ld l,0
.pen:   ld a,0
        rra
        jr nc,.b0
        ld a,e
        and #F0
        ld l,a
.b0:    ld a,(.pen+1)
        and 2
        jr z,.b1
        ld a,e
        and #0F
        or l
        ld l,a
.b1:    ld a,(bc)
        and d
        or l
        ld (bc),a
        res 6,b
        ld a,(bc)
        and d
        or l
        ld (bc),a
        ret

; ---------------------------------------------------------------- per frame
hud_frame:
        ld a,(gstate)
        cp GS_TITLE
        ret z
        cp GS_OVER
        ret z
        ld a,(hudchg)
        or a
        jp z,radar
        ld b,a
        xor a
        ld (hudchg),a
        bit 0,b
        jr z,.n0
        push bc
        ld a,32                 ; score, pen 2
        ld (tpen16),a
        ld bc,#0113
        ld a,(score+2)
        call putbcd
        ld a,(score+1)
        call putbcd
        ld a,(score)
        call putbcd
        ld a,48                 ; high score, pen 3
        ld (tpen16),a
        ld bc,#0116
        ld a,(hiscore+2)
        call putbcd
        ld a,(hiscore+1)
        call putbcd
        ld a,(hiscore)
        call putbcd
        pop bc
.n0:    bit 1,b
        jr z,.n1
        push bc
        ld a,32
        ld (tpen16),a
        ld bc,#0718
        ld a,(ships)
        call putdig
        pop bc
.n1:    bit 3,b             ; the shield: yellow, red when low
        jr z,.n3
        push bc
        ld a,(shield)
        cp 10
        ld c,32
        jr nc,.sc
        ld c,48
.sc:    ld a,c
        ld (tpen16),a
        ld a,(shield)
        ld bc,#1E18
        call putbin
        pop bc
.n3:    bit 2,b
        jp z,radar
        ld a,32
        ld (tpen16),a
        ld bc,#1B13
        ld a,(sector)
        call putbin
        ld a,48
        ld (tpen16),a
        ld a,(gstate)
        cp GS_TRANSIT
        jr z,.bon
        cp GS_GATE
        jr z,.gate
        ld a,(kills)
        ld b,a
        ld a,(quota)
        sub b
        jr nc,.q
        xor a
.q:     ld bc,#1B16
        call putbin
        ld hl,txt_bonus+5       ; two spaces: the field held 4 digits in the tunnel
        ld bc,#1D16
        ld a,3
        call printat
        jp radar
.gate:  ld hl,txt_open
        ld bc,#1B16
        ld a,3
        call printat
        jp radar
.bon:   ld bc,#1B16
        ld a,(bonus+1)
        call putbcd
        ld a,(bonus)
        call putbcd
        jp radar

; ---------------------------------------------------------------- radar
; dots for drones (red) and bolts (yellow) relative to the heading; each page
; remembers the bytes it changed and restores them first
RDOTA:  ds 1+8*6
RDOTB:  ds 1+8*6
rdp:    dw 0
rdx8:   db 0
rdy8:   db 0
rpen:   db 0

radar:  ld hl,RDOTA
        ld a,(drawpage)
        cp #C0
        jr z,.p
        ld hl,RDOTB
.p:     ld (rdp),hl
        ld a,(hl)               ; restore (newest first)
        or a
        jr z,.e
        ld b,a
        ld e,a
        ld d,0
        ld a,b
        add a,a
        add a,b
        add a,a                 ; 6 * n
        ld e,a
        add hl,de               ; last byte of the last dot
.r:     ld a,(hl)               ; old byte 2
        dec hl
        ld d,(hl)
        dec hl
        ld e,(hl)
        dec hl
        ld (de),a
        ld a,(hl)               ; old byte 1
        dec hl
        ld d,(hl)
        dec hl
        ld e,(hl)
        dec hl
        ld (de),a
        djnz .r
.e:     ld hl,(rdp)
        ld (hl),0
        ld a,(gstate)
        cp GS_GATE
        jr nz,.ng
        ld a,1                  ; the gate
        ld (rpen),a
        ld ix,GATEOBJ
        call rdot
.ng:    ld ix,OBJS
        ld b,NOBJ
.o:     push bc
        ld a,(ix+O_TYPE)
        ld c,3
        cp T_DRONE
        jr z,.d
        ld c,2
        cp T_BOLT
        jr z,.d
        cp T_MINE               ; tunnel mines: red like bolts
        jr z,.d
        cp T_SEEK
        jr nz,.n
        ld a,(frames)           ; the seeker blinks
        rrca
        rrca
        and 1
        add a,2
        ld c,a
.d:     ld a,c
        ld (rpen),a
        call rdot
.n:     pop bc
        ld de,OSIZE
        add ix,de
        djnz .o
        ret

; rdot: object IX as a dot in pen (rpen)
rdot:   ld l,(ix+O_X+1)
        ld h,(ix+O_X+2)
        ld de,(px)
        or a
        sbc hl,de
        call .r8
        ret c
        ld (rdx8),a
        ld l,(ix+O_Y+1)
        ld h,(ix+O_Y+2)
        ld de,(py)
        or a
        sbc hl,de
        call .r8
        ret c
        ld (rdy8),a
        ld a,(sinv)             ; heading north (always in the tunnel):
        or a                    ; no rotation, rx = dx/4, rz = dy/4
        jr nz,.rot
        ld a,(rdx8)
        sra a
        sra a
        ld (.rx+1),a
        ld a,(rdy8)
        sra a
        sra a
        jr .rz
.rot:   ld a,(cosv)             ; rx = (dx*C - dy*S) >> 9
        ld e,a
        ld a,(rdx8)
        call mul8ss
        push hl
        ld a,(sinv)
        ld e,a
        ld a,(rdy8)
        call mul8ss
        pop de
        ex de,hl
        or a
        sbc hl,de
        call .px
        ret c
        ld (.rx+1),a
        ld a,(sinv)             ; rz = (dx*S + dy*C) >> 9
        ld e,a
        ld a,(rdx8)
        call mul8ss
        push hl
        ld a,(cosv)
        ld e,a
        ld a,(rdy8)
        call mul8ss
        pop de
        add hl,de
        call .px
        ret c
.rz:    ld c,a                  ; |rx| + |rz| <= 36
        bit 7,a
        jr z,.a1
        neg
.a1:    ld b,a
.rx:    ld a,0
        bit 7,a
        jr z,.a2
        neg
.a2:    add a,b
        cp 37
        ret nc
        ld a,RADY
        sub c
        ld e,a
        ld a,(.rx+1)
        add a,RADX
        and #FE
        ld d,a
        ; 2 x 2 pixels at (D, E) on the drawn page, saving the bytes
        ld l,e
        ld h,hi(LINELO)
        ld a,d
        srl a
        srl a
        add a,(hl)
        ld c,a
        inc h
        ld a,(pmask)
        and (hl)
        ld b,a                  ; BC = byte on the drawn page
        ld a,d
        and 2
        ld a,#CC                ; pixels 0-1
        jr z,.m
        ld a,#33                ; pixels 2-3
.m:     ld e,a
        ld a,(rpen)
        ld d,0
        rra
        jr nc,.q0
        ld a,e
        and #F0
        ld d,a
        ld a,(rpen)
        rra
.q0:    rra
        jr nc,.q1
        ld a,e
        and #0F
        or d
        ld d,a
.q1:    ld hl,(rdp)             ; append to the page's list
        ld a,(hl)
        cp 8
        ret nc
        inc (hl)
        ld l,a
        add a,a
        add a,l
        add a,a
        inc a
        ld l,a
        ld a,0
        ld h,a
        push de
        ld de,(rdp)
        add hl,de
        pop de
        call .w                 ; line 1
        ld a,b                  ; next line (same char row: never at a row's end here)
        add a,8
        ld b,a
        and #38
        jr nz,.w
        ld a,c
        add a,64
        ld c,a
        ld a,b
        adc a,#C0
        ld b,a
.w:     ld (hl),c               ; save address and byte, then draw
        inc hl
        ld (hl),b
        inc hl
        ld a,(bc)
        ld (hl),a
        inc hl
        ld a,e
        cpl
        push hl
        ld l,a
        ld a,(bc)
        and l
        or d
        ld (bc),a
        pop hl
        ret
.r8:    ld a,h                  ; A = HL >> 6, carry if |HL| >= 8192
        bit 7,a
        jr z,.r1
        cpl
.r1:    cp #20
        ccf
        ret c
        add hl,hl
        add hl,hl
        ld a,h
        or a
        ret
.px:    ld a,h                  ; HL / 512 to -64..63 (in reach), carry if far
        sra a
        ld l,a
        cp 32
        jr c,.ok
        cp -32
        ret c
.ok:    ld a,l
        or a
        ret

; mul8ss: HL = A * E (both signed, |A|,|E| <= 128)
mul8ss: ld d,a
        xor e
        ld (.s+1),a
        ld a,d
        or a
        jp p,.a
        neg
.a:     ld d,a
        ld a,e
        or a
        jp p,.b
        neg
.b:     ld e,a
        ld a,d
        call mul8u
.s:     ld a,0
        or a
        ret p
        jp neghl
