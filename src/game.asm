; ------------------------------------------------------------------ game.asm

JIT     equ 256             ; spire offset from the cell centre
PRAD    equ 90              ; player radius
LANEMIN equ 30*1024+512+PYL_W+PRAD  ; transit: the player stays between the posts
LANEMAX equ 34*1024+512-PYL_W-PRAD
DENSITY equ 44              ; spire probability per cell, /256
MAXSPD  equ #2400           ; 36 units per tick (8.8)
REVSPD  equ #F000           ; -16
ACCEL   equ #00C0
FRICT   equ #0060
MAXROT  equ #0240           ; angle units per tick (8.8)
ROTACC  equ #0050

pxf:    db 0                ; player position, 16.8 fixed, world wraps at 65536
px:     dw 0
pyf:    db 0
py:     dw 0
pang:   dw 0                ; heading 8.8 (0 = north, 64 = east)
pangv:  dw 0
pspeed: dw 0
oldpos: ds 6
bump:   db 0
vspd:   dw #FFFF            ; speed and heading the cached velocity is for
vang:   db 0
vdx:    dw 0
vdy:    dw 0

        align 256
MAPROWS: ds 128             ; row r -> MAP + r*MAPW

; ---------------------------------------------------------------- game states
TRSPDS: dw #1A00,#1E00,#2400 ; tunnel: forward speed (8.8 units per tick) per level
STRMAX  equ #2000           ; ... strafe speed
STRACC  equ #0300

pstr:   dw 0                ; strafe speed in the transit
tin:    db 0                ; input used by this tick

; coldstart: once after loading
coldstart:
        call initscreen
        jp totitle

; totitle: attract mode: the field turns slowly, title in the instruments
totitle:
        ld a,GS_TITLE
        ld (gstate),a
        call oclear
        ld a,DENSITY
        call genmap
        call startpos
        xor a
        ld (flash),a
        ld (sector),a
        inc a
        ld (sector),a
        ld a,#10
        ld (firelast),a         ; fire must be released first
        xor a
        ld (msgtm),a
        ld a,(trion)            ; a triangle soon, for the attract mode
        or a
        jr nz,.t
        ld hl,300
        ld (trtm),hl
.t:     call hud_clear
        call hud_title
        jp music_on

; startgame: from the title
startgame:
        call music_off
        ld hl,0
        ld (score),hl
        xor a
        ld (score+2),a
        call setlevel           ; ships, shield, rockets
        ld a,1
        ld (sector),a
        ld hl,1200              ; the first triangle after 24 s
        ld (trtm),hl
        call hud_clear
        call hud_init
        ; fall into newsector

; newsector: fresh field for (sector)
newsector:
        ld a,GS_PLAY
        ld (gstate),a
        call oclear
        ld a,(sector)           ; denser fields later on
        add a,a
        add a,a
        add a,DENSITY-4
        cp 72
        jr c,.d
        ld a,72
.d:     call genmap
        call startpos
        xor a
        ld (kills),a
        ld (alive),a
        ld (seekon),a
        ld (invul),a
        ld a,(shmax)            ; a full shield in every sector
        ld (shield),a
        ld hl,hudchg
        set 3,(hl)
        ld a,(sector)
        add a,5
        cp 13
        jr c,.q
        ld a,12
.q:     ld (quota),a
        ld a,100
        ld (spawncd),a
        ld a,24
        ld (fade),a
        call resetseek
        call hud_labels
        ld a,#FF
        ld (hudchg),a
        ret

; startpos: player in the middle of the map, facing north, standing
startpos:
        ld hl,32*1024+512
        ld (px),hl
        ld (py),hl
        xor a
        ld (pxf),a
        ld (pyf),a
        ld a,32
        ld (trlast),a
        ld hl,0
        ld (pang),hl
        ld (pangv),hl
        ld (pspeed),hl
        ld (pstr),hl
        ret

; ---------------------------------------------------------------- map
genmap: ld (.dn+1),a
        ld ix,MAPROWS            ; the rows live in the unused 448 byte holes of
        ld hl,#C640             ; the screen pages (#x640-#x7FF): 5 rows per hole
        ld c,64
.hp:    push hl
        ld b,5
.rp:    ld (ix+0),l
        ld (ix+1),h
        inc ix
        inc ix
        dec c
        jr z,.rd
        ld de,MAPW
        add hl,de
        djnz .rp
        pop hl
        ld a,h
        add a,8
        jr nc,.hn
        ld a,#86                ; past #FE40: continue in page #8000
.hn:    ld h,a
        jr .hp
