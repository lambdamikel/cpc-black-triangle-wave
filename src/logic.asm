; ------------------------------------------------------------------ logic.asm
; Behaviour of the flying objects, the player's gun, waves and scoring.

T_EXPL  equ 4

SHOTSPD equ 100             ; units per tick
SHOTLIFE equ 60
FIREDLY equ 9               ; ticks between shots
MAXSHOTS equ 2
BOLTLIFE equ 150
HITR    equ 110             ; bolt radius against the player
DRONER  equ 190             ; shot radius against a drone
EXPLEN  equ 32              ; explosion ticks

GS_TITLE equ 0
GS_PLAY  equ 1
GS_OVER  equ 2
GS_GATE  equ 3
GS_TRANSIT equ 4

gstate: db GS_PLAY
score:  ds 3                ; BCD, low byte first
hiscore: db #00,#50,#00
ships:  db 3
sector: db 1
kills:  db 0                ; drones destroyed in this sector
quota:  db 6                ; drones to destroy in this sector
alive:  db 0                ; drones in the air
spawncd: db 0
invul:  db 0                ; ticks without damage after a hit
shield: db 30               ; hits the ship can still take
shmax:  db 30               ; a full shield (by difficulty, see setlevel)
rockd:  db 8                ; what a homing rocket takes off the shield
seekpass: db 0              ; 1: rockets fly past spires
flash:  db 0                ; palette flash ticks
flashc: db 0                ; flash colour (gate array byte)
firecd: db 0
hudchg: db #FF              ; bit 0 score, 1 ships, 2 sector/targets, 3 shield

tdx:    dw 0
tdy:    dw 0
tax:    dw 0
tay:    dw 0
tdist:  dw 0
tbear:  db 0
dvang:  db 0
dvspd:  db 0
phx:    dw 0
phy:    dw 0

; ---------------------------------------------------------------- per tick
T_SEEK  equ 5               ; homing rocket
T_MINE  equ 6               ; tunnel mine
MINER   equ 140             ; mine radius against the player
MINEXMIN equ 30*1024+512+112+90 ; mines drift between the tunnel walls
MINEXMAX equ 34*1024+512-112-90
SEEKSPD equ 42
SEEKR   equ 150             ; seeker radius against the player and shots
TRLEN   equ 32              ; transit length in cells

seektm: dw 0                ; ticks until a seeker is launched
seekon: db 0
overtm: db 0
gatex:  db 0                ; the gate's middle cell
gatey:  db 0
GATEOBJ: ds OSIZE           ; gate position for the radar
trrows: db 0
trlast: db 0
bonus:  dw 0                ; BCD
firelast: db 0
fade:   db 0                ; ticks of fading in from white
tlevel: db 1                ; difficulty: 0 beginner, 1 normal, 2 hard
tphase: db 0                ; tunnel colour cycle (0-2)
tsub:   db 0

logic:  ld hl,msgtm             ; banner time
        ld a,(hl)
        or a
        jr z,.m
        dec (hl)
.m:     call trtick             ; the thing in the sky
        ld a,(gstate)
        cp GS_TITLE
        jr z,.n
        ld a,(KEYS+8)           ; ESC: abandon the game
        bit 2,a
        jp z,totitle
        ld a,(gstate)
.n:     cp GS_PLAY
        jr z,lplay
        cp GS_GATE
        jr z,lgate
        cp GS_TRANSIT
        jp z,ltransit
        cp GS_OVER
        jp z,lover
        jp ltitle

lcommon:
        ld a,(fade)
        or a
        jr z,.f
        dec a
        ld (fade),a
.f:     call pfire
        call otick
        ld a,(invul)
        or a
        jr z,.i
        dec a
        ld (invul),a
.i:     ld a,(flash)
        or a
        ret z
        dec a
        ld (flash),a
        ret

lplay:  call lcommon
        ld a,(ships)
        or a
        jp z,gameover
        call spawn
        call seektimer
        ld a,(kills)            ; quota met and the sky clear: open the gate
        ld hl,quota
        cp (hl)
        ret c
        ld a,(alive)
        or a
        ret nz
        jp opengate

lgate:  call lcommon
        ld a,(ships)
        or a
        jp z,gameover
        ld a,(frames)           ; the gate's alarm pulse
        and 31
        call z,sfx_gate
        ld a,(px+1)             ; in the gate?
        rrca
        rrca
        and 63
        ld hl,gatex
        cp (hl)
        ret nz
        ld a,(py+1)
        rrca
        rrca
        and 63
        ld hl,gatey
        cp (hl)
        ret nz
        jp starttransit

