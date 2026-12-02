; =============================================================================
;  BLACK TRIANGLE WAVE -- a first-person spire-field shooter for the Amstrad
;  CPC 464 (first called SPIREFIELD, hence the file names)
;  Original game. Z80, assembled with RASM.
;
;  Memory (64K, the firmware is switched off after loading):
;    #0000-#003F  restarts, #0038 = JP isr
;    #0100-#01FF  stack
;    #0200-#7FFF  code, tables, work areas
;    #x640-#x7FF  (the 16 unused 448 byte holes of the screen pages): map rows
;                 in #C640-#FE40 and #8640-#A640, the font in #AE40 and #B640
;    #8000-#BFFF  screen page B   (R12=#20)
;    #C000-#FFFF  screen page A   (R12=#30)
;  Screen: CRTC R1=32 -> 64 bytes per line, 25 rows.
;    rows 0-16  (lines 0-135):  3D view, mode 0, double buffered
;    rows 17-24 (lines 136-199): instruments, mode 1 (switched by the
;    interrupt at line ~138, inside the blank first HUD row)
; =============================================================================

STACK   equ #0200
MAPW    equ 80              ; map row stride: 64 cells + 16 wrap-around copies
FONT1   equ #AE40           ; ROM font chars 32-87 (screen hole)
FONT2   equ #B640           ; ... chars 88-127

        org #0200
start:  di
        ld sp,STACK
        jp init

; ------------------------------------------------------------------ variables
frames:     dw 0            ; 50 Hz counter (VSYNC interrupts)
lastframes: dw 0
intcnt:     db 0            ; interrupt number within the frame (0 = VSYNC)
fliprq:     db 0            ; 1 = show page showr12 at the next VSYNC
showr12:    db #30
curpal:     dw PALRAM       ; view palette (16 inks + border)
PALRAM:     ds 17
drawpage:   db #80          ; high byte of the page being drawn
pmask:      db #BF          ; AND mask turning a #C0xx line address into drawpage
drawr12:    db #20
curbuf:     db hi(BUFA)     ; column state of the page being drawn
KEYS:       ds 10,#FF       ; keyboard matrix rows 0-9 (0 = pressed)
input:      db 0            ; b0 up b1 down b2 left b3 right b4 fire
inputold:   db 0
dt:         db 1
nrender:    dw 0            ; frames rendered (for measuring)
fpsshow:    db 0

; ------------------------------------------------------------------ interrupt
; Six interrupts per frame, 52 lines apart; the one inside VSYNC (PPI B bit 0)
; is number 0 (line ~242). 1: line ~294 (top border), 4: line ~138.
isr:    push af
        push bc
        ld b,#F5
        in a,(c)
        rra
        jp c,.vs
        ld a,(intcnt)
        inc a
        ld (intcnt),a
        cp 1
        jr z,.view
        cp 4
        jr z,.hud
        pop bc
        pop af
        ei
        ret
.hud:   ; line ~138, in the blank first row of the instruments: mode 1 + HUD inks
        push hl
        ld hl,HUDPAL
        ld bc,#7F00
        out (c),c
        ld a,(hl)
        out (c),a
        inc hl
        inc c
        out (c),c
        ld a,(hl)
        out (c),a
        inc hl
        inc c
        out (c),c
        ld a,(hl)
        out (c),a
        inc hl
        inc c
        out (c),c
        ld a,(hl)
        out (c),a
        ld a,#8D                ; mode 1, both ROMs off
        out (c),a
        pop hl
        pop bc
        pop af
        ei
        ret
.view:  ; line ~294, top border: view inks and mode 0 for the coming frame
        push hl
        ld hl,(curpal)
        ld bc,#7F00
        repeat 16
        out (c),c
        ld a,(hl)
        out (c),a
        inc hl
        inc c
        rend
        ld c,#10
        out (c),c
        ld a,(hl)
        out (c),a
        ld a,#8C                ; mode 0, both ROMs off
        out (c),a
        pop hl
        pop bc
        pop af
        ei
        ret
.vs:    xor a
        ld (intcnt),a
        push de
        push hl
        push ix
        ld a,(fliprq)
        or a
        jr z,.nf
        ld bc,#BC0C             ; R12 (R13 stays 0): taken at the next frame start
        out (c),c
        ld a,(showr12)
        inc b
        out (c),a
        xor a
        ld (fliprq),a