.rd:    pop hl
        ld c,0
.r:     ld a,c
        add a,a
        ld l,a
        ld h,hi(MAPROWS)
        ld e,(hl)
        inc l
        ld d,(hl)
        ex de,hl
        ld b,64
.c:     call rnd
.dn:    cp DENSITY
        jr nc,.e
        call rnd
        and 3
        inc a
        jr .s
.e:     xor a
.s:     ld (hl),a
        inc hl
        djnz .c
        push bc
        ld d,h                  ; copy the first 16 cells behind the row
        ld e,l
        ld bc,-64
        add hl,bc
        ld bc,16
        ldir
        pop bc
        inc c
        ld a,c
        cp 64
        jr nz,.r
        ; keep the start area (cells 30-34) free
        ld c,30
.k:     ld a,c
        add a,a
        ld l,a
        ld h,hi(MAPROWS)
        ld e,(hl)
        inc l
        ld d,(hl)
        ld hl,30
        add hl,de
        ld b,5
.k2:    ld (hl),0
        inc hl
        djnz .k2
        inc c
        ld a,c
        cp 35
        jr nz,.k
        ret

; mapat: A = map byte of cell (D = x, E = y), both taken mod 64
mapat:  ld a,e
        and 63
        add a,a
        ld l,a
        ld h,hi(MAPROWS)
        ld a,(hl)
        inc l
        ld h,(hl)
        ld l,a
        ld a,d
        and 63
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     ld a,(hl)
        ret

; mapset: cell (D = x, E = y, both mod 64) = A, with its wrap-around copy
mapset: ld c,a
        ld a,e
        and 63
        add a,a
        ld l,a
        ld h,hi(MAPROWS)
        ld a,(hl)
        inc l
        ld h,(hl)
        ld l,a
        ld a,d
        and 63
        ld e,a
        ld d,0
        add hl,de
        ld (hl),c
        cp 16
        ret nc
        ld de,64
        add hl,de
        ld (hl),c
        ret

; gencorridor: the transit tunnel: posts (centred spires) in columns 30 and
; 34 on every 2nd row, alternating with glowing pylons; the lane between is
; left to the mines.  The player is kept between the post lines (ttick).
gencorridor:
        ld e,0
.r:     ld d,0                  ; clear the row
.cl:    push de
        xor a
        call mapset
        pop de
        inc d
        ld a,d
        cp 64
        jr nz,.cl
        ld a,e                  ; posts on every 2nd row, every 2nd post a pylon
        rrca
        jr c,.nw
        and 1
        ld a,6
        jr z,.w
        dec a
.w:     ld (.wv+1),a
        ld d,30
        call .post
        ld d,34
        call .post
.nw:    inc e
        ld a,e
        cp 64
        jr nz,.r
        jp startpos
.post:  push de
.wv:    ld a,6
        call mapset
        pop de
        ret

; ---------------------------------------------------------------- tick
; one 50 Hz step of the player
tick:   ld a,(gstate)
        cp GS_TRANSIT
        jp z,ttick
        cp GS_TITLE
        jr nz,.t1
        ld hl,(pang)            ; attract: turn slowly
        ld de,#0050
        add hl,de
        ld (pang),hl
        ret
.t1:    cp GS_OVER
        ld a,0
        jr z,.t2
        ld a,(input)
.t2:    ld (tin),a
        ld hl,(pangv)
        bit 2,a
        jr nz,.left
        bit 3,a
        jr nz,.right
        ; no turn: brake the rotation
        ld de,ROTACC*2
        bit 7,h
        jr nz,.bneg
        or a
        sbc hl,de
        jr nc,.rset
        ld hl,0
        jr .rset
.bneg:  add hl,de
        jr nc,.rset
        ld hl,0
        jr .rset
.left:  ld de,ROTACC
        or a
        sbc hl,de
        ld de,-MAXROT
        call smax
        jr .rset
.right: ld de,ROTACC
        add hl,de
        ld de,MAXROT
        call smin
.rset:  ld (pangv),hl
        ex de,hl
        ld hl,(pang)
        add hl,de
        ld (pang),hl
        ; thrust
        ld a,(tin)
        ld hl,(pspeed)
        bit 0,a
        jr nz,.fwd
        bit 1,a
        jr nz,.back
        ld de,FRICT             ; coast: friction towards 0
        bit 7,h
        jr nz,.fneg
        or a
        sbc hl,de
        jr nc,.sset
        ld hl,0
        jr .sset
.fneg:  add hl,de
        jr nc,.sset
        ld hl,0
        jr .sset