lover:  call otick
        ld a,(flash)
        or a
        jr z,.f
        dec a
        ld (flash),a
.f:     ld hl,overtm
        dec (hl)
        ret nz
        jp totitle

ltitle: ld a,(input)            ; keys pressed now, not before:
        and #1C
        ld hl,firelast
        ld c,(hl)
        ld (hl),a
        ld b,a
        ld a,c
        cpl
        and b
        ret z
        bit 4,a                 ; fire starts a game
        jp nz,startgame
        ld hl,tlevel            ; left/right: difficulty
        bit 2,a
        jr z,.r
        ld a,(hl)
        or a
        ret z
        dec (hl)
        jp hud_tlevel
.r:     ld a,(hl)
        cp 2
        ret z
        inc (hl)
        jp hud_tlevel

; per difficulty: beginner, normal, hard
LVSHIPS: db 3,3,2
LVSHLD:  db 30,12,5          ; the shield
LVROCK:  db 8,6,6            ; what a rocket takes off it
LVSSPD:  db 42,46,50         ; rocket speed (player: 36 ahead, 16 back)
LVTURN:  db 8,10,12          ; rocket turn per steering step (every 2nd tick)
LVPASS:  db 1,1,1            ; rockets fly past spires (all levels)

; setlevel: the difficulty's numbers, at the start of a game
setlevel:
        ld hl,LVSHIPS
        call lvget
        ld (ships),a
        ld hl,LVSHLD
        call lvget
        ld (shmax),a
        ld hl,LVROCK
        call lvget
        ld (rockd),a
        ld hl,LVPASS
        call lvget
        ld (seekpass),a
        ld hl,LVSSPD
        call lvget
        ld (seek_tick.sp+1),a
        ld hl,LVTURN
        call lvget
        ld (seek_tick.tq+1),a
        inc a
        ld (seek_tick.tp+1),a
        neg
        inc a
        ld (seek_tick.tn+1),a
        ld (seek_tick.to+1),a
        ret

; lvget: A = the byte at HL for this difficulty
lvget:  ld a,(tlevel)
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     ld a,(hl)
        ret

; seektimer: launch a seeker when the player takes too long
seektimer:
        ld a,(seekon)
        or a
        ret nz
        ld hl,(seektm)
        dec hl
        ld (seektm),hl
        ld a,h
        or l
        ret nz
        call resetseek
        jp launchseeker

resetseek:
        ld a,(sector)           ; 32 s - 3 s per sector, at least 14 s
        ld b,a
        ld hl,1750
        ld de,150
.l:     or a
        sbc hl,de
        djnz .l
        ld de,700
        push hl
        or a
        sbc hl,de
        pop hl
        jr nc,.s
        ld hl,700
.s:     ld (seektm),hl
        ret

; launchseeker: a rocket 6000 units behind the player, flying his way
launchseeker:
        call newrocket
        ret c
        ld a,(pang+1)
        ld (ix+O_A),a
        add a,128
        ld c,47
        jp placeat

; newrocket: IX = a new rocket (position still to set), carry if no room
newrocket:
        call oalloc
        ret c
        ld hl,seekon
        inc (hl)
        ld (ix+O_TYPE),T_SEEK
        ld (ix+O_T),0
        ld (ix+O_ST),0
        ld (ix+O_H),EYE
        call sfx_alarm
        or a
        ret

; placeat: object IX = player position + 127*C units in direction A
placeat:
        ld (dvang),a
        ld a,c
        ld (dvspd),a
        call atplayer
        ld a,(dvang)
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld hl,dvspd
        ld e,(hl)
        call smul               ; 2 * sin * C
        sra h                   ; sin * C: distance 127 * C
        rr l
        ld e,(ix+O_X+1)
        ld d,(ix+O_X+2)
        add hl,de
        ld (ix+O_X+1),l
        ld (ix+O_X+2),h
        ld a,(dvang)
        add a,64
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld hl,dvspd
        ld e,(hl)
        call smul
        sra h
        rr l
        ld e,(ix+O_Y+1)
        ld d,(ix+O_Y+2)
        add hl,de
        ld (ix+O_Y+1),l
        ld (ix+O_Y+2),h
        ret

; seek_tick: home in on the player; dies on spires, after 30 s, or when shot
seek_tick:
        inc (ix+O_T)
        jr nz,.t
        inc (ix+O_ST)
        ld a,(ix+O_ST)
        cp 6
        jp nc,seekdie           ; ~30 s
