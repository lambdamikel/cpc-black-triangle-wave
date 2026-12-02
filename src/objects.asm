; ------------------------------------------------------------------ objects.asm
; Flying objects (drones, bolts, shots ...): world position 16.8, height above
; the ground, velocity 8.8 units per tick.  Every frame each object is moved
; into camera space, projected, given a bitmap for its distance and put into
; the draw list (sorted far to near).  Drawing happens after the columns:
; byte columns where a nearer spire stands are left out, and the lines the
; sprite covers are marked dirty in the page's column state so that the
; column code repaints them two frames later.

NOBJ    equ 8
OSIZE   equ 16
O_TYPE  equ 0               ; 0 = free
O_ST    equ 1               ; state
O_X     equ 2               ; frac, lo, hi
O_Y     equ 5
O_VX    equ 8               ; 8.8 per tick
O_VY    equ 10
O_H     equ 12              ; height above the ground
O_T     equ 13              ; timer
O_A     equ 14
O_B     equ 15

T_DRONE equ 1
T_BOLT  equ 2
T_SHOT  equ 3

OBJS:   ds NOBJ*OSIZE
VLIST:  ds 8*(NOBJ+1)       ; key, col, ytop (word), sprite (word), sx (word)
                            ; explosions: sprite 0, col = age, ytop = centre y
nvis:   db 0

odx:    dw 0                ; last ocam results
ody:    dw 0
oz:     dw 0
oxc:    dw 0
oxv:    dw 0
oyv:    dw 0
ozq:    db 0
okk:    db 0
okey:   db 0
orcp:   db 0
osg:    db 0
osx:    dw 0
osy:    dw 0
otyp:   db 0
ospr:   dw 0
osh:    db 0
ocol:   db 0
oyt:    dw 0

; ---------------------------------------------------------------- per frame
; oview: build the draw list (after setup_view)
oview:  xor a
        ld (nvis),a
        ld ix,OBJS
        ld b,NOBJ
.o:     push bc
        ld a,(ix+O_TYPE)
        or a
        call nz,oview1
        pop bc
        ld de,OSIZE
        add ix,de
        djnz .o
        ret

oview1: ld (otyp),a
        call ocam               ; HL = z, DE = x
        ret c
        push hl
        push de
        ld c,(ix+O_H)
        ld b,0
        ld hl,EYE
        or a
        sbc hl,bc
        ld b,h
        ld c,l
        pop de
        pop hl
        call oproj
        ret c
        ld a,(otyp)
        cp T_EXPL
        jr nz,.spr
        ld hl,(osx)             ; explosion: centre roughly on screen?
        ld de,48
        add hl,de
        ld a,h
        or a
        ret nz
        ld a,l
        cp 128+96
        ret nc
        ld hl,(osy)
        ld de,48
        add hl,de
        ld a,h
        or a
        ret nz
        ld a,l
        cp VIEW_H+96
        ret nc
        ld a,(ix+O_T)
        ld (ocol),a             ; age
        ld hl,(osy)
        ld (oyt),hl
        ld hl,0                 ; no bitmap = explosion
        ld (ospr),hl
        jp .yok
.spr:   ld a,(okey)             ; bitmap for this distance
        ld l,a
        ld h,hi(T_LEV)
        ld a,(hl)
        cp 255
        ret z
        add a,a
        ld e,a
        ld d,0
        ld a,(otyp)
        add a,a
        ld l,a
        ld h,0
        ld bc,SPRTYPES-2
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (ospr),hl
        ld c,(hl)               ; width
        inc hl
        ld a,(hl)
        ld (osh),a
        ld hl,(osx)             ; left column = sx/2 - w/2
        sra h
        rr l
        ld a,c
        srl a
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ld a,h
        or a
        jr z,.cpos
        inc a
        ret nz                  ; far left
        ld a,l                  ; -256..-1: visible if col + w > 0
        add a,c
        ret nc
        ret z
        jr .cok
.cpos:  ld a,l
        cp 64
        ret nc
.cok:   ld a,l
        ld (ocol),a
        ld a,(osh)              ; top line = sy - h/2
        srl a
        ld e,a
        ld d,0
        ld hl,(osy)
        or a
        sbc hl,de
        ld (oyt),hl
        bit 7,h
        jr nz,.yneg
        ld a,h
        or a
        ret nz
        ld a,l
        cp VIEW_H
        ret nc
        jr .yok
.yneg:  ld a,(osh)
        ld e,a
        ld d,0
        add hl,de
        bit 7,h
        ret nz
        ld a,h
        or l
        ret z
