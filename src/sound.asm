; ------------------------------------------------------------------ sound.asm
; AY-3-8912 effects, run from the VSYNC interrupt (50 Hz).
; Each channel plays one effect: a tone sweep and/or noise with a volume
; decay.  A new effect takes a channel if it is idle or the new effect's
; priority is not lower.  Channel C hums with the engine when idle; in the
; tunnel it sounds a horn and A and B drone.
;
; channel state (10 bytes), also the layout of an effect after its channel byte:
;   +0 frames left, +1 tone period (0 = no tone), +3 period step (signed),
;   +5 volume (4.4), +6 volume step down, +7 noise period (0 = none),
;   +8 noise step, +9 priority

SNDCH:  ds 30
mixv:   db #3F
noisev: db 0
chn:    db 0
musicon: db 0
tnt:    db 0                ; tunnel sound ticks

sound_tick:
        ld a,(musicon)
        or a
        jp nz,music_tick
        ld a,#3F                ; all off, port A input (keyboard)
        ld (mixv),a
        xor a
        ld (noisev),a
        ld ix,SNDCH
        ld c,0
.ch:    push bc
        call chtick
        pop bc
        ld de,10
        add ix,de
        inc c
        ld a,c
        cp 3
        jr nz,.ch
        ld a,(noisev)
        or a
        jr z,.nn
        ld c,a
        ld a,6
        call psgw
.nn:    ld a,(mixv)
        ld c,a
        ld a,7
        jp psgw

; chtick: IX = channel state, C = channel
chtick: ld a,c
        ld (chn),a
        ld a,(ix+0)
        or a
        jr nz,.on
        ld a,c
        cp 2
        jp z,hum
        ld a,(gstate)           ; idle A and B drone in the tunnel
        cp GS_TRANSIT
        jp z,tdrone
        ld a,c
        add a,8                 ; idle: volume 0
        ld c,0
        jp psgw
.on:    dec (ix+0)
        ld l,(ix+1)
        ld h,(ix+2)
        ld a,h
        or l
        jr z,.nt
        call tone
        ld l,(ix+1)             ; sweep, kept in 1..#FFF
        ld h,(ix+2)
        ld e,(ix+3)
        ld d,(ix+4)
        add hl,de
        bit 7,h
        jr nz,.lo
        ld a,h
        cp #10
        jr c,.ps
        ld hl,#FFF
        jr .ps
.lo:    ld hl,1
.ps:    ld a,h
        or l
        jr nz,.p2
        inc l
.p2:    ld (ix+1),l
        ld (ix+2),h
.nt:    ld a,(ix+7)             ; noise
        or a
        jr z,.nn
        ld (noisev),a
        add a,(ix+8)
        cp 32
        jr c,.n1
        ld a,31
.n1:    or a
        jr nz,.n2
        inc a
.n2:    ld (ix+7),a
        ld a,(chn)
        add a,3
        call bitm
        cpl
        ld hl,mixv
        and (hl)
        ld (hl),a
.nn:    ld a,(ix+5)             ; volume
        rrca
        rrca
        rrca
        rrca
        and 15
        ld c,a
        ld a,(chn)
        add a,8
        call psgw
        ld a,(ix+5)
        sub (ix+6)
        jr nc,.v
        xor a
.v:     ld (ix+5),a
        ret

; tone: HL = period on channel (chn), tone enabled in the mixer
tone:   ld a,(chn)
        add a,a
        push hl
        ld c,l
        call psgw
        pop hl
        ld a,(chn)
        add a,a
        inc a
        ld c,h
        call psgw
        ld a,(chn)
        call bitm
        cpl
        ld hl,mixv
        and (hl)
        ld (hl),a
        ret

; tdrone: idle channel C (A or B) in the tunnel: two low tones a semitone
; apart, wavering against each other
tdrone: ld a,(tnt)
        add a,a
        add a,a                 ; one waver per 64 ticks
        bit 0,c
        jr z,.a
        add a,128               ; B in the opposite phase