.t:     ld a,(ix+O_T)
        and 15
        call z,sfx_alarm
        ld a,(ix+O_T)           ; steer every 2nd tick
        rra
        jr c,.fly
        call tobearing          ; turn and speed: set by setlevel
        sub (ix+O_A)
        jp m,.tl
.tp:    cp 9
        jr c,.ta
.tq:    ld a,8
        jr .ta
.tl:
.tn:    cp -8
        jr nc,.ta
.to:    ld a,-8
.ta:    add a,(ix+O_A)
        ld (ix+O_A),a
.sp:    ld c,SEEKSPD
        call dirvec
        ld (ix+O_VX),l
        ld (ix+O_VX+1),h
        ld (ix+O_VY),e
        ld (ix+O_VY+1),d
.fly:   call omove
        ld a,(seekpass)
        or a
        jr nz,.np
        call ohitspire
        jr c,seekdie
.np:    ld de,SEEKR             ; reached the player?
        call nearplayer
        ret nc
        call seekdie
        ld a,(rockd)
        jp damage

seekdie:
        ld a,(seekon)
        or a
        jr z,.z
        dec a
        ld (seekon),a
.z:
        ld (ix+O_TYPE),T_EXPL
        ld (ix+O_T),8
        jp sfx_boom

; ---------------------------------------------------------------- the gate
; opengate: two posts across the player's path, 5 cells ahead
opengate:
        ld a,GS_GATE
        ld (gstate),a
        ld a,(pang+1)
        ld c,40
        ld ix,GATEOBJ
        call placeat
        ld a,(ix+O_X+2)
        rrca
        rrca
        and 63
        ld (gatex),a
        ld a,(ix+O_Y+2)
        rrca
        rrca
        and 63
        ld (gatey),a
        ld a,(gatex)            ; GATEOBJ = the gate cell's centre
        add a,a
        add a,a
        add a,2
        ld (ix+O_X+2),a
        xor a
        ld (ix+O_X+1),a
        ld a,(gatey)
        add a,a
        add a,a
        add a,2
        ld (ix+O_Y+2),a
        xor a
        ld (ix+O_Y+1),a
        ld a,(gatey)            ; clear 5 x 5 cells
        sub 2
        ld e,a
        ld c,5
.cy:    ld a,(gatex)
        sub 2
        ld d,a
        ld b,5
.cx:    push bc
        push de
        xor a
        call mapset
        pop de
        pop bc
        inc d
        djnz .cx
        inc e
        dec c
        jr nz,.cy
        ld a,(gatex)            ; posts across the heading
        ld d,a
        ld a,(gatey)
        ld e,a
        ld a,(pang+1)
        add a,32
        and 64
        jr nz,.ew
        dec d                   ; heading north/south: posts west and east
        push de
        ld a,5
        call mapset
        pop de
        inc d
        inc d
        ld a,5
        call mapset
        jr .snd
.ew:    dec e                   ; heading east/west: posts south and north
        push de
        ld a,5
        call mapset
        pop de
        inc e
        inc e
        ld a,5
        call mapset
.snd:   call launchseeker       ; ... and something to hurry him
        call hud_labels
        ld a,4
        ld hl,hudchg
        or (hl)
        ld (hl),a
        jp sfx_gate

; ---------------------------------------------------------------- transit
starttransit:
        ld a,GS_TRANSIT
        ld (gstate),a
        call oclear
        xor a
        ld (alive),a
        ld (seekon),a
        ld a,TRLEN
        ld (trrows),a
        ld hl,#5000
        ld (bonus),hl
        call gencorridor
        call trioff
        call msgsector
        ld a,24
        ld (fade),a
        call hud_labels
        call sfx_gate
        ld a,#FF
        ld (hudchg),a
        ret

ltransit:
        call lcommon
        ld hl,tsub              ; ground bands roll every 3 ticks
        inc (hl)
        ld a,(hl)
        cp 3
        jr c,.c
        ld (hl),0
        ld a,(tphase)
        add a,2
        cp 3
        jr c,.c0
        sub 3
.c0:    ld (tphase),a
.c:     ld a,(py+1)             ; count the cells passed
        rrca
        rrca
        and 63
        ld hl,trlast
        cp (hl)
        ret z
        ld (hl),a
        ld hl,trrows
        dec (hl)
        ld a,(hl)
        cp 8                    ; mines, none near the end
        jr c,.nm
        ld a,(tlevel)
        or a
        jr nz,.nl
        call rnd                ; easy: every 2nd cell
        and 1
        call z,spawnmine
        jr .nm
