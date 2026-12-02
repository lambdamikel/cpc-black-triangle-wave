; ------------------------------------------------------------------ render.asm
;
; The view is 64 byte columns x 136 lines (mode 0, 128 x 136 pixels).
; Every spire is a vertical bar: nearer spires are taller above AND deeper
; below the horizon than farther ones, so in each byte column only the
; nearest spire is visible, as one span [top,bot) of one style.  A frame is
; therefore described by 64 x (top, bot, style); each page remembers what it
; shows, and only the lines that differ are written (plus the areas sprites
; dirtied).
;
; style byte: 0 = background (sky/ground gradient)
;             1-15 = both pixels in that ink
;             #80+ink = left pixel ink, right pixel background
;             #C0+ink = right pixel ink, left pixel background
;
; Depth: z is normalised to z' = 128..255 with a shift k: z = z' << (k-1)
; (k=0 for z = 64..127), idx = k*128 + z'-128 (0..1023) indexes the
; projection tables, key = idx >> 2 orders depths in one byte.

ZFAR    equ 7680
RSCAN   equ 7                   ; cells scanned each way (= RCELL in mktables.py)

sinv:   db 0
cosv:   db 0
dZi:    dw 0                ; camera z step per cell east  (= 8*sin)
dXi:    dw 0                ; camera x step per cell east  (= 8*cos)
ox:     dw 0
oy:     dw 0
z0:     dw 0
x0:     dw 0
basez:  ds 14               ; per variant (word index): 1-4 jittered, 5 gate post, 6 centred
basex:  ds 14
cvar:   db 0
TZI:    ds 36               ; (9-b)*dZi for b = 1..17
TXI:    ds 36
rz:     dw 0
rx:     dw 0
pcx:    db 0
pcy:    db 0
rowy:   db 0
rowcnt: db 0
npyl:   db 0
cz:     dw 0
cx:     dw 0

; ---------------------------------------------------------------- frame
; prep: the new frame's column state (no screen access: runs while the
; previous frame is still waiting for its flip)
prep:   call setup_view
        call clear_new
        call scan
        call zfill
        jp oview

; ---------------------------------------------------------------- view setup
setup_view:
        ld a,(pang+1)
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld (sinv),a
        ld a,l
        add a,64
        ld l,a
        ld a,(hl)
        ld (cosv),a
        ld a,(sinv)
        call x8s
        ld (dZi),hl
        ld a,(cosv)
        call x8s
        ld (dXi),hl
        ; offset from the player to the centre of his cell
        ld hl,(px)
        ld a,h
        and 3
        ld h,a
        ex de,hl
        ld hl,512
        or a
        sbc hl,de
        ld (ox),hl
        ld hl,(py)
        ld a,h
        and 3
        ld h,a
        ex de,hl
        ld hl,512
        or a
        sbc hl,de
        ld (oy),hl
        ; z0 = ox*S + oy*C, x0 = ox*C - oy*S  (all >> 7)
        ld hl,(ox)
        ld a,(sinv)
        call mul16s8
        push hl
        ld hl,(oy)
        ld a,(cosv)
        call mul16s8
        pop de
        add hl,de
        ld (z0),hl
        ld hl,(oy)
        ld a,(sinv)
        call mul16s8
        push hl
        ld hl,(ox)
        ld a,(cosv)
        call mul16s8
        pop de
        or a
        sbc hl,de
        ld (x0),hl
        ; jitter: A = J(S+C)/128, B = J(S-C)/128
        ld a,(pang+1)
        ld l,a
        ld h,hi(JALO)
        ld e,(hl)
        inc h
        ld d,(hl)               ; DE = A
        inc h
        ld c,(hl)
        inc h
        ld b,(hl)               ; BC = B
        ; v1 (+J,+J): z+A, x-B   v2 (+J,-J): z+B, x+A
        ; v3 (-J,+J): z-B, x-A   v4 (-J,-J): z-A, x+B
        ld hl,(z0)
        add hl,de
        ld (basez+2),hl
        ld hl,(z0)
        add hl,bc
        ld (basez+4),hl
        ld hl,(z0)
        or a
        sbc hl,bc
        ld (basez+6),hl
        ld hl,(z0)
        or a
        sbc hl,de
        ld (basez+8),hl
        ld hl,(x0)
        or a
        sbc hl,bc
        ld (basex+2),hl
        ld hl,(x0)
        add hl,de
        ld (basex+4),hl
        ld hl,(x0)
        or a
        sbc hl,de
        ld (basex+6),hl
        ld hl,(x0)
        add hl,bc
        ld (basex+8),hl
        ld hl,(z0)
        ld (basez+10),hl
        ld (basez+12),hl
        ld hl,(x0)
        ld (basex+10),hl
        ld (basex+12),hl
        ; TZI[b] = (9-b)*dZi, TXI[b] = (9-b)*dXi, b = 1..17
        ld hl,TZI+2
        ld bc,(dZi)
        call .tab
        ld hl,TXI+2
        ld bc,(dXi)
        call .tab
        ; player cell
        ld a,(px+1)
        rrca
        rrca
        and 63
        ld (pcx),a
        ld a,(py+1)
        rrca
        rrca
        and 63
        ld (pcy),a
        ret
