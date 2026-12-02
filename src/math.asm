; ------------------------------------------------------------------ math.asm

; mul8u: HL = A * E (unsigned), quarter squares: ab = q(a+b) - q(|a-b|)
; destroys AF, BC, D
mul8u:  ld c,a
        add a,e
        ld l,a
        ld a,hi(SQLO)
        adc a,0
        ld h,a                  ; HL -> q(a+b)
        ld a,c
        sub e
        jr nc,.p
        neg
.p:     ld c,a
        ld b,hi(SQLO)           ; BC -> q(|a-b|)
        ld a,(bc)
        ld d,a
        ld a,(hl)
        sub d
        ld e,a
        inc h                   ; INC keeps the borrow
        inc h
        inc b
        inc b
        ld a,(bc)
        ld d,a
        ld a,(hl)
        sbc a,d
        ld h,a
        ld l,e
        ret

; mul16s8: HL = (HL * A) >> 7, HL signed 16 bit, A signed 8 bit
; destroys AF, BC, DE
mul16s8:
        ld c,a
        xor h
        ld (.sg+1),a            ; bit 7 = sign of the result
        ld a,c
        or a
        jp p,.a1
        neg
.a1:    ld (.m1+1),a
        ld (.m2+1),a
        bit 7,h
        jr z,.h1
        xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
.h1:    push hl
        ld a,l
.m1:    ld e,0
        call mul8u              ; L*m
        ld (.lo+1),hl
        pop hl
        ld a,h
.m2:    ld e,0
        call mul8u              ; H*m
.lo:    ld de,0
        ld a,d
        add a,l
        ld l,a
        ld a,h
        adc a,0
        ld h,a                  ; HL = bits 23..8 of the product
        ld a,e
        rla                     ; carry = bit 7
        adc hl,hl               ; HL = product >> 7
.sg:    ld a,0
        or a
        ret p
        xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
        ret

; neghl: HL = -HL
neghl:  xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
        ret

; rnd: A = pseudo random byte (16 bit xorshift), keeps everything but AF
rndseed: dw #ACE1
rnd:    push hl
        ld hl,(rndseed)
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ld (rndseed),hl
        pop hl
        ret