.yok:   ld hl,VLIST             ; insert, sorted far (big key) to near
        ld a,(nvis)
        ld b,a
        or a
        jr z,.at
.fp:    ld a,(okey)
        cp (hl)
        jr nc,.at
        ld de,8
        add hl,de
        djnz .fp
.at:    ld a,b
        or a
        jr z,.wr
        push hl
        add a,a
        add a,a
        add a,a
        ld c,a
        ld b,0
        add hl,bc
        dec hl                  ; last byte of the list
        push hl
        ld de,8
        add hl,de
        ex de,hl
        pop hl
        lddr
        pop hl
.wr:    ld a,(okey)
        ld (hl),a
        inc hl
        ld a,(ocol)
        ld (hl),a
        inc hl
        ld de,(oyt)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(ospr)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(osx)
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,nvis
        inc (hl)
        ret

; ocam: IX = object -> HL = camera z, DE = camera x; carry if not in front
ocam:   ld l,(ix+O_X+1)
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
        ld hl,(odx)             ; z = (dx*S + dy*C) >> 7
        ld a,(sinv)
        call mul16s8
        push hl
        ld hl,(ody)
        ld a,(cosv)
        call mul16s8
        pop de
        add hl,de
        ld (oz),hl
        bit 7,h
        scf
        ret nz
        ld de,ZNEAR
        or a
        sbc hl,de
        ret c
        ld hl,(oz)
        ld de,ZFAR
        or a
        sbc hl,de
        ccf
        ret c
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
        ld (oxc),hl
        ex de,hl
        ld hl,(oz)
        or a
        ret
.chk:   ld a,h                  ; carry if |HL| > 8192
        bit 7,a
        jr z,.c1
        cpl
.c1:    cp #20
        ccf
        ret

; oproj: HL = z (ZNEAR..ZFAR-1), DE = x, BC = EYE - height (signed)
; out: osx, osy (signed, pixels / lines), okey; carry if outside
oproj:  ld (oxv),de
        ld (oyv),bc
        ld a,h
        or a
        jr nz,.big
        ld a,l
        cp 128
        jr nc,.k1
        add a,a                 ; z = 64..127: z' = 2z, k = 0
        ld (ozq),a
        xor a
        ld (okk),a
        ld hl,(oxv)
        add hl,hl
        ld (oxv),hl
        ld hl,(oyv)
        add hl,hl
        ld (oyv),hl
        jr .nd
.k1:    ld (ozq),a
        ld a,1
        ld (okk),a
        jr .nd
.big:   ld b,1
.sh:    srl h
        rr l
        inc b
        ld a,h
        or a
        jr nz,.sh
        ld a,l
        ld (ozq),a
        ld a,b
        ld (okk),a
        dec b                   ; x, y >> (k-1)
        push bc
        ld hl,(oxv)
.sx:    sra h
        rr l
        djnz .sx
        ld (oxv),hl
        pop bc
        ld hl,(oyv)
.sy:    sra h
        rr l
        djnz .sy
        ld (oyv),hl