.tab:   push hl                 ; (HL) = 8*BC, 7*BC, ... -8*BC
        ld h,b
        ld l,c
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        pop hl
        ld a,17
.tl:    ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ex de,hl
        or a
        sbc hl,bc
        ex de,hl
        dec a
        jr nz,.tl
        ret

; x8s: HL = 8 * A (A signed)
x8s:    ld l,a
        add a,a
        sbc a,a
        ld h,a
        add hl,hl
        add hl,hl
        add hl,hl
        ret

; ---------------------------------------------------------------- new state
clear_new:
        ld hl,NEWP
        ld a,HOR
        ld b,16
.a:     repeat 8                ; NTOP, NBOT = horizon (empty span)
        ld (hl),a
        inc l
        rend
        djnz .a
        xor a
        ld b,8
.c:     repeat 8                ; NSTY = background
        ld (hl),a
        inc l
        rend
        djnz .c
        dec a
        ld b,8
.d:     repeat 8                ; ZCOL = nothing
        ld (hl),a
        inc l
        rend
        djnz .d
        ret

; ---------------------------------------------------------------- map scan
; rows j = -8..8 (north) around the player's cell; per row only the cells
; i (east) that can be in view (SCANROWS, 32 heading buckets x 17 rows).
; camera position of cell (i,j) = base[v] + j*(dZj,dXj) + i*(dZi,dXi)
; with dZj = dXi, dXj = -dZi
srow:   dw 0
rowofs: db 0

scan:   xor a
        ld (npyl),a
        ld a,(pang+1)           ; bucket = round(angle / 8)
        add a,4
        rrca
        rrca
        rrca
        and 31
        ld e,a                  ; bucket * SCANSTRIDE
        ld a,SCANSTRIDE
        call mul8u
        ld de,SCANROWS
        add hl,de
        ld (srow),hl
        ld hl,(dXi)             ; rz = -RSCAN*dZj
        call xrscan
        call neghl
        ld (rz),hl
        ld hl,(dZi)             ; rx = -RSCAN*dXj = RSCAN*dZi
        call xrscan
        ld (rx),hl
        ld a,(pcy)
        sub RSCAN
        and 63
        ld (rowy),a
        ld a,2*RSCAN+1
        ld (rowcnt),a
.row:   ld hl,(srow)
        ld c,(hl)               ; imin
        inc hl
        ld a,(hl)               ; imax
        inc hl
        ld (srow),hl
        sub c
        jp m,.nrow              ; empty row
        inc a
        ld b,a                  ; cells in this row
        ld a,c                  ; TZI/TXI byte offset so that index b (n..1) gives i = imax+1-b
        add a,b
        add a,a
        neg
        add a,18
        ld (rowofs),a
        ld a,(rowy)
        add a,a
        ld l,a
        ld h,hi(MAPROWS)
        ld e,(hl)
        inc l
        ld d,(hl)
        ld a,(pcx)
        add a,c
        and 63
        ld l,a
        ld h,0
        add hl,de
.cell:  ld a,(hl)
        inc hl
        or a
        jr nz,.found
.cn:    djnz .cell
.nrow:  ld hl,(rz)              ; next row north
        ld de,(dXi)
        add hl,de
        ld (rz),hl
        ld hl,(rx)
        ld de,(dZi)
        or a
        sbc hl,de
        ld (rx),hl
        ld a,(rowy)
        inc a
        and 63
        ld (rowy),a
        ld a,(rowcnt)
        dec a
        ld (rowcnt),a
        jp nz,.row
        ret
.found: push hl
        push bc
        call cand
        pop bc
        pop hl
        jr .cn

; xrscan: HL = HL * RSCAN (7 or 8)
xrscan: ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,hl
        if RSCAN == 7
        or a
        sbc hl,de
        endif
        ret