.a:     ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        sra a
        sra a
        sra a                   ; +-16
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld hl,#25C              ; 104 Hz
        bit 0,c
        jr z,.b
        ld hl,#280              ; 98 Hz
.b:     add hl,de
        call tone
        ld c,12                 ; as loud as the game, under the horn
        ld a,(chn)
        add a,8
        jp psgw

; thorn: channel C in the tunnel: a horn blast every 64 ticks, alternately
; a tritone apart, sinking; its tone buzzes against the hardware envelope,
; which runs a little out of tune with it
thorn:  ld hl,tnt
        inc (hl)
        ld b,(hl)
        ld a,b
        and 63
        cp 30
        jr nc,.q
        ld e,a                  ; E = tick of the blast
        ld d,0
        ld hl,#1A0
        bit 6,b
        jr z,.p
        ld hl,#128
.p:     add hl,de
        add hl,de
        push de
        push hl
        call tone
        pop hl
        ld b,4                  ; envelope period = tone period / 16 + 1
.d:     srl h
        rr l
        djnz .d
        inc l
        ld c,l
        ld a,11
        call psgw
        ld c,0
        ld a,12
        call psgw
        pop de
        ld a,e
        or a
        jr nz,.v
        ld c,#0C                ; repeating ramp; writing it restarts it
        ld a,13
        call psgw
.v:     ld c,16                 ; volume from the envelope
        jr .w
.q:     ld c,0
.w:     ld a,10
        jp psgw

; hum: engine sound on channel C while it is free
hum:    ld a,(gstate)
        cp GS_TRANSIT
        jr z,thorn
        cp GS_PLAY
        jr nz,.off
        ld hl,(pspeed)
        bit 7,h
        call nz,neghl
        ld a,h                  ; 0..36 units per tick
        srl a
        srl a
        add a,2                 ; volume 2..8
        cp 8
        jr c,.v
        ld a,8
.v:     ld (.vv+1),a
        ld a,h                  ; the pitch rises with speed
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,#3C0
        or a
        sbc hl,de
        call tone
.vv:    ld c,0
        ld a,10
        jp psgw
.off:   ld a,10
        ld c,0
        jp psgw

; bitm: A = 1 << A
bitm:   ld b,a
        ld a,1
        inc b
.l:     dec b
        ret z
        add a,a
        jr .l

; sfx_play: HL = effect (channel, then 10 bytes of channel state)
sfx_play:
        push iy
        ld a,(hl)
        inc hl
        ld c,a
        add a,a
        ld b,a
        add a,a
        add a,a
        add a,b
        ld e,a
        ld d,0
        ld iy,SNDCH
        add iy,de
        ld a,(iy+0)
        or a
        jr z,.go
        push hl
        ld de,9
        add hl,de
        ld a,(hl)
        pop hl
        cp (iy+9)
        jr c,.no
.go:    push iy
        pop de
        ld bc,10
        di
        ldir
        ei
.no:    pop iy
        ret

sfx_shot:
        ld hl,SFXD_SHOT
        jp sfx_play
sfx_bolt:
        ld hl,SFXD_BOLT
        jp sfx_play
sfx_boom:
        ld hl,SFXD_BOOM
        jp sfx_play
sfx_hit:
        ld hl,SFXD_HIT
        jp sfx_play
sfx_alarm:
        ld hl,SFXD_ALARM
        jp sfx_play
sfx_gate:
        ld hl,SFXD_GATE
        jp sfx_play

;            ch len period    step      vol  dvol noise dn prio
SFXD_SHOT:  db 0, 11, #38,#00, #16,#00, #F0, #16, 0,    0, 5
SFXD_BOLT:  db 2, 18, #C0,#01, #EC,#FF, #C0, #0A, 0,    0, 3
SFXD_BOOM:  db 1, 44, #00,#08, #18,#00, #F8, #05, 5,    0, 6
SFXD_HIT:   db 1, 60, #80,#04, #20,#00, #F8, #04, 1,    0, 9
SFXD_ALARM: db 2, 6,  #50,#00, #00,#00, #D0, #10, 0,    0, 7
SFXD_GATE:  db 0, 40, #00,#02, #F8,#FF, #E0, #05, 0,    0, 8