.nf:    ld hl,(frames)
        inc hl
        ld (frames),hl
        call readkeys
        call sound_tick
        pop ix
        pop hl
        pop de
        pop bc
        pop af
        ei
        ret

; ------------------------------------------------------------------ keyboard
; read the 10 matrix rows through the PPI and the PSG's port A
readkeys:
        ld bc,#F40E
        out (c),c
        ld bc,#F6C0
        out (c),c
        xor a
        out (c),a
        ld bc,#F792
        out (c),c
        ld hl,KEYS
        ld a,#40
        ld e,10
.row:   ld b,#F6
        out (c),a
        ld b,#F4
        in d,(c)
        ld (hl),d
        inc hl
        inc a
        dec e
        jr nz,.row
        ld bc,#F782
        out (c),c
        ld bc,#F600
        out (c),c
        ; combine joystick 0, cursor keys + space/copy, Q/A/O/P
        ld a,(inputold)         ; keep the previous state for edge detection
        ld a,(input)
        ld (inputold),a
        ld c,0
        ld a,(KEYS+9)           ; joystick: b0 up b1 down b2 left b3 right b4/b5 fire
        cpl
        and #0F
        ld c,a
        ld a,(KEYS+9)
        cpl
        and #30
        jr z,.nj
        set 4,c
.nj:    ld a,(KEYS+0)
        bit 0,a                 ; cursor up
        jr nz,$+4
        set 0,c
        bit 2,a                 ; cursor down
        jr nz,$+4
        set 1,c
        bit 1,a                 ; cursor right
        jr nz,$+4
        set 3,c
        ld a,(KEYS+1)
        bit 0,a                 ; cursor left
        jr nz,$+4
        set 2,c
        bit 1,a                 ; copy
        jr nz,$+4
        set 4,c
        ld a,(KEYS+5)
        bit 7,a                 ; space
        jr nz,$+4
        set 4,c
        ld a,(KEYS+8)
        bit 3,a                 ; Q
        jr nz,$+4
        set 0,c
        bit 5,a                 ; A
        jr nz,$+4
        set 1,c
        ld a,(KEYS+4)
        bit 2,a                 ; O
        jr nz,$+4
        set 2,c
        ld a,(KEYS+3)
        bit 3,a                 ; P
        jr nz,$+4
        set 3,c
        ld a,c
        ld (input),a
        ret

; ------------------------------------------------------------------ PSG
; psgw: write C to AY register A
psgw:   ld b,#F4
        out (c),a
        ld b,#F6
        ld a,#C0
        out (c),a
        xor a
        out (c),a
        ld b,#F4
        out (c),c
        ld b,#F6
        ld a,#80
        out (c),a
        xor a
        out (c),a
        ret