pidx:   dw 0
zq:     db 0
rcp:    db 0
xsg:    db 0
xhi:    db 0
phw:    db 0
pl0:    dw 0
pr0:    dw 0
pshade: db 0

; cand: A = map byte (variant 1-4), B = index of the cell in its row (n..1)
cand:   and 7
        ld (cvar),a
        add a,a
        ld (.v2+1),a
        ld e,a
        ld d,0
        ld hl,basez             ; z = basez[v] + rz + TZI[i]
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(rz)
        add hl,de
        ex de,hl
        ld a,(rowofs)
        add a,b
        add a,b
        ld (.t2+1),a
        ld c,a
        ld b,0
        ld hl,TZI
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        add hl,de               ; HL = z
        bit 7,h
        ret nz                  ; behind
        ld de,ZNEAR
        or a
        sbc hl,de
        ret c                   ; too close
        ld de,ZFAR-ZNEAR
        sbc hl,de
        ret nc                  ; too far
        ld de,ZFAR
        add hl,de
        ld (cz),hl
.v2:    ld de,0                 ; x = basex[v] + rx + TXI[i]
        ld hl,basex
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(rx)
        add hl,de
        ex de,hl
.t2:    ld bc,0
        ld hl,TXI
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        add hl,de
        ld (cx),hl
        bit 7,h                 ; outside the view if |x| >= z + half width
        call nz,neghl
        ld de,(cz)
        or a
        sbc hl,de
        ld de,PYL_W
        sbc hl,de
        bit 7,h
        ret z
        ; fall into proj

; ---------------------------------------------------------------- projection
; in: cz (64..ZFAR), cx (signed). Adds a spire to PYLS if visible.
proj:   ld hl,(cz)
        ld de,(cx)
        ld a,h
        or a
        jr nz,.big
        ld a,l
        cp 128
        jr nc,.k1
        add a,a                 ; z = 64..127: z' = 2z, x' = 2x, k = 0
        ld l,a
        sla e
        rl d
        ld b,0
        jr .nd
.k1:    ld b,1
        jr .nd
.big:   ld b,1
.sh:    srl h
        rr l
        sra d
        rr e
        inc b
        ld a,h
        or a
        jr nz,.sh
.nd:    ld a,b                  ; idx = k*128 + z'-128
        rrca
        and #80
        ld c,a
        ld a,l
        and #7F
        ld (zq),a
        or c
        ld (pidx),a
        ld a,b
        srl a
        ld (pidx+1),a
        ld a,(zq)
        ld l,a
        ld h,hi(T_REC)
        ld a,(hl)
        ld (rcp),a
        ld a,d
        ld (xsg),a
        bit 7,d
        jr z,.xp
        xor a
        sub e
        ld e,a
        sbc a,a
        sub d
        ld d,a
.xp:    ld a,d
        cp 4
        ret nc                  ; far outside the view
        ld (xhi),a
        ld a,(rcp)
        ld b,e
        ld e,a
        ld a,b
        call mul8u              ; HL = x'lo * R
        ld l,h
        ld h,0
        ld a,(xhi)
        or a
        jr z,.o
        ld b,a
        ld a,(rcp)
        ld e,a
        ld d,0
.ol:    add hl,de
        djnz .ol
.o:     ld a,(xsg)
        or a
        call m,neghl
        ld de,64
        add hl,de               ; HL = screen x of the centre (pixels)
        ld a,(pidx+1)
        add a,hi(T_HW)
        ld d,a
        ld a,(pidx)
        ld e,a
        ld a,(de)
        ld (phw),a
        ld c,a
        ld b,0
        push hl
        or a
        sbc hl,bc
        ld (pl0),hl
        pop hl
        add hl,bc
        ld (pr0),hl
        bit 7,h                 ; right edge <= 0: not visible
        ret nz
        ld a,h
        or l
        ret z
        ld hl,(pl0)             ; left edge >= 128: not visible
        bit 7,h
        jr nz,.lok
        ld a,h
        or a
        ret nz
        ld a,l
        cp 128
        ret nc
.lok:   ld a,(npyl)
        cp 32
        ret nc
        ld e,a
        inc a
        ld (npyl),a
        ld a,e
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,hi(PYLS)
        ld a,(pidx)             ; key = idx >> 2
        rrca
        rrca
        and #3F
        ld c,a
        ld a,(pidx+1)
        rrca
        rrca
        and #C0
        or c
        ld (de),a
        inc e
        ld hl,(pl0)             ; L
        bit 7,h
        jr z,.l1
        ld hl,0