.nl:    dec a
        jr nz,.hd
        call rnd                ; normal: 3 cells in 4, a second from sector 3
        and 3
        call nz,spawnmine
        jr .n3
.hd:    call spawnmine          ; hard: every cell, often two
        call rnd
        and 1
        call z,spawnmine
.n3:    ld a,(sector)
        cp 3
        call nc,spawnmine
.nm:    ld a,(trrows)
        or a
        ret nz
        ld de,(bonus)           ; through: bonus, next sector
        ld a,e
        ld e,d
        call addscore
        ld hl,sector
        inc (hl)
        call newsector
        jp sfx_gate

DRIFTMAX: db 2,4,6

; spawnmine: a mine 6000 units ahead somewhere in the lane, drifting sideways
spawnmine:
        call oalloc
        ret c
        ld (ix+O_TYPE),T_MINE
        xor a
        ld (ix+O_X),a
        ld (ix+O_Y),a
        ld (ix+O_VY),a
        ld (ix+O_VY+1),a
        call rnd                ; x = lane centre +-768
        sub 128
        ld e,3
        call smul
        ld de,32*1024+512
        add hl,de
        ld (ix+O_X+1),l
        ld (ix+O_X+2),h
        ld hl,(py)
        ld de,6000
        add hl,de
        ld (ix+O_Y+1),l
        ld (ix+O_Y+2),h
        ld a,(tlevel)           ; drift: up to sector+level units per tick
        ld e,a
        ld d,0
        ld hl,DRIFTMAX
        add hl,de
        ld a,(sector)
        add a,e
        cp (hl)
        jr c,.d
        ld a,(hl)
.d:     ld e,a
        call rnd
        sub 128
        call smul
        ld (ix+O_VX),l
        ld (ix+O_VX+1),h
        call rnd
        and 63
        add a,110
        ld (ix+O_H),a
        ret

; mine_tick: drift between the walls; touch one and it goes off
mine_tick:
        call omove
        ld l,(ix+O_X+1)
        ld h,(ix+O_X+2)
        ld de,MINEXMIN
        or a
        sbc hl,de
        jr nc,.m1
        bit 7,(ix+O_VX+1)       ; at the left wall: drift right
        jr z,.ok
        jr .flip
.m1:    ld l,(ix+O_X+1)
        ld h,(ix+O_X+2)
        ld de,MINEXMAX
        or a
        sbc hl,de
        jr c,.ok
        bit 7,(ix+O_VX+1)       ; at the right wall: drift left
        jr nz,.ok
.flip:  ld l,(ix+O_VX)
        ld h,(ix+O_VX+1)
        call neghl
        ld (ix+O_VX),l
        ld (ix+O_VX+1),h
.ok:    ld l,(ix+O_Y+1)         ; passed: gone
        ld h,(ix+O_Y+2)
        ld de,(py)
        or a
        sbc hl,de
        bit 7,h
        jr z,.ah
        ld de,1200
        add hl,de
        jp nc,ofree
.ah:    ld de,MINER
        call nearplayer
        ret nc
        ld (ix+O_TYPE),T_EXPL
        ld (ix+O_T),6
        xor a
        ld (invul),a
        jp transit_bump

; transit_bump: hit an obstacle in the corridor: -1000 bonus
transit_bump:
        ld a,(invul)
        or a
        ret nz
        ld a,25
        ld (invul),a
        ld a,6
        ld (flash),a
        ld a,#4C
        ld (flashc),a
        ld a,(tlevel)           ; easy: 500, else 1000
        or a
        ld a,(bonus+1)
        jr nz,.p
        sub #05
        daa
        jr .q
.p:     sub #10
        daa
.q:
        jr nc,.b
        xor a
.b:     ld (bonus+1),a
        ld a,4
        ld hl,hudchg
        or (hl)
        ld (hl),a
        jp sfx_hit

; ---------------------------------------------------------------- game over
gameover:
        ld a,GS_OVER
        ld (gstate),a
        ld a,250
        ld (overtm),a
        ld a,20
        ld (flash),a
        ld a,#4C
        ld (flashc),a
        ld hl,hiscore+2         ; new high score?
        ld de,score+2
        ld b,3
.c:     ld a,(de)
        cp (hl)
        jr c,.no
        jr nz,.yes
        dec hl
        dec de
        djnz .c
        jr .no
.yes:   ld hl,score
        ld de,hiscore
        ld bc,3
        ldir
.no:    call hud_over
        jp sfx_boom

; otick: one step of every object
otick:  ld ix,OBJS
        ld b,NOBJ