.nd:    ld a,(okk)              ; key = k*32 + (z'-128)/4
        rrca
        rrca
        rrca
        ld c,a
        ld a,(ozq)
        sub 128
        ld l,a
        srl a
        srl a
        add a,c
        ld (okey),a
        ld h,hi(T_REC)
        ld a,(hl)
        ld (orcp),a
        ld a,(oxv+1)            ; x = 64 + x' * R >> 8
        ld (osg),a
        ld de,(oxv)
        bit 7,d
        call nz,negde
        ld a,d
        cp 4
        ccf
        ret c
        call mulr
        ld a,(osg)
        or a
        call m,neghl
        ld de,64
        add hl,de
        ld (osx),hl
        ld a,(oyv+1)            ; y = HOR + y' * R >> 7
        ld (osg),a
        ld de,(oyv)
        bit 7,d
        call nz,negde
        ld a,d
        cp 2
        ccf
        ret c
        call mulr
        add hl,hl
        ld a,(osg)
        or a
        call m,neghl
        ld de,HOR
        add hl,de
        ld (osy),hl
        or a
        ret

; mulr: HL = DE * R >> 8 (DE < 1024, R = orcp)
mulr:   ld a,d
        ld (.hi+1),a
        ld a,(orcp)
        ld d,a
        ld a,e
        ld e,d
        call mul8u
        ld l,h
        ld h,0
.hi:    ld a,0
        or a
        ret z
        ld b,a
        ld a,(orcp)
        ld e,a
        ld d,0
.l:     add hl,de
        djnz .l
        ret

; ---------------------------------------------------------------- drawing
skey:   db 0
scol:   db 0
sw:     db 0
sh:     db 0
sdat:   dw 0
sr0:    db 0
sy0:    db 0
srows:  db 0
sc:     db 0
sc1:    db 0
srs:    db 0
srw:    db 0
srcnt:  db 0

; odraw: draw the list on the drawn page (after drawcols)
odraw:  ld a,(nvis)
        or a
        ret z
        ld b,a
        ld hl,VLIST
.d:     push bc
        push hl
        inc hl
        inc hl
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        pop hl
        push hl
        or a
        jr z,.x
        call sprdraw
        jr .dn
.x:     call expldraw
.dn:    pop hl
        ld de,8
        add hl,de
        pop bc
        djnz .d
        ret

; sprdraw: HL = draw list entry
sprdraw:
        ld a,(hl)
        ld (skey),a
        inc hl
        ld a,(hl)
        ld (scol),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push de                 ; ytop
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld a,(hl)
        ld (sw),a
        inc hl
        ld a,(hl)
        ld (sh),a
        inc hl
        ld (sdat),hl
        pop hl                  ; vertical clip
        bit 7,h
        jr z,.yp
        call neghl
        ld a,l
        ld (sr0),a
        xor a
        ld (sy0),a
        jr .y1
.yp:    xor a
        ld (sr0),a
        ld a,l
        ld (sy0),a
.y1:    ld a,(sr0)
        ld c,a
        ld a,(sh)
        sub c
        ld c,a                  ; h - r0
        ld a,(sy0)
        ld b,a
        ld a,VIEW_H
        sub b                   ; VIEW_H - y0
        cp c
        jr c,.y2
        ld a,c
.y2:    ld (srows),a
        ld a,(sw)               ; data += r0 * w
        ld e,a
        ld a,(sr0)
        call mul8u
        ld de,(sdat)
        add hl,de
        ld (sdat),hl
        ld a,(scol)             ; columns [max(0,col), min(64,col+w))
        ld c,a
        ld a,(sw)
        add a,c
        cp 64
        jr c,.c1
        ld a,64
.c1:    ld (sc1),a
        ld a,c
        bit 7,a
        jr z,.c0
        xor a
.c0:    ld (sc),a
.scan:  ld a,(sc)               ; runs of columns where no nearer spire stands
        ld b,a
        ld a,(sc1)
        cp b
        ret z
        ld a,b
        or #C0
        ld l,a
        ld h,hi(NEWP)
        ld a,(skey)
        cp (hl)
        jr c,.vis
        inc b
        ld a,b
        ld (sc),a
        jr .scan
.vis:   ld a,b
        ld (srs),a
.ext:   inc b
        ld a,(sc1)
        cp b
        jr z,.re
        inc l
        ld a,(skey)
        cp (hl)
        jr c,.ext
.re:    ld a,b
        ld (sc),a
        call srun
        jr .scan

; srun: draw columns [srs, sc) of the sprite, mark them dirty
srun:   ld a,(srs)
        ld c,a
        ld a,(sc)
        sub c
        ld (srw),a
        ld b,a
        ld a,(sy0)
        ld e,a
        ld a,(srows)
        add a,e
        ld d,a                  ; D = end line
        ld a,(curbuf)
        ld h,a
.dm:    ld a,c                  ; DLO = min(DLO, y0), DHI = max(DHI, y1)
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
        djnz .dm
        ld a,(sy0)              ; screen address of (y0, srs)
        ld l,a
        ld h,hi(LINELO)
        ld a,(srs)
        add a,(hl)
        ld e,a
        inc h
        ld a,(pmask)
        and (hl)
        ld d,a
        ld a,(scol)             ; data + (srs - col)
        ld c,a
        ld a,(srs)
        sub c
        ld c,a
        ld b,0
        ld hl,(sdat)
        add hl,bc
        ex de,hl                ; HL = screen, DE = data
        ld a,(srows)
        ld (srcnt),a
.row:   push hl
        push de
        ld a,(srw)
        ld xl,a
        ld b,hi(MASKT)
.b:     ld a,(de)
        inc de
        ld c,a
        ld a,(bc)
        and (hl)
        or c
        ld (hl),a
        inc l
        dec xl
        jr nz,.b
        pop de
        ld a,(sw)
        add a,e
        ld e,a
        jr nc,.nc
        inc d
.nc:    pop hl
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
.n:     ld a,(srcnt)
        dec a
        ld (srcnt),a
        jr nz,.row
        ret

; ---------------------------------------------------------------- explosions
; 14 particles fly out from the centre (and fall); offsets scale with the
; distance (spire half width at that depth), colour fades with age
NPART   equ 20
EXPDIR: db 60,0, 42,-42, 0,-60, -42,-42, -60,0, -42,42, 0,50, 42,42
        db 25,-55, -25,-55, 55,-20, -55,-20, 30,20, -30,20
        db 18,-30, -18,-30, 35,-8, -35,-8, 12,10, -12,10
EXPINK: db 15,15,15,14,14,13,13,12
eage:   db 0
escl:   db 0
esx:    dw 0
esy:    dw 0
ecol:   db 0
eline:  db 0
eink:   db 0

expldraw:
        ld a,(hl)
        ld (skey),a
        inc hl
        ld a,(hl)
        ld (eage),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (esy),de
        inc hl
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (esx),de
        ld a,(skey)             ; scale = T_HW[key*4]
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,T_HW
        add hl,de
        ld a,(hl)
        ld (escl),a
        ld a,(eage)
        rrca
        rrca
        and 7
        ld e,a
        ld d,0
        ld hl,EXPINK
        add hl,de
        ld l,(hl)
        ld h,hi(M0BOTH)
        ld a,(hl)
        ld (eink),a
        ld a,(eage)             ; gravity drop = age^2/8 * scale >> 7
        ld e,a
        call mul8u
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld a,(escl)
        ld e,a
        ld a,l
        call mul8u
        add hl,hl
        ld a,h
        ld (.g+1),a
        ld hl,EXPDIR
        ld b,NPART
.p:     push bc
        push hl
        ld a,(hl)
        call epoff
        ld de,(esx)
        add hl,de
        ld a,h
        or a
        jr nz,.sk
        ld a,l
        cp 128
        jr nc,.sk
        srl a
        ld (ecol),a
        pop hl
        push hl
        inc hl
        ld a,(hl)
        call epoff
        add hl,hl
.g:     ld de,0
        add hl,de
        ld de,(esy)
        add hl,de
        ld a,h
        or a
        jr nz,.sk
        ld a,l
        cp VIEW_H-1
        jr nc,.sk
        ld (eline),a
        ld a,(ecol)             ; behind a nearer spire?
        or #C0
        ld l,a
        ld h,hi(NEWP)
        ld a,(skey)
        cp (hl)
        call c,edot
.sk:    pop hl
        inc hl
        inc hl
        pop bc
        djnz .p
        ret

; epoff: HL = particle offset in pixels for direction A (signed)
epoff:  ld (.sg+1),a
        or a
        jp p,.p
        neg
.p:     ld e,a
        ld a,(eage)
        call mul8u              ; |dir| * age
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld a,(escl)
        ld e,a
        ld a,l
        call mul8u              ; * scale
        ld l,h
        ld h,0
        add hl,hl
        add hl,hl
.sg:    ld a,0
        or a
        ret p
        jp neghl

; edot: 2 lines of (eink) at (ecol, eline), marked dirty
edot:   ld a,(eline)
        ld l,a
        ld h,hi(LINELO)
        ld a,(ecol)
        add a,(hl)
        ld e,a
        inc h
        ld a,(pmask)
        and (hl)
        ld d,a
        ld a,(eink)
        ld (de),a
        ld a,d
        add a,8
        ld d,a
        and #38
        jr nz,.n
        ld a,e
        add a,64
        ld e,a
        ld a,d
        adc a,#C0
        ld d,a
.n:     ld a,(eink)
        ld (de),a
        ld a,(curbuf)
        ld h,a
        ld a,(ecol)
        ld c,a
        or #C0
        ld l,a
        ld a,(eline)
        cp (hl)
        jr nc,.d1
        ld (hl),a
.d1:    inc h
        ld l,c
        add a,2
        cp (hl)
        ret c
        ld (hl),a
        ret

; negde: DE = -DE
negde:  xor a
        sub e
        ld e,a
        sbc a,a
        sub d
        ld d,a
        ret

; ---------------------------------------------------------------- helpers
; oalloc: IX = a free object (carry if none)
oalloc: ld ix,OBJS
        ld b,NOBJ
        ld de,OSIZE
.l:     ld a,(ix+O_TYPE)
        or a
        ret z
        add ix,de
        djnz .l
        scf
        ret

; oclear: free all objects
oclear: ld hl,OBJS
        ld b,NOBJ*OSIZE
.l:     ld (hl),0
        inc hl
        djnz .l
        ret