.l1:    ld a,l
        ld (de),a
        inc e
        ld hl,(pr0)             ; R
        ld a,h
        or a
        jr nz,.r128
        ld a,l
        cp 129
        jr c,.r1
.r128:  ld a,128
.r1:    ld (de),a
        inc e
        ld a,(pidx+1)           ; top, bottom, shade
        add a,hi(T_TOP)
        ld h,a
        ld a,(pidx)
        ld l,a
        ld a,(hl)
        ld (de),a
        inc e
        ld a,h
        add a,4
        ld h,a
        ld a,(hl)
        ld (de),a
        inc e
        push de                 ; shade band from the depth index
        ld hl,(pidx)
        ld de,SHADE1_IDX
        or a
        sbc hl,de
        ld a,0
        jr c,.shd
        ld hl,(pidx)
        ld de,SHADE2_IDX
        or a
        sbc hl,de
        ld a,1
        jr c,.shd
        inc a
.shd:   ld c,a
        ld a,(cvar)             ; gate posts: their own inks
        cp 5
        jr z,.gp
        ld a,c
        jr .sh2
.gp:    ld a,3
.sh2:   pop de
        ld (de),a
        inc e
        ld (pshade),a
        ld a,(phw)              ; face boundary: L0 + hw*9/8
        ld c,a
        srl a
        srl a
        srl a
        add a,c
        ld c,a
        ld b,0
        ld hl,(pl0)
        add hl,bc
        bit 7,h
        jr z,.b1
        xor a
        jr .b3
.b1:    ld a,h
        or a
        jr nz,.b2
        ld a,l
        cp 129
        jr c,.b3
.b2:    ld a,128
.b3:    ld (de),a
        inc e
        ld c,#FF                ; highlight column
        ld a,(pshade)
        or a
        jr nz,.h9
        ld a,(phw)
        cp 4
        jr c,.h9
        ld hl,(pl0)
        bit 7,h
        jr nz,.h9
        inc hl
        srl h
        rr l
        ld c,l
.h9:    ld a,c
        ld (de),a
        ret

; ---------------------------------------------------------------- z-buffer
zk:     db 0
zL:     db 0
zR:     db 0
zT:     db 0
zB:     db 0
zS:     db 0
zP:     db 0
zH:     db 0
inkh:   db 0
inkl:   db 0
inkd:   db 0
zc0:    db 0
zc1:    db 0

SHADEINKS: db 8,9,10, 9,9,10, 11,11,12, 15,14,13

zm0:    db 0
zm1:    db 0

zfill:  ld a,(npyl)
        or a
        ret z
        ld b,a
        ld hl,PYLS
.p:     push bc
        push hl
        ld de,zk
        ld bc,8
        ldir
        ld a,(zS)
        ld c,a
        add a,a
        add a,c
        ld e,a
        ld d,0
        ld hl,SHADEINKS
        add hl,de
        ld de,inkh
        ldi
        ldi
        ldi
        ld a,(zL)               ; columns c0..c1, interior zm0..zm1
        srl a
        ld (zc0),a
        ld (zm0),a
        ld a,(zR)
        dec a
        srl a
        ld (zc1),a
        ld (zm1),a
        ld a,(zL)               ; half column on the left?
        rra
        jr nc,.e1
        ld a,(zc0)
        call zslow
        ld hl,zm0
        inc (hl)
.e1:    ld a,(zR)               ; ... on the right (unless that was the same column)
        rra
        jr nc,.e2
        ld hl,zm1
        dec (hl)
        ld a,(zc1)
        ld hl,zc0
        cp (hl)
        jr nz,.e1b
        ld a,(zL)
        rra
        jr c,.e2
        ld a,(zc1)
.e1b:   call zslow
.e2:    ld a,(zm1)              ; interior: runs of one ink
        ld hl,zm0
        sub (hl)
        jp m,.pe
        ld a,(zk)
        ld d,a
        ld a,(zT)
        ld b,a
        ld a,(zB)
        ld c,a
        ld a,(zH)               ; highlight column first
        ld hl,zm0
        cp (hl)
        jr c,.nh
        ld hl,zm1
        cp (hl)
        jr z,.hh
        jr nc,.nh
.hh:    ld l,a
        inc a
        ld h,a
        ld a,(inkh)
        ld e,a
        call zrun