.o:     push bc
        ld a,(ix+O_TYPE)
        or a
        jr z,.n
        dec a
        add a,a
        ld e,a
        ld d,0
        ld hl,OTICKS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call jphl
.n:     pop bc
        ld de,OSIZE
        add ix,de
        djnz .o
        ret
jphl:   jp (hl)
OTICKS: dw drone_tick, bolt_tick, shot_tick, expl_tick, seek_tick, mine_tick

ofree:  ld (ix+O_TYPE),0
        ret

; omove: position += velocity
omove:  ld l,(ix+O_VX)
        ld h,(ix+O_VX+1)
        push ix
        pop de
        inc de
        inc de
        push de
        call addpos
        pop de
        inc de
        inc de
        inc de
        ld l,(ix+O_VY)
        ld h,(ix+O_VY+1)
        jp addpos

; ---------------------------------------------------------------- player gun
pfire:  ld a,(firecd)
        or a
        jr z,.f
        dec a
        ld (firecd),a
        ret
.f:     ld a,(input)
        bit 4,a
        ret z
        ld c,0                  ; shots in the air
        ld hl,OBJS
        ld de,OSIZE
        ld b,NOBJ
.c:     ld a,(hl)
        cp T_SHOT
        jr nz,.c1
        inc c
.c1:    add hl,de
        djnz .c
        ld a,c
        cp MAXSHOTS
        ret nc
        call oalloc
        ret c
        ld a,FIREDLY
        ld (firecd),a
        ld (ix+O_TYPE),T_SHOT
        ld (ix+O_T),SHOTLIFE
        ld (ix+O_H),110
        call atplayer
        ld a,(pang+1)
        ld c,SHOTSPD
        call dirvec
        ld (ix+O_VX),l
        ld (ix+O_VX+1),h
        ld (ix+O_VY),e
        ld (ix+O_VY+1),d
        call omove              ; start a little ahead
        jp sfx_shot

; atplayer: object position = player position
atplayer:
        ld a,(pxf)
        ld (ix+O_X),a
        ld hl,(px)
        ld (ix+O_X+1),l
        ld (ix+O_X+2),h
        ld a,(pyf)
        ld (ix+O_Y),a
        ld hl,(py)
        ld (ix+O_Y+1),l
        ld (ix+O_Y+2),h
        ret

; ---------------------------------------------------------------- shots
shot_tick:
        dec (ix+O_T)
        jp z,ofree
        call omove
        call ohitspire
        jp c,ofree
        ld iy,OBJS              ; against the drones
        ld b,NOBJ
.l:     ld a,(iy+O_TYPE)
        cp T_DRONE
        jr z,.dr
        cp T_MINE
        jr z,.dr
        cp T_SEEK
        jr nz,.n
.dr:    ld l,(ix+O_X+1)
        ld h,(ix+O_X+2)
        ld e,(iy+O_X+1)
        ld d,(iy+O_X+2)
        or a
        sbc hl,de
        call absw
        ld de,DRONER
        or a
        sbc hl,de
        jr nc,.n
        ld l,(ix+O_Y+1)
        ld h,(ix+O_Y+2)
        ld e,(iy+O_Y+1)
        ld d,(iy+O_Y+2)
        or a
        sbc hl,de
        call absw
        ld de,DRONER
        or a
        sbc hl,de
        jr nc,.n
        ld a,(iy+O_TYPE)
        cp T_SEEK
        jr z,.sk
        cp T_MINE
        jr z,.mn
        call drone_kill
        jp ofree
.mn:    ld (iy+O_TYPE),T_EXPL   ; a mine: 100 points
        ld (iy+O_T),6
        ld a,#00
        ld e,#01
        call addscore
        call sfx_boom
        jp ofree
.sk:    push ix                 ; the seeker: 500 points
        push iy
        pop ix
        call seekdie
        pop ix
        ld a,#00
        ld e,#05
        call addscore
        jp ofree
.n:     ld de,OSIZE
        add iy,de
        dec b
        jp nz,.l
        ret

; drone_kill: IY = drone -> explosion, score
drone_kill:
        call resetseek
        ld (iy+O_TYPE),T_EXPL
        ld (iy+O_T),0
        ld hl,alive
        dec (hl)
        ld hl,kills
        inc (hl)
        ld a,(sector)           ; 250 points per sector
        ld b,a
.s:     push bc
        ld a,#50
        ld e,#02
        call addscore
        pop bc
        djnz .s
        ld a,3
        ld (flash),a
        ld a,#4B                ; white
        ld (flashc),a
        ld a,4
        ld hl,hudchg
        or (hl)
        ld (hl),a
        jp sfx_boom