.fwd:   ld de,ACCEL
        add hl,de
        ld de,MAXSPD
        call smin
        jr .sset
.back:  ld de,ACCEL
        or a
        sbc hl,de
        ld de,REVSPD
        call smax
.sset:  ld (pspeed),hl
        ; move (velocity recomputed only when heading or speed changed)
        ld a,h
        or l
        ret z                   ; standing: nothing can hit us
        ld de,(vspd)
        or a
        sbc hl,de
        jr nz,.nv
        ld a,(vang)
        ld hl,pang+1
        cp (hl)
        jr z,.mv
.nv:    ld hl,(pspeed)
        ld (vspd),hl
        ld a,(pang+1)
        ld (vang),a
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld hl,(pspeed)
        call mul16s8            ; dx (8.8)
        ld (vdx),hl
        ld a,(pang+1)
        add a,64
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld hl,(pspeed)
        call mul16s8            ; dy
        ld (vdy),hl
.mv:    ld hl,pxf
        ld de,oldpos
        ld bc,6
        ldir
        ld hl,(vdx)
        ld de,pxf
        call addpos
        ld hl,(vdy)
        ld de,pyf
        call addpos
        call collide
        ret nc
        ld hl,oldpos            ; hit a spire: back out and bounce
        ld de,pxf
        ld bc,6
        ldir
        ld hl,(pspeed)
        sra h
        rr l
        call neghl
        ld (pspeed),hl
        ld a,1
        ld (bump),a
        ret

; ttick: transit: always north at the level's speed, left/right strafe
ttick:  ld hl,0
        ld (pang),hl
        ld (pangv),hl
        ld a,(tlevel)           ; forward speed by tunnel difficulty
        add a,a
        ld e,a
        ld d,0
        ld hl,TRSPDS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (pspeed),hl
        ld a,(input)
        ld hl,(pstr)
        bit 2,a
        jr nz,.l
        bit 3,a
        jr nz,.r
        ld de,STRACC            ; neither: back to 0
        bit 7,h
        jr nz,.dn
        or a
        sbc hl,de
        jr nc,.s
        ld hl,0
        jr .s
.dn:    add hl,de
        jr nc,.s
        ld hl,0
        jr .s
.l:     ld de,STRACC
        or a
        sbc hl,de
        ld de,-STRMAX
        call smax
        jr .s
.r:     ld de,STRACC
        add hl,de
        ld de,STRMAX
        call smin
.s:     ld (pstr),hl
        ld hl,pxf
        ld de,oldpos
        ld bc,6
        ldir
        ld hl,(pstr)
        ld de,pxf
        call addpos
        ld hl,(pspeed)
        ld de,pyf
        call addpos
        ld hl,(px)              ; the lane edges are walls too
        ld de,LANEMIN
        or a
        sbc hl,de
        jr c,.edge
        ld hl,(px)
        ld de,LANEMAX
        or a
        sbc hl,de
        jr nc,.edge
        call collide
        ret nc
        call .back              ; touching a post: slide along it ...
        ld hl,(pspeed)
        ld de,pyf
        call addpos
        call collide
        jr nc,.b0
        call .back              ; ... or at least sideways
        ld hl,(pstr)
        ld de,pxf
        call addpos
        call collide
        jr nc,.b
        call .back
.b0:    ld hl,0
        ld (pstr),hl
.b:     jp transit_bump
.edge:  call .back              ; at the lane edge: forward only, no penalty
        ld hl,(pspeed)
        ld de,pyf
        call addpos
        ld hl,0
        ld (pstr),hl
        ret
.back:  ld hl,oldpos
        ld de,pxf
        ld bc,6
        ldir
        ret

; addpos: 24 bit position at DE (frac, lo, hi) += HL (signed 8.8)
addpos: ex de,hl
        ld a,(hl)
        add a,e
        ld (hl),a
        inc hl
        ld a,d
        rlca
        sbc a,a                 ; sign extension
        ld c,a
        ld a,(hl)
        adc a,d
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,c
        ld (hl),a
        ret

; smin: HL = min(HL, DE) signed ; smax: HL = max(HL, DE) signed
smin:   push hl
        or a
        sbc hl,de
        pop hl
        jp pe,.ov
        ret m
        ex de,hl
        ret
.ov:    ret p
        ex de,hl
        ret
smax:   push hl
        or a
        sbc hl,de
        pop hl
        jp pe,.ov
        ret p
        ex de,hl
        ret
.ov:    ret m
        ex de,hl
        ret