.nh:    ld a,(zP)               ; lit: zm0 .. min(zm1+1, P/2)
        srl a
        ld (.pc+1),a
        ld h,a
        ld a,(zm1)
        inc a
        cp h
        jr nc,.l1
        ld h,a
.l1:    ld a,(zm0)
        ld l,a
        ld a,(inkl)
        ld e,a
        call zrun
.pc:    ld a,0                  ; dark: max(zm0, P/2) .. zm1+1
        ld l,a
        ld a,(zm0)
        cp l
        jr c,.d1
        ld l,a
.d1:    ld a,(zm1)
        inc a
        ld h,a
        ld a,(inkd)
        ld e,a
        call zrun
.pe:    pop hl
        ld a,l
        add a,8
        ld l,a
        pop bc
        dec b
        jp nz,.p
        ret

; zrun: columns [L, H) with style E, key D, top B, bottom C
zrun:   ld a,l
        cp h
        ret nc
        ld a,h
        add a,#C0               ; (end column 64 wraps to 0)
        ld (.e+1),a
        ld a,l
        or #C0
        ld l,a
        ld h,hi(NEWP)
.l:     ld a,d                  ; nearer than what the column has?
        cp (hl)
        jr nc,.bh
        ld (hl),d               ; ZCOL
        res 6,l
        ld (hl),e               ; NSTY
        res 7,l
        ld (hl),b               ; NTOP
        set 6,l
        ld (hl),c               ; NBOT
        set 7,l
.n:     inc l
        ld a,l
.e:     cp 0
        jr nz,.l
        ret
.bh:    res 6,l                 ; behind: a half column in front becomes whole
        ld a,(hl)
        bit 7,a
        jr z,.bn
        and #0F
        ld (hl),a
.bn:    set 6,l
        jr .n

; zslow: one edge column A of the spire in zk.. (half pixels, any ink)
zslow:  ld c,a
        ld a,(zH)               ; ink of this column
        cp c
        jr nz,.c2
        ld a,(inkh)
        jr .c4
.c2:    ld a,c
        add a,a
        inc a
        ld hl,zP
        cp (hl)
        jr nc,.dk
        ld a,(inkl)
        jr .c4
.dk:    ld a,(inkd)
.c4:    ld e,a
        cp 13                   ; (gate inks: no half columns, MIXTAB has 8-12)
        jr nc,.c6
        ld a,(zc0)              ; half columns at odd edges
        cp c
        jr nz,.c5
        ld a,(zL)
        rra
        jr nc,.c5
        ld a,e
        or #C0
        ld e,a
        jr .c6
.c5:    ld a,(zc1)
        cp c
        jr nz,.c6
        ld a,(zR)
        rra
        jr nc,.c6
        set 7,e
.c6:    ld h,hi(NEWP)
        ld a,c
        or #C0
        ld l,a
        ld a,(zk)
        cp (hl)
        jr nc,.behind
        ld d,(hl)
        ld (hl),a
        inc d
        jr z,.free
        ld a,e
        and #0F
        ld e,a
.free:  ld l,c
        ld a,(zT)
        ld (hl),a
        set 6,l
        ld a,(zB)
        ld (hl),a
        res 6,l
        set 7,l
        ld (hl),e
        ret
.behind:
        ld l,c
        set 7,l
        ld a,(hl)
        bit 7,a
        ret z
        and #0F
        ld (hl),a
        ret

; ---------------------------------------------------------------- columns
col:    db 0
nt:     db 0
nb:     db 0
ns:     db 0
ot:     db 0
ob:     db 0
os:     db 0
dlo:    db 0
dhi:    db 0

runw:   db 1
rstyle: db 0

drawcols:
        ld c,0
.col:   ld a,(curbuf)
        ld e,a
        ld d,hi(NEWP)
.cl2:   ld l,c                  ; background in both frames? then only the dirty mark matters
        set 7,l
        ld h,d
        ld a,(hl)
        ld h,e
        or (hl)
        jr nz,.full
        set 6,l
        ld a,(hl)
        inc a
        jr nz,.slow
.nx:    inc c
        ld a,c
        cp 64
        jr nz,.cl2
        ret
.full:  res 7,l
        ld h,d
        ld a,(hl)
        ld h,e
        cp (hl)
        jr nz,.slow
        set 6,l
        ld a,(hl)
        ld h,d
        cp (hl)
        jr nz,.slow
        res 6,l
        set 7,l
        ld a,(hl)
        ld h,e
        cp (hl)
        jr nz,.slow
        set 6,l
        ld a,(hl)
        inc a
        jr z,.nx