; addscore: score += E A (BCD: E = hundreds/thousands... A = units/tens)
addscore:
        ld hl,score
        add a,(hl)
        daa
        ld (hl),a
        inc hl
        ld a,e
        adc a,(hl)
        daa
        ld (hl),a
        inc hl
        ld a,0
        adc a,(hl)
        daa
        ld (hl),a
        ld hl,hudchg
        set 0,(hl)
        ret

; ---------------------------------------------------------------- bolts
bolt_tick:
        dec (ix+O_T)
        jp z,ofree
        call omove
        call ohitspire
        jp c,ofree
        ld de,HITR
        call nearplayer
        ret nc
        call ofree
        ; fall into player_hit

player_hit:
        ld a,1                  ; a bolt takes one off the shield
; damage: the shield takes A; when it cannot, the ship is lost
damage: ld c,a
        ld a,(invul)
        or a
        ret nz
        ld a,(shield)
        sub c
        jr c,.lost
        ld (shield),a
        ld a,12                 ; a short orange flash
        ld (invul),a
        ld a,4
        ld (flash),a
        ld a,#4E
        ld (flashc),a
        ld hl,hudchg
        set 3,(hl)
        jp sfx_hit
.lost:  ld a,(shmax)            ; the next ship's shield is full
        ld (shield),a
        ld hl,hudchg
        set 3,(hl)
        ld a,100
        ld (invul),a
        ld a,14
        ld (flash),a
        ld a,#4C                ; bright red
        ld (flashc),a
        ld a,(ships)
        or a
        jr z,.s
        dec a
        ld (ships),a
.s:     ld hl,hudchg
        set 1,(hl)
        jp sfx_hit

; ---------------------------------------------------------------- explosions
expl_tick:
        inc (ix+O_T)
        ld a,(ix+O_T)
        cp EXPLEN
        jp nc,ofree
        ret

; ---------------------------------------------------------------- drones
; O_A heading, O_B speed (units/tick), O_T timer (fires at 0), O_ST bit 0 circling side
drone_tick:
        dec (ix+O_T)            ; steer every 4th tick, otherwise just fly on
        ld a,(ix+O_T)
        and 3
        jp nz,.fly
        call tobearing          ; bearing and distance to the player
        ld c,a
        ld hl,(tdist)
        ld de,1500
        or a
        sbc hl,de
        jr nc,.n1
        ld a,c                  ; too close: away
        add a,128
        jr .turn
.n1:    ld hl,(tdist)
        ld de,3400
        or a
        sbc hl,de
        ld a,c
        jr nc,.turn             ; far: straight at him
        bit 0,(ix+O_ST)         ; in range: circle him
        jr z,.cl
        add a,72
        jr .turn
.cl:    sub 72
.turn:  sub (ix+O_A)            ; turn towards the wanted heading (12 per 4 ticks)
        jp m,.tl
        cp 13
        jr c,.ta
        ld a,12
        jr .ta
.tl:    cp -12
        jr nc,.ta
        ld a,-12
.ta:    add a,(ix+O_A)
        ld (ix+O_A),a
        ld c,(ix+O_B)
        call dirvec
        ld (ix+O_VX),l
        ld (ix+O_VX+1),h
        ld (ix+O_VY),e
        ld (ix+O_VY+1),d
        ld a,(ix+O_T)           ; time to fire? (bearing and distance are fresh)
        or a
        call z,dronefire
.fly:   call omove
        ld a,(frames)           ; hover: height 148..212
        add a,(ix+O_ST)
        add a,a
        add a,a
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        sra a
        sra a
        add a,180
        ld (ix+O_H),a
        ret

; dronefire: drone IX fires a bolt at the player (tbear, tdist)
dronefire:
        call rnd
        and 60                  ; next shot in 52..112 ticks (a multiple of 4)
        add a,52
        ld (ix+O_T),a
        call rnd                ; sometimes change the circling side
        and 3
        jr nz,.f0
        ld a,(ix+O_ST)
        xor 1
        ld (ix+O_ST),a
.f0:    ld hl,(tdist)
        ld de,5500
        or a
        sbc hl,de
        ret nc
        push ix
        pop iy
        ld a,(sector)           ; now and then a rocket: 1 in 16 in
        cp 2                    ; sector 1, then 3 in 16
        ld c,1
        jr c,.ch
        ld c,3
.ch:    call rnd
        and 15
        cp c
        jr nc,.bolt
        ld a,(sector)           ; (two at a time from sector 4)
        cp 4
        ld a,1
        jr c,.rm
        inc a