; ---------------------------------------------------------------- collision
; collide: carry set if the player overlaps a spire (3x3 cells around him)
JX:     dw 0, JIT, JIT, -JIT, -JIT, 0, 0  ; per variant; 5 gate post, 6 centred
JY:     dw 0, JIT, -JIT, JIT, -JIT, 0, 0
ccx:    db 0
ccy:    db 0
cdx:    db 0
cdy:    db 0

collide:
        ld a,(px+1)
        rrca
        rrca
        and 63
        dec a
        and 63
        ld (ccx),a
        ld a,(py+1)
        rrca
        rrca
        and 63
        dec a
        ld (ccy),a
        ld c,3
.yl:    ld a,(ccy)              ; row pointer (wraps), 3 cells from ccx (padded row)
        and 63
        ld (cdy),a
        add a,a
        ld l,a
        ld h,hi(MAPROWS)
        ld e,(hl)
        inc l
        ld d,(hl)
        ld a,(ccx)
        ld l,a
        ld (cdx),a
        ld h,0
        add hl,de
        ld b,3
.xl:    ld a,(hl)
        inc hl
        or a
        jr z,.nx
        push hl
        push bc
        call hitcell
        pop bc
        pop hl
        ret c
.nx:    ld a,(cdx)
        inc a
        ld (cdx),a
        djnz .xl
        ld a,(ccy)
        inc a
        ld (ccy),a
        dec c
        jr nz,.yl
        or a
        ret

; hitcell: A = variant of the spire in cell (cdx, cdy): carry if it touches the player
hitcell:
        and 7
        add a,a
        ld (.v+1),a
        ld a,(cdx)              ; centre x = cdx*1024 + 512 + JX[v]
        and 63
        add a,a
        add a,a
        add a,2
        ld h,a
        ld l,0
.v:     ld bc,0
        push hl
        ld hl,JX
        add hl,bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        add hl,de
        ld de,(px)
        or a
        sbc hl,de               ; dx (wraps)
        call absdist
        ret nc
        ld a,(cdy)
        and 63
        add a,a
        add a,a
        add a,2
        ld h,a
        ld l,0
        ld bc,(.v+1)
        ld b,0
        push hl
        ld hl,JY
        add hl,bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        add hl,de
        ld de,(py)
        or a
        sbc hl,de
        ; fall into absdist
; absdist: carry if |HL| < PYL_W + PRAD
absdist:
        bit 7,h
        call nz,neghl
        ld de,PYL_W+PRAD
        or a
        sbc hl,de
        ret

; ---------------------------------------------------------------- screen
; initscreen: both pages: gradient in the view, black instruments,
; column states "empty", background fill code patched with the gradient
initscreen:
        ld hl,BGGRAD            ; patch the immediates of the background fill
        ld b,VIEW_H
        ld c,0
.pb:    push hl
        push bc
        ld a,(hl)
        ld h,hi(FBPOS_LO)
        ld l,c
        ld e,(hl)
        inc h
        ld d,(hl)
        inc de
        ld (de),a
        pop bc
        pop hl
        inc hl
        inc c
        djnz .pb
        ld a,#FF
        call clrpage
        ld a,#BF
        call clrpage
        ld hl,BUFA
        call clrbuf
        ld hl,BUFB
        call clrbuf
        ret

; clrpage: A = page mask (#FF = #C000, #BF = #8000)
clrpage:
        ld (.m+1),a
        ld c,0
.y:     ld l,c
        ld h,hi(LINELO)
        ld e,(hl)
        inc h
        ld a,(hl)
.m:     and 0
        ld d,a
        xor a
        ld a,c
        cp VIEW_H
        ld a,0
        jr nc,.f
        ld l,c
        ld h,0
        push de
        ld de,BGGRAD
        add hl,de
        pop de
        ld a,(hl)
.f:     ld h,d
        ld l,e
        ld b,64
.x:     ld (hl),a
        inc l
        djnz .x
        inc c
        ld a,c
        cp 200
        jr nz,.y
        ret

; clrbuf: HL = column state pages: OTOP=OBOT=HOR, OSTY=0, DLO=#FF, DHI=0
clrbuf: ld a,HOR
        ld b,128
.a:     ld (hl),a
        inc l
        djnz .a
        xor a
        ld b,64
.b:     ld (hl),a
        inc l
        djnz .b
        dec a
        ld b,64
.c:     ld (hl),a
        inc l
        djnz .c
        inc h
        xor a
        ld b,64
.d:     ld (hl),a
        inc l
        djnz .d
        ret