; ------------------------------------------------------------------ init
init:   ; copy the ROM font (chars 32-127) while the firmware layout is intact:
        ; the copier must run above #4000 because the lower ROM hides #0000-#3FFF
        ld hl,fontstub
        ld de,#8000
        ld bc,fontstub_end-fontstub
        ldir
        call #8000
        ld hl,COPYG             ; char 127 becomes the copyright sign
        ld de,FONT2+(127-88)*8
        ld bc,8
        ldir
        ld hl,TRTBA             ; the sky triangle's line arrays (screen holes)
        call .z
        ld hl,TRTBB
        call .z
        ld a,#C3                ; JP isr at #0038
        ld (#0038),a
        ld hl,isr
        ld (#0039),hl
        im 1
        ld bc,#7F8C             ; mode 0, ROMs off
        out (c),c
        ; all inks black while we set up
        ld bc,#7F00
        ld e,17
.ib:    out (c),c
        ld a,#54
        out (c),a
        inc c
        dec e
        jr nz,.ib
        ld hl,crtctab           ; CRTC registers 0-13
        ld bc,#BC00
.cr:    out (c),c
        ld a,(hl)
        inc hl
        inc b
        out (c),a
        dec b
        inc c
        ld a,c
        cp 14
        jr nz,.cr
        ; silence the PSG
        ld a,7
        ld c,#3F
        call psgw
        ld a,8
        ld c,0
        call psgw
        ld a,9
        ld c,0
        call psgw
        ld a,10
        ld c,0
        call psgw
        call coldstart
        ei
        jp mainloop

init.z: ld b,128
.zl:    ld (hl),0
        inc hl
        djnz .zl
        ret

fontstub:
        ld bc,#7F89             ; lower ROM on (upper off), mode 1
        out (c),c
        ld hl,#3800+32*8        ; chars 32-87 and 88-127 into two screen holes
        ld de,FONT1
        ld bc,56*8
        ldir
        ld de,FONT2
        ld bc,40*8
        ldir
        ld bc,#7F8D             ; lower ROM off again
        out (c),c
        ret
fontstub_end:

crtctab: db 63,32,42,#8E,38,0,25,30,0,7,0,0,#30,0


; mkpal: this frame's view palette: the sector's (or the tunnel's with its
; rolling ground bands), faded in from white after a transition, sky flashed
mkpal:  ld a,(gstate)
        cp GS_TRANSIT
        jr nz,.sec
        ld hl,TUNNELPAL
        ld de,PALRAM
        ld bc,17
        ldir
        ld a,(tphase)
        ld e,a
        ld d,0
        ld hl,TUNCYC
        add hl,de
        ld de,PALRAM+4
        ldi
        ldi
        ldi
        jr .fx
.sec:   ld a,(sector)
        dec a
        and NSECTORS-1
        ld l,a
        add a,a
        add a,a
        add a,a
        add a,a
        add a,l                 ; * 17
        ld e,a
        ld d,0
        ld hl,PALETTES
        add hl,de
        ld de,PALRAM
        ld bc,17
        ldir
.fx:    ld a,(fade)             ; fade in from white
        or a
        jr z,.fl
        ld hl,FADETAB
        cp 12
        jr c,.f1
        ld hl,FADETAB+32
.f1:    ld de,PALRAM
        ld b,17
.fp:    ld a,(de)
        and 31
        ld c,a
        push hl
        ld a,l
        add a,c
        ld l,a
        jr nc,.f2
        inc h
.f2:    ld a,(hl)
        ld (de),a
        pop hl
        inc de
        djnz .fp
.fl:    ld a,(flash)
        or a
        ret z
        ld a,(flashc)
        ld (PALRAM+1),a
        ld (PALRAM+2),a
        ld (PALRAM+16),a
        ld a,(flash)
        cp 6
        ret c
        ld a,(flashc)
        ld (PALRAM+3),a
        ld (PALRAM+7),a
        ret

; ------------------------------------------------------------------ main loop
mainloop:
        ld hl,(frames)          ; dt = 50 Hz ticks since the last frame
        ld de,(lastframes)
        ld (lastframes),hl
        or a
        sbc hl,de
        ld a,l
        or a
        jr nz,.d1
        inc a
.d1:    cp 5
        jr c,.d2
        ld a,4
.d2:    ld (dt),a
        ld b,a
.tk:    push bc
        call tick
        call logic
        pop bc
        djnz .tk
        call mkpal
        call prep               ; overlaps the wait for the last flip
.wf:    ld a,(fliprq)           ; wait until the last frame is on screen
        or a
        jr nz,.wf
        call tripre
        call drawcols
        call tridraw
        call odraw
        call msgdraw
        call hud_frame
        ld hl,(nrender)
        inc hl
        ld (nrender),hl
        ; show what we drew, draw the other page next
        ld a,(drawr12)
        ld (showr12),a
        ld a,1
        ld (fliprq),a
        ld a,(drawpage)
        xor #40
        ld (drawpage),a
        ld a,(pmask)
        xor #40
        ld (pmask),a
        ld a,(drawr12)
        xor #10
        ld (drawr12),a
        ld a,(curbuf)
        xor hi(BUFA) ^ hi(BUFB)
        ld (curbuf),a
        jr mainloop

        include "math.asm"
        include "render.asm"
        include "game.asm"
        include "objects.asm"
        include "logic.asm"
        include "hud.asm"
        include "sky.asm"
        include "sound.asm"
        include "tables.asm"

; ------------------------------------------------------------------ work areas
; (not saved in the file: zero filled by init)
workstart:
        align 256
BUFA:   ds 512                  ; page+0: OTOP OBOT OSTY DLO, page+1: DHI
BUFB:   ds 512
NEWP:   ds 256                  ; NTOP +0, NBOT +#40, NSTY +#80, ZCOL +#C0
PYLS:   ds 256                  ; visible spires, 8 bytes each
codeend:
        assert codeend <= #8000
        print "code end: ",{hex}codeend