.rm:    ld hl,seekon
        cp (hl)
        jr z,.bolt
        jr c,.bolt
        call newrocket
        jr c,.back
        ld a,(tbear)
        ld (ix+O_A),a
        ld a,(iy+O_X+1)
        ld (ix+O_X+1),a
        ld a,(iy+O_X+2)
        ld (ix+O_X+2),a
        ld a,(iy+O_Y+1)
        ld (ix+O_Y+1),a
        ld a,(iy+O_Y+2)
        ld (ix+O_Y+2),a
.back:  push iy
        pop ix
        ret
.bolt:  call oalloc
        jr nc,.fb
        push iy                 ; no free object: IX back to the drone
        pop ix
        ret
.fb:    ld (ix+O_TYPE),T_BOLT
        ld (ix+O_T),BOLTLIFE
        ld (ix+O_H),150
        ld a,(iy+O_X)
        ld (ix+O_X),a
        ld a,(iy+O_X+1)
        ld (ix+O_X+1),a
        ld a,(iy+O_X+2)
        ld (ix+O_X+2),a
        ld a,(iy+O_Y)
        ld (ix+O_Y),a
        ld a,(iy+O_Y+1)
        ld (ix+O_Y+1),a
        ld a,(iy+O_Y+2)
        ld (ix+O_Y+2),a
        ld a,(sector)
        add a,a
        add a,a
        add a,38
        cp 70
        jr c,.bs
        ld a,70
.bs:    ld c,a
        call rnd                ; aim spread +-4
        and 7
        sub 4
        ld b,a
        ld a,(tbear)
        add a,b
        call dirvec
        ld (ix+O_VX),l
        ld (ix+O_VX+1),h
        ld (ix+O_VY),e
        ld (ix+O_VY+1),d
        push iy
        pop ix
        jp sfx_bolt

; tobearing: A = tbear = bearing from object IX to the player, tdist
tobearing:
        ld hl,(px)
        ld e,(ix+O_X+1)
        ld d,(ix+O_X+2)
        or a
        sbc hl,de
        ld (tdx),hl
        ld hl,(py)
        ld e,(ix+O_Y+1)
        ld d,(ix+O_Y+2)
        or a
        sbc hl,de
        ld (tdy),hl
        call atan2w
        ld (tbear),a
        ret

; nearplayer: carry if object IX is within DE of the player (box test)
nearplayer:
        ld (.r1+1),de
        ld (.r2+1),de
        ld l,(ix+O_X+1)
        ld h,(ix+O_X+2)
        ld de,(px)
        or a
        sbc hl,de
        call absw
.r1:    ld de,0
        or a
        sbc hl,de
        ret nc
        ld l,(ix+O_Y+1)
        ld h,(ix+O_Y+2)
        ld de,(py)
        or a
        sbc hl,de
        call absw
.r2:    ld de,0
        or a
        sbc hl,de
        ret

; ---------------------------------------------------------------- waves
; spawn: keep up to 1 (sector 1-2) or 2 drones in the air until the quota is met
spawn:  ld a,(spawncd)
        or a
        jr z,.s
        dec a
        ld (spawncd),a
        ret
.s:     ld a,(kills)
        ld hl,alive
        add a,(hl)
        ld hl,quota
        cp (hl)
        ret nc
        ld a,(sector)
        cp 3
        ld a,1
        jr c,.m
        inc a
.m:     ld hl,alive
        cp (hl)
        ret z
        ret c
        call oalloc
        ret c
        ld a,80
        ld (spawncd),a
        ld hl,alive
        inc (hl)
        ld (ix+O_TYPE),T_DRONE
        ld (ix+O_ST),0
        call rnd
        and 1
        ld (ix+O_ST),a
        ld (ix+O_T),120         ; (a multiple of 4: fires on a steering tick)
        ld a,(sector)
        add a,a
        add a,14
        ld (ix+O_B),a
        ld (ix+O_H),180
        call atplayer           ; 6400 units away in a random direction
        call rnd
        ld (ix+O_A),a           ; initial heading: towards the player
        add a,128
        ld (ix+O_A),a
        sub 128
        ld (dvang),a
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld e,25
        call smul               ; HL = sin * 50
        ld e,(ix+O_X+1)
        ld d,(ix+O_X+2)
        add hl,de
        ld (ix+O_X+1),l
        ld (ix+O_X+2),h
        ld a,(dvang)
        add a,64
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld e,25
        call smul
        ld e,(ix+O_Y+1)
        ld d,(ix+O_Y+2)
        add hl,de
        ld (ix+O_Y+1),l
        ld (ix+O_Y+2),h
        ret