.slow:  call colload
        ld a,1
        ld (runw),a
        ld a,(dlo)              ; a dirty column is drawn alone
        inc a
        jr nz,.go
.ext:   ld a,c                  ; join the next column if it makes the same change
        inc a
        cp 64
        jr z,.go
        ld l,a
        ld h,hi(NEWP)
        ld a,(nt)
        cp (hl)
        jr nz,.go
        set 6,l
        ld a,(nb)
        cp (hl)
        jr nz,.go
        res 6,l
        set 7,l
        ld a,(ns)
        cp (hl)
        jr nz,.go
        ld a,(curbuf)
        ld h,a
        res 7,l
        ld a,(ot)
        cp (hl)
        jr nz,.go
        set 6,l
        ld a,(ob)
        cp (hl)
        jr nz,.go
        res 6,l
        set 7,l
        ld a,(os)
        cp (hl)
        jr nz,.go
        set 6,l
        ld a,(hl)
        inc a
        jr nz,.go
        res 6,l                 ; joined: its new state becomes its old state
        ld a,(ns)
        ld (hl),a
        res 7,l
        ld a,(nt)
        ld (hl),a
        set 6,l
        ld a,(nb)
        ld (hl),a
        inc c
        ld a,(runw)
        inc a
        ld (runw),a
        jr .ext
.go:    push bc
        call runslow
        pop bc
        inc c
        ld a,c
        cp 64
        jp nz,.col
        ret

; colload: read column C's new and old state, store new as old, reset dirty
colload:
        ld a,c
        ld (col),a
        ld l,c
        ld h,hi(NEWP)
        ld a,(hl)
        ld (nt),a
        set 6,l
        ld a,(hl)
        ld (nb),a
        res 6,l
        set 7,l
        ld a,(hl)
        ld (ns),a
        ld a,(curbuf)
        ld h,a
        ld l,c
        ld a,(hl)
        ld (ot),a
        ld a,(nt)
        ld (hl),a
        set 6,l
        ld a,(hl)
        ld (ob),a
        ld a,(nb)
        ld (hl),a
        res 6,l
        set 7,l
        ld a,(hl)
        ld (os),a
        ld a,(ns)
        ld (hl),a
        set 6,l
        ld a,(hl)
        ld (dlo),a
        ld (hl),#FF
        inc h
        ld l,c
        ld a,(hl)
        ld (dhi),a
        ld (hl),0
        ret

; runslow: bring columns [col, col+runw) from (ot,ob,os) to (nt,nb,ns)
runslow:
        ld a,(os)
        ld e,a
        ld a,(ns)
        cp e
        jr nz,.diff
        or a
        jp z,.dirty
        ld a,(nt)               ; same style: move the top ...
        ld b,a
        ld a,(ot)
        ld c,a
        cp b
        jr z,.t9
        jr c,.t1
        ld a,(ns)               ; grew upwards: style over [nt,ot)
        call rfill
        jr .t9
.t1:    ld a,b                  ; shrank: background over [ot,nt)
        ld b,c
        ld c,a
        xor a
        call rfill
.t9:    ld a,(nb)               ; ... and the bottom
        ld c,a
        ld a,(ob)
        ld b,a
        cp c
        jr z,.dirty
        jr c,.b1
        ld a,b                  ; shrank: background over [nb,ob)
        ld b,c
        ld c,a
        xor a
        call rfill
        jr .dirty
.b1:    ld a,(ns)               ; grew downwards: style over [ob,nb)
        call rfill
        jr .dirty
.diff:  ld a,(os)
        or a
        jr z,.d5
        ld a,(ns)
        or a
        jr nz,.d2
        ld a,(ot)               ; spire gone: background over the old span
        ld b,a
        ld a,(ob)
        ld c,a
        xor a
        call rfill
        jr .dirty
.d2:    ld a,(ot)               ; old above the new top
        ld b,a
        ld a,(nt)
        ld c,a
        ld a,(ob)
        cp c
        jr nc,.d3
        ld c,a
.d3:    xor a
        call rfill
        ld a,(ob)               ; old below the new bottom
        ld c,a
        ld a,(nb)
        ld b,a
        ld a,(ot)
        cp b
        jr c,.d4
        ld b,a
.d4:    xor a
        call rfill
.d5:    ld a,(ns)
        or a
        jr z,.dirty
        ld a,(nt)
        ld b,a
        ld a,(nb)
        ld c,a
        ld a,(ns)
        call rfill