; ---------------------------------------------------------------- music
; title tune: A = bass, B = chord arpeggio, C = melody; one row per eighth note
MUSTEP  equ 10              ; ticks per row
mtick:  db 0
mrow:   dw MUSIC
mmel:   dw 0
mvol:   db 0
mbas:   dw 0
mbvol:  db 0
mchord: db 0
marp:   db 0
mtk:    db 0
ARPINT: db 24,27,31, 24,28,31   ; minor, major: root + 2 octaves + 0/3(4)/7

music_on:
        ld hl,MUSIC
        ld (mrow),hl
        xor a
        ld (mtick),a
        ld (mvol),a
        ld (mbvol),a
        ld (mchord),a
        inc a
        ld (musicon),a
        ret

music_off:
        xor a
        ld (musicon),a
        ld hl,SNDCH             ; all effects off
        ld b,30
.c:     ld (hl),a
        inc hl
        djnz .c
        ld a,8
        ld c,0
        call psgw
        ld a,9
        ld c,0
        call psgw
        ld a,10
        ld c,0
        jp psgw

music_tick:
        ld hl,mtk
        inc (hl)
        ld a,(mtick)
        or a
        jr nz,.run
        call mread
        ld a,MUSTEP
.run:   dec a
        ld (mtick),a
        ld a,(mtk)              ; melody decays to a sustain level, bass faster
        and 1
        jr nz,.e1
        ld a,(mvol)
        cp 8
        jr c,.e1
        dec a
        ld (mvol),a
.e1:    ld a,(mbvol)
        cp 6
        jr c,.e2
        dec a
        ld (mbvol),a
.e2:    ld a,(mtk)              ; arpeggio: next chord tone every 2 ticks
        and 1
        jr nz,.e3
        ld a,(marp)
        inc a
        cp 3
        jr c,.a1
        xor a
.a1:    ld (marp),a
.e3:    ld hl,(mbas)
        ld a,0
        call mper
        ld a,(mchord)           ; arpeggio note
        and #7F
        ld c,a
        ld a,(mchord)
        rlca
        and 1
        ld b,a
        add a,a
        add a,b                 ; 0 or 3
        ld b,a
        ld a,(marp)
        add a,b
        ld e,a
        ld d,0
        ld hl,ARPINT
        add hl,de
        ld a,(hl)
        add a,c
        call nper
        ld a,1
        call mper
        ld hl,(mmel)
        ld a,2
        call mper
        ld a,(mbvol)
        ld c,a
        ld a,8
        call psgw
        ld a,(mchord)
        or a
        jr z,.v
        ld a,7
.v:     ld c,a
        ld a,9
        call psgw
        ld a,(mvol)
        ld c,a
        ld a,10
        call psgw
        ld a,7
        ld c,#38                ; three tones, no noise
        jp psgw

; mper: period HL on channel A
mper:   add a,a
        push af
        push hl
        ld c,l
        call psgw
        pop hl
        pop af
        inc a
        ld c,h
        jp psgw

; nper: HL = period of note A
nper:   add a,a
        ld l,a
        ld h,0
        ld de,NOTETAB
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

mread:  ld hl,(mrow)
        ld a,(hl)
        cp #FF
        jr nz,.r
        ld hl,MUSIC
        ld a,(hl)
.r:     or a                    ; melody: 0 hold, 1 off
        jr z,.m0
        cp 1
        jr z,.mo
        push hl
        call nper
        ld (mmel),hl
        pop hl
        ld a,13
        ld (mvol),a
        jr .m0
.mo:    xor a
        ld (mvol),a
.m0:    inc hl
        ld a,(hl)               ; bass
        or a
        jr z,.b0
        push hl
        call nper
        ld (mbas),hl
        pop hl
        ld a,12
        ld (mbvol),a
.b0:    inc hl
        ld a,(hl)               ; chord
        or a
        jr z,.c0
        ld (mchord),a
.c0:    inc hl
        ld (mrow),hl
        ret