; ---------------------------------------------------------------- helpers
; ohitspire: carry if object IX is inside a spire
ohitspire:
        ld l,(ix+O_X+1)
        ld h,(ix+O_X+2)
        ld e,(ix+O_Y+1)
        ld d,(ix+O_Y+2)
; pointhit: HL = x, DE = y -> carry if inside a spire (spires never cross
; their cell's border, so only the point's own cell matters)
pointhit:
        ld (phx),hl
        ld (phy),de
        ld a,d
        rrca
        rrca
        and 63
        add a,a
        ld l,a
        ld h,hi(MAPROWS)
        ld e,(hl)
        inc l
        ld d,(hl)
        ld a,(phx+1)
        rrca
        rrca
        and 63
        ld l,a
        ld h,0
        add hl,de
        ld a,(hl)
        or a
        ret z
        and 7
        add a,a
        ld c,a
        ld b,0
        ld hl,JX
        add hl,bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(phx)
        call .d
        ret nc
        ld hl,JY
        add hl,bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(phy)
.d:     push hl                 ; carry if |cell centre + jitter - HL| < PYL_W + 16
        ld a,h
        and #FC
        or 2
        ld h,a
        ld l,0
        add hl,de
        pop de
        or a
        sbc hl,de
        call absw
        ld de,PYL_W+16
        or a
        sbc hl,de
        ret

; absw: HL = |HL|
absw:   bit 7,h
        ret z
        jp neghl

; dirvec: A = angle, C = speed (units/tick) -> HL = vx, DE = vy (8.8)
dirvec: ld (dvang),a
        ld a,c
        ld (dvspd),a
        ld a,(dvang)
        add a,64
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld e,c
        call smul
        push hl
        ld a,(dvang)
        ld l,a
        ld h,hi(SINTAB)
        ld a,(hl)
        ld hl,dvspd
        ld e,(hl)
        call smul
        pop de
        ret

; smul: HL = 2 * A * E (A signed, E unsigned)
smul:   or a
        jp p,.p
        neg
        call mul8u
        add hl,hl
        jp neghl
.p:     call mul8u
        add hl,hl
        ret

; atan2w: (tdx, tdy) -> A = angle of the vector (0 = +y, 64 = +x),
; tdist = max + min/2
atan2w: ld hl,(tdx)
        call absw
        ld (tax),hl
        ld hl,(tdy)
        call absw
        ld (tay),hl
        ld de,(tax)
        or a
        sbc hl,de
        jr c,.xb
        ld hl,(tax)
        srl h
        rr l
        ld de,(tay)
        jr .ds
.xb:    ld hl,(tay)
        srl h
        rr l
        ld de,(tax)
.ds:    add hl,de
        ld (tdist),hl
        ld hl,(tax)
        ld de,(tay)
.r:     ld a,h                  ; both down to 7 bits
        or d
        jr nz,.sh
        ld a,l
        or e
        and #80
        jr z,.ok
.sh:    srl h
        rr l
        srl d
        rr e
        jr .r
.ok:    ld a,l
        or e
        ret z
        ld a,l
        cp e
        jr nc,.xge
        ld c,e                  ; ax < ay: atan(ax/ay)
        call div32
        ld l,a
        ld h,0
        ld de,ATANT
        add hl,de
        ld a,(hl)
        jr .q
.xge:   ld c,l                  ; ax >= ay: 64 - atan(ay/ax)
        ld a,e
        call div32
        ld l,a
        ld h,0
        ld de,ATANT
        add hl,de
        ld a,64
        sub (hl)
.q:     ld c,a                  ; quadrant
        ld a,(tdy+1)
        bit 7,a
        jr z,.yp
        ld a,128
        ld b,a
        ld a,(tdx+1)
        bit 7,a
        ld a,b
        jr nz,.q3
        sub c                   ; dx >= 0, dy < 0: 128 - a
        ret
.q3:    add a,c                 ; dx < 0, dy < 0: 128 + a
        ret
.yp:    ld a,(tdx+1)
        bit 7,a
        ld a,c
        ret z                   ; dx >= 0, dy >= 0: a
        neg                     ; dx < 0, dy >= 0: -a
        ret

; div32: A = n * 32 / C (n <= C, C >= 1), 0..31
div32:  ld d,a
        ld e,0
        ld b,5
.l:     sla d
        sla e
        ld a,d
        sub c
        jr c,.n
        ld d,a
        inc e
.n:     djnz .l
        ld a,e
        ret