.dirty: ld a,(dlo)              ; lines dirtied by sprites (single columns only)
        ld b,a
        ld a,(dhi)
        cp b
        ret c
        ret z
        ld a,(ns)
        or a
        jr nz,.r1
        ld a,(dhi)
        ld c,a
        xor a
        jp fill
.r1:    ld a,(nt)
        ld c,a
        ld a,(dhi)
        cp c
        jr nc,.r2
        ld c,a
.r2:    ld a,(dlo)
        ld b,a
        xor a
        call fill
        ld a,(nt)
        ld b,a
        ld a,(dlo)
        cp b
        jr c,.r3
        ld b,a
.r3:    ld a,(nb)
        ld c,a
        ld a,(dhi)
        cp c
        jr nc,.r4
        ld c,a
.r4:    ld a,(ns)
        call fill
        ld a,(nb)
        ld b,a
        ld a,(dlo)
        cp b
        jr c,.r5
        ld b,a
.r5:    ld a,(dhi)
        ld c,a
        xor a
        jp fill

; rfill: lines [B,C) of the run [col, col+runw) with style A.
; Short bands and wide runs are written row by row, tall narrow ones column by column.
rfill:  ld e,a
        ld a,b
        cp c
        ret nc
        ld a,(runw)
        dec a
        jr nz,.wide
        ld a,e
        jp fill
.wide:  bit 7,e
        jr nz,.percol
        ld a,c
        sub b
        cp 9
        jr c,rect_rows
        ld a,(runw)
        cp 12
        jr nc,rect_rows
.percol:
        ld a,(col)
        ld (.c0+1),a
        ld a,(runw)
        ld d,a
.pc:    push bc
        push de
        ld a,e
        call fill
        pop de
        pop bc
        ld a,(col)
        inc a
        ld (col),a
        dec d
        jr nz,.pc
.c0:    ld a,0
        ld (col),a
        ret

; rect_rows: B = first line, C = end line, E = style (0 = background, else ink)
rect_rows:
        ld a,e
        ld (rstyle),a
        ld l,b
        ld h,hi(LINELO)
        ld a,(col)
        add a,(hl)
        ld d,a
        inc h
        ld a,(pmask)
        and (hl)
        ld h,a
        ld l,d
        ld a,c
        sub b
        ld c,a                  ; C = lines
        push hl
        ld a,(runw)
        add a,a
        ld e,a
        ld d,0
        ld hl,HFILL_END
        or a
        sbc hl,de
        ld (.cl+1),hl
        ld (.cl2+1),hl
        ld a,(rstyle)
        or a
        jr z,.bg
        ld l,a
        ld h,hi(M0BOTH)
        ld d,(hl)
        pop hl
        ld b,c
.l:     push hl
        ld a,d
.cl:    call 0
        pop hl
        ld a,h
        add a,8
        ld h,a
        and #38
        jr nz,.n
        ld a,l
        add a,64
        ld l,a
        ld a,h
        adc a,#C0
        ld h,a
.n:     djnz .l
        ret
.bg:    ld l,b
        ld h,0
        ld de,BGGRAD
        add hl,de
        ex de,hl
        pop hl
        ld b,c
.bl:    push hl
        ld a,(de)
        inc de
.cl2:   call 0
        pop hl
        ld a,h
        add a,8
        ld h,a
        and #38
        jr nz,.bn
        ld a,l
        add a,64
        ld l,a
        ld a,h
        adc a,#C0
        ld h,a
.bn:    djnz .bl
        ret

HFILL:  repeat 64
        ld (hl),a
        inc l
        rend
HFILL_END:
        ret

; ---------------------------------------------------------------- fills
; fill: lines [B,C) of column (col) on the drawn page with style A
SHORT   equ 7               ; spans up to this many lines use a plain loop
fill:   ld e,a
        ld a,b
        cp c
        ret nc
        ld l,b
        ld h,hi(LINELO)
        ld a,(col)
        add a,(hl)
        ld d,a
        inc h
        ld a,(pmask)
        and (hl)
        ld h,a
        ld l,d
        ld a,c
        sub b
        cp SHORT+1
        jr c,fill_short
        ld a,e
        or a
        jp z,fill_bg
        bit 7,a
        jp nz,fill_mix
        push hl
        ld l,a
        ld h,hi(M0BOTH)
        ld a,(hl)
        pop hl
        jr fill_c

