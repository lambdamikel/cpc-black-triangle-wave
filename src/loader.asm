; =============================================================================
;  BLACK TRIANGLE WAVE loader (TRIANGLE.BIN, run with RUN"TRIANGLE)
;  Shows the cover picture TRIANGLE.SCR, lets the MCPC's wire-frame head
;  materialise in its sky (one segment and its mirror image per frame, behind
;  the triangle and the spires), lights the eyes and loads the game TRIANGLE.GAM.
;  Uses the firmware: it is still running until the game takes over.
; =============================================================================

SCR_SET_OFFSET   equ #BC05
SCR_SET_MODE     equ #BC0E
SCR_SET_INK      equ #BC32
SCR_SET_BORDER   equ #BC38
SCR_SET_FLASHING equ #BC3E
CAS_IN_OPEN      equ #BC77
CAS_IN_CLOSE     equ #BC7A
CAS_IN_DIRECT    equ #BC83
MC_WAIT_FLYBACK  equ #BD19
KL_INIT_BACK     equ #BCCE
AMSDOSWS         equ #BE7D  ; -> AMSDOS work area, the first byte = drive

GAME    equ #0200
BUF     equ #8800           ; 2K for AMSDOS (below the loader)

        org #9000
start:  ld hl,(AMSDOSWS)    ; RUN" left the disc ROM switched off: start it
        ld a,(hl)           ; again, on the drive we were loaded from
        push af
        ld c,7
        ld de,#0040
        ld hl,#B0FF
        call KL_INIT_BACK
        pop af
        ld hl,(AMSDOSWS)
        ld (hl),a
        ld bc,0             ; everything black while the picture loads
        call SCR_SET_BORDER
        ld hl,BLACK
        call setpal
        ld b,2
        call wait
        xor a
        call SCR_SET_MODE
        ld hl,0
        call SCR_SET_OFFSET
        ld hl,nscr
        ld de,#C000
        call load
        ld hl,COVFADE       ; fade in: blue first, then red, then green
        ld b,COVSTEPS
.f:     push bc
        call setpal
        push hl
        ld b,6
        call wait
        pop hl
        pop bc
        djnz .f
        ld b,25
        call wait
        ld hl,COVLIGHTS     ; the three lights, one after the other
        ld b,3
.l:     push bc
        ld a,(hl)
        inc hl
        push hl
        ld bc,COVWHITE*256+COVWHITE
        call SCR_SET_INK
        ld b,10
        call wait
        pop hl
        pop bc
        djnz .l
        ld hl,#0A1E         ; and the red one flashes while the game loads
        call SCR_SET_FLASHING
        ld a,COVRED
        ld bc,COVREDC*256
        call SCR_SET_INK
.h:     call nextseg        ; the head, one segment pair per frame
        jr z,.eye
        ld b,1
        call wait
        jr .h
.eye:   ld hl,EYEPIX        ; and its eyes, in the flashing red
        ld b,EYEN
.e:     ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(de)
        and (hl)
        inc hl
        or (hl)
        inc hl
        ld (de),a
        djnz .e
        ld hl,ngame
        ld de,GAME
        call load
        di
        jp GAME

; load: file named at HL (length first) to DE
load:   push de
        ld b,(hl)
        inc hl
        ld de,BUF
        call CAS_IN_OPEN
        pop hl
        ret nc
        call CAS_IN_DIRECT
        jp CAS_IN_CLOSE

; nextseg: draw the head's next segment pair; NZ if there was one
nextseg:
        ld hl,(segp)
        ld a,(hl)
        cp #FF
        ret z
        call line
        call line
        ld (segp),hl
        or 1
        ret

; line: from x0,y0 to x1,y1 at HL (HL moves past them), Bresenham, pixels
; only on the sky (inks 0-6) above the horizon
line:   ld a,(hl)
        ld (lnx),a
        inc hl
        ld a,(hl)
        ld (lny),a
        inc hl
        ld a,(hl)
        ld (lnx1),a
        inc hl
        ld a,(hl)
        ld (lny1),a
        inc hl
        push hl
        ld a,(lnx)           ; dx = |x1 - x0|, sx
        ld b,a
        ld a,(lnx1)
        ld c,1
        sub b
        jr nc,.x
        neg
        ld c,-1
.x:     ld (ldx),a
        ld a,c
        ld (.sx+1),a
        ld a,(lny)           ; ady = |y1 - y0|, sy
        ld b,a
        ld a,(lny1)
        ld c,1
        sub b
        jr nc,.y
        neg
        ld c,-1
.y:     ld (lady),a
        ld a,c
        ld (.sy+1),a
        ld a,(ldx)          ; err = dx - ady
        ld l,a
        ld h,0
        ld a,(lady)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ld (lerr),hl
.p:     call plot
        ld a,(lnx)
        ld hl,lnx1
        cp (hl)
        jr nz,.st
        ld a,(lny)
        ld hl,lny1
        cp (hl)
        jr z,.end
.st:    ld hl,(lerr)        ; e2 = 2 err
        add hl,hl
        ld (le2),hl
        ld a,(lady)         ; e2 + ady >= 0: err -= ady, x += sx
        ld e,a
        ld d,0
        add hl,de
        bit 7,h
        jr nz,.s2
        ld hl,(lerr)
        or a
        sbc hl,de
        ld (lerr),hl
        ld a,(lnx)
.sx:    add a,0
        ld (lnx),a
.s2:    ld a,(ldx)          ; dx - e2 >= 0: err += dx, y += sy
        ld l,a
        ld h,0
        ld de,(le2)
        or a
        sbc hl,de
        bit 7,h
        jr nz,.p
        ld a,(ldx)
        ld e,a
        ld d,0
        ld hl,(lerr)
        add hl,de
        ld (lerr),hl
        ld a,(lny)
.sy:    add a,0
        ld (lny),a
        jr .p
.end:   pop hl
        ret

; plot: pixel lnx,lny in the head's ink 15 if it is sky (ink 0-6) above HZ
plot:   ld a,(lny)
        cp HZ
        ret nc
        ld d,a
        and #F8             ; HL = (y / 8) * 80
        ld l,a
        ld h,0
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,bc
        ld a,d              ; + (y & 7) * #800 + #C000
        and 7
        add a,a
        add a,a
        add a,a
        or #C0
        add a,h
        ld h,a
        ld a,(lnx)           ; + x / 2
        ld e,a
        srl a
        add a,l
        ld l,a
        jr nc,.a
        inc h
.a:     ld a,(hl)
        bit 0,e
        jr nz,.r
        bit 1,a             ; left pixel: ink bits 7 3 5 1 (b0 b1 b2 b3)
        ret nz
        ld c,a
        and #A8
        cp #A8
        ret z
        ld a,c
        or #AA
        ld (hl),a
        ret
.r:     bit 0,a             ; right pixel: ink bits 6 2 4 0
        ret nz
        ld c,a
        and #54
        cp #54
        ret z
        ld a,c
        or #55
        ld (hl),a
        ret

; setpal: inks 0-15 from the 16 colours at HL (HL moves past them)
setpal: xor a
.s:     push af
        ld b,(hl)
        ld c,b
        inc hl
        push hl
        call SCR_SET_INK
        pop hl
        pop af
        inc a
        cp 16
        jr nz,.s
        ret

; wait: B frames
wait:   push bc
        call MC_WAIT_FLYBACK
        halt
        halt
        pop bc
        djnz wait
        ret

segp:   dw HEADSEG
lnx:    db 0
lny:    db 0
lnx1:   db 0
lny1:   db 0
ldx:    db 0
lady:   db 0
lerr:   dw 0
le2:    dw 0
nscr:   db 12,"TRIANGLE.SCR"
ngame:  db 12,"TRIANGLE.GAM"
BLACK:  ds 16,0

        include "cover.inc"

        assert $ < #A600    ; below AMSDOS's work area