; fill_short: A = line count (1..SHORT), E = style, B = first line, HL = screen
fill_short:
        ld c,a
        ld a,e
        or a
        jr z,.bg
        bit 7,a
        jp nz,fill_mix_n
        push hl
        ld l,a
        ld h,hi(M0BOTH)
        ld d,(hl)
        pop hl
        ld b,c
.cl:    ld (hl),d
        ld a,h
        add a,8
        ld h,a
        and #38
        jr nz,.cn
        ld a,l
        add a,64
        ld l,a
        ld a,h
        adc a,#C0
        ld h,a
.cn:    djnz .cl
        ret
.bg:    push hl
        ld l,b
        ld h,0
        ld de,BGGRAD
        add hl,de
        ex de,hl
        pop hl
        ld b,c
.bl:    ld a,(de)
        ld (hl),a
        inc de
        ld a,h
        add a,8
        ld h,a
        and #38
        jr nz,.bn
        ld a,l
        add a,64
        ld l,a
        ld a,h
        adc a,#C0
        ld h,a
.bn:    djnz .bl
        ret

; fill_c: constant byte A over [B,C), HL = screen address of line B
fill_c: push hl
        push af
        ld h,hi(FCPOS_LO)
        ld l,c
        ld e,(hl)
        inc h
        ld d,(hl)
        ld (.rs+1),de
        ld a,#C9
        ld (de),a
        ld l,b
        ld a,(hl)
        dec h
        ld l,(hl)
        ld h,a
        ld (.cl+1),hl
        pop af
        pop hl
        ld de,#0800
        ld bc,#C040
.cl:    call 0
.rs:    ld hl,0
        ld (hl),#77             ; ld (hl),a
        ret

; fill_bg: the background gradient over [B,C)
fill_bg:
        push hl
        ld h,hi(FBPOS_LO)
        ld l,c
        ld e,(hl)
        inc h
        ld d,(hl)
        ld (.rs+1),de
        ld a,#C9
        ld (de),a
        ld l,b
        ld a,(hl)
        dec h
        ld l,(hl)
        ld h,a
        ld (.cl+1),hl
        pop hl
        ld de,#0800
        ld bc,#C040
.cl:    call 0
.rs:    ld hl,0
        ld (hl),#36             ; ld (hl),n
        ret

; fill_mix: half spire, half background, style E, over [B,C)
fill_mix:
        ld a,c
        sub b
        ld c,a
; fill_mix_n: C = line count, B = first line, E = style, HL = screen.
; Copies the precomputed bytes MIXTAB[(ink-8)*2+side][y].
fill_mix_n:
        push hl
        ld a,e                  ; table = MIXTAB + ((ink-8)*2 + side) * VIEW_H + y0
        and #0F
        sub 8
        add a,a
        bit 6,e
        jr z,.l0
        inc a
.l0:    ld l,a
        ld h,0
        ld de,MIXOFS
        add hl,hl
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld l,b
        ld h,0
        add hl,de
        ex de,hl                ; DE = source
        ld a,c
        cp SHORT+1
        jr nc,.long
        pop hl
        ld b,c
.l:     ld a,(de)
        ld (hl),a
        inc de
        ld a,h
        add a,8
        ld h,a
        and #38
        jr nz,.n
        ld a,l
        add a,64
        ld l,a
        ld a,h
        adc a,#C0
        ld h,a
.n:     djnz .l
        ret
.long:  ld a,b                  ; unrolled: patch RET at line y0+count
        add a,c
        call copypos
        ld (.rs+1),hl
        ld a,(hl)
        ld (.ro+1),a
        ld (hl),#C9
        ld a,b
        call copypos
        ld (.cl+1),hl
        pop hl
        ld bc,#0800
.cl:    call 0
.rs:    ld hl,0
.ro:    ld (hl),0
        ret

; copypos: HL = COPYC + 4*A + 7*(A>>3)
copypos:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        push de
        rrca
        rrca
        rrca
        and 31
        ld e,a
        add a,a
        add a,a
        add a,a
        sub e
        ld e,a
        ld d,0
        add hl,de
        ld de,COPYC
        add hl,de
        pop de
        ret

MIXOFS: dw MIXTAB+0*VIEW_H, MIXTAB+1*VIEW_H, MIXTAB+2*VIEW_H, MIXTAB+3*VIEW_H, MIXTAB+4*VIEW_H
        dw MIXTAB+5*VIEW_H, MIXTAB+6*VIEW_H, MIXTAB+7*VIEW_H, MIXTAB+8*VIEW_H, MIXTAB+9*VIEW_H
