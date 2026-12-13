; skycatch.s - SKY CATCH: catch what falls from the night sky.
;
; Apples, stars and gems drop from the sky. Slide the basket along the
; grass to catch them: apple 1 point, star 2, gem 5. Miss one and you
; lose a heart. Do NOT catch the bombs: a bomb in the basket also costs a
; heart. Every five catches is a new level: gravity gets stronger and the
; music speeds up. Three hearts; the best score is kept until the Atari
; is switched off.
;
; How things fall:
;   - Everything accelerates as it falls (gravity), up to a top speed.
;   - Apples drop straight. Stars are light: they fall slowly and sway
;     from side to side. Gems start fast. Bombs aim near the basket.
;   - A new item appears a fair distance from the basket: far enough that
;     you must move, near enough that you can get there.
;   - The kinds come from a shuffled bag of eight (4 apples, 2 stars, a
;     gem, a bomb), so the mix is even and bombs do not come twice running
;     (from level 5 the bag has two bombs; they can only meet at its end).
;
; Controls: a joystick in either port (left, right, fire).
;
; Build:  make        (-> build/skycatch.xex and build/skycatch.atr)
; Run:    make run    (atari800; see the Makefile for the keys)
;
; How the screen is made:
;   - Logo splash: src/logo.png as a 160x192 four-colour picture (ANTIC
;     mode E), converted by tools/png2gr8.py: black, one colour for the
;     gear, and white (with grey to smooth its edges) for the lettering
;     and tools in the middle. The gear's colour changes a few times a
;     second; the middle stays white.
;   - Game: a text line for the score, then 20 rows of 4-colour character
;     graphics (ANTIC mode 4) with our own characters for stars, moon,
;     grass and soil, and two text lines in the middle for messages.
;   - A display list interrupt on every row changes the background
;     colour, which gives the sky its gradient.
;   - Sprites: players 0+1 are the falling item (detail on top of body,
;     so it has two colours), players 2+3 are the two halves of the basket.
; Sound: channel 1 is effects, channel 2 melody, channel 3 bass.

        .export start

; --- OS shadows and vectors -------------------------------------------
RTCLOK  = $12           ; frame counter (+2 ticks every frame)
VDSLST  = $0200         ; display list interrupt vector
SDMCTL  = $022F         ; DMA control shadow
SDLSTL  = $0230         ; display list pointer shadow
GPRIOR  = $026F         ; priority shadow
STICK0  = $0278         ; joysticks: bit 2 left, bit 3 right (0 = pushed)
STICK1  = $0279
STRIG0  = $0284         ; fire buttons: 0 = pressed
STRIG1  = $0285
PCOLR0  = $02C0         ; player colour shadows
PCOLR1  = $02C1
PCOLR2  = $02C2
PCOLR3  = $02C3
COLOR0  = $02C4         ; playfield colour shadows
COLOR1  = $02C5
COLOR2  = $02C6
COLOR3  = $02C7
COLOR4  = $02C8         ; background colour shadow
CHBAS   = $02F4         ; character set page shadow
ROMFONT = $E000         ; the OS character set
SETVBV  = $E45C
XITVBV  = $E462

; --- hardware ----------------------------------------------------------
HPOSP0  = $D000
HPOSP1  = $D001
HPOSP2  = $D002
HPOSP3  = $D003
SIZEP2  = $D00A
SIZEP3  = $D00B
P1PL    = $D00D         ; which players player 1 has touched
COLPF1  = $D017
COLPF2  = $D018
COLBK   = $D01A
GRACTL  = $D01D
HITCLR  = $D01E         ; write: forget all collisions
AUDF1   = $D200
AUDC1   = $D201
AUDF2   = $D202
AUDC2   = $D203
AUDF3   = $D204
AUDC3   = $D205
AUDCTL  = $D208
RANDOM  = $D20A         ; a new random byte on every read
SKCTL   = $D20F
PMBASE  = $D407
WSYNC   = $D40A
NMIEN   = $D40E

; --- memory -------------------------------------------------------------
PM      = $3800         ; player/missile memory, 1K, double-line resolution
PLAYER0 = PM + $200     ; item detail
PLAYER1 = PM + $280     ; item body
PLAYER2 = PM + $300     ; basket, left half
PLAYER3 = PM + $380     ; basket, right half
FONT    = $3C00         ; our copy of the character set, 1K
SCREEN  = $6000         ; screen memory, 860 bytes
HUD     = SCREEN        ; score line: 20 characters
SKY1    = SCREEN + 20   ; 9 rows of 40
MSG     = SKY1 + 9*40   ; two message lines of 20
SKY2    = MSG + 40      ; 11 rows of 40; the last two are the ground

; --- the playing field, in sprite coordinates ---------------------------
XMIN    = 48            ; left edge of the screen
XMAX    = 200           ; right edge, less an item's width
YTOP    = 20            ; where a new item appears (just under the score)
PADY    = 98            ; the basket's top row
YMISS   = 102           ; an item that gets this far has been missed
PADW    = 32            ; basket width
PADMIN  = XMIN
PADMAX  = 208 - PADW
PADSTEP = 3             ; basket speed, per frame

XLO     = 56            ; new items appear between these
XHI     = 184
GRAV0   = 3             ; gravity at level 1: rows/256 per frame, per frame
VMAX    = 3             ; top fall speed, rows per frame
CATCHES = 5             ; catches per level
LEVELHI = 8             ; last level (shown as 9)
BOMBLVL = 4             ; from this level the bag holds two bombs
NEARLVL = 5             ; from this level items appear nearer the basket
HOLD    = 12            ; frames between one item and the next
MSGTIME = 70            ; frames the "LEVEL" message stays up
LOGOTIME = 250          ; frames the logo stays up (about four seconds)
HUESTEP = 10            ; frames between the logo's colour changes
LEVELAT = 12            ; where the digit is in that message
LIVES0  = 3
TEMPO0  = 12            ; music: frames per step at the start
TEMPOHI = 7             ; and at its fastest
STAR    = 1             ; item types that get special treatment
BOMB    = 3

; --- colours ------------------------------------------------------------
WHITE   = $0E
HEARTS  = $46           ; red
LABELS  = $9A           ; light blue
NUMBERS = $1C           ; yellow
GRASS   = $C6
SOIL    = $24
WICKER  = $28
FLASH   = $34           ; the whole sky, when a bomb goes off

        .zeropage
vars:
state:  .res 1          ; 0 = waiting for fire, 1 = playing, 2 = logo
wait:   .res 1          ; frames before fire is accepted / logo time left
dliidx: .res 1          ; which row's interrupt comes next
flash:  .res 1          ; non-zero: sky colour override
flasht: .res 1          ; frames of flash left
twk:    .res 1          ; star twinkle phase
hue:    .res 1          ; logo: the gear's colour now ($10, $20 ... $F0)
huet:   .res 1          ; logo: frames until the next colour
px:     .res 1          ; item position
py:     .res 1
pyf:    .res 1          ; fraction of py
oldy:   .res 1          ; where the item was last drawn
vy:     .res 2          ; fall speed: fraction, whole rows
grav:   .res 1          ; added to vy every frame
basex:  .res 1          ; the item's x before any sway
swayon: .res 1          ; non-zero: this item sways
phase:  .res 1          ; where it is in its sway
hold:   .res 1          ; frames until the next item appears
level:  .res 1          ; 0 = level 1
catches:.res 1          ; catches so far in this level
bagmask:.res 1          ; which of the bag's eight slots are used up
msgt:   .res 1          ; frames until the level message is cleared
tmp:    .res 1
tmp2:   .res 1
padx:   .res 1          ; basket position
lives:  .res 1
score:  .res 4          ; four decimal digits, thousands first
hi:     .res 4          ; best score
itype:  .res 1          ; 0 apple, 1 star, 2 gem, 3 bomb
ishape: .res 1          ; itype * 16: offset of its shapes
iend:   .res 1          ; ishape + 8
tempo:  .res 1          ; music: frames per step
tick:   .res 1          ; frames until the next step
mpos:   .res 1          ; melody: position in the track,
mleft:  .res 1          ;   steps left of the current note,
mvol:   .res 1          ;   volume
bpos:   .res 1          ; bass: the same
bleft:  .res 1
bvol:   .res 1
sfxt:   .res 1          ; sound effect: frames left,
sfxf:   .res 1          ;   pitch now,
sfxd:   .res 1          ;   pitch change per frame
ptr:    .res 2
varsend:

        .code
; ---------------------------------------------------------------------
; Set everything up, show the logo, then let vbi run the show.
start:
        ldx #0                  ; copy the OS character set, and clear
@copy:  lda ROMFONT,x           ; the screen and the sprites
        sta FONT,x
        lda ROMFONT+$100,x
        sta FONT+$100,x
        lda ROMFONT+$200,x
        sta FONT+$200,x
        lda ROMFONT+$300,x
        sta FONT+$300,x
        lda #0
        sta SCREEN,x
        sta SCREEN+$100,x
        sta SCREEN+$200,x
        sta SCREEN+$300,x
        sta PM,x
        sta PM+$100,x
        sta PM+$200,x
        sta PM+$300,x
        inx
        bne @copy

        ldx #varsend-vars-1     ; all variables start at zero
@zero:  sta vars,x
        dex
        bpl @zero

        ldx #GLYPHS*8-1         ; our own characters go where the
@glyph: lda glyphs,x            ; lower-case letters were
        sta FONT+$40*8,x
        dex
        bpl @glyph
        ldx #7                  ; and a heart replaces '#'
@heart: lda heart,x
        sta FONT+3*8,x
        dex
        bpl @heart

        ldx #19                 ; score line and title message
@text:  lda hudtext,x
        sta HUD,x
        dex
        bpl @text
        ldx #39
@title: lda title,x
        sta MSG,x
        dex
        bpl @title

        ldx #(STARS-1)*2        ; stars
@star:  clc
        lda starat,x
        adc #<SKY1
        sta ptr
        lda starat+1,x
        adc #>SKY1
        sta ptr+1
        txa
        lsr a
        and #1
        ora #$40                ; star character $40 or $41
        ldy #0
        sta (ptr),y
        dex
        dex
        bpl @star

        lda #$45                ; the moon: 2 x 2 characters
        sta SKY1+1*40+33
        lda #$46
        sta SKY1+1*40+34
        lda #$47
        sta SKY1+2*40+33
        lda #$48
        sta SKY1+2*40+34

        ldx #39                 ; the ground: a row of grass, a row of soil
@soil:  lda #$42
        sta SKY2+9*40,x
        txa
        and #3
        cmp #1
        lda #$43
        bcs @plain
        lda #$44                ; every fourth one has a pebble
@plain: sta SKY2+10*40,x
        dex
        bpl @soil

        ldx #5                  ; the basket
@bask:  lda basketl,x
        sta PLAYER2+PADY,x
        lda basketr,x
        sta PLAYER3+PADY,x
        dex
        bpl @bask

        lda #0                  ; sound: plain setup, music from the top
        sta AUDCTL
        lda #3
        sta SKCTL
        lda #TEMPO0
        sta tempo
        lda #1
        sta mleft
        sta bleft

        lda #LIVES0
        sta lives
        lda #YTOP
        sta oldy
        jsr showhud

        lda #<splash            ; the logo, on black
        sta SDLSTL
        lda #>splash
        sta SDLSTL+1
        lda #$22
        sta SDMCTL
        lda #$00
        sta COLOR4
        lda #$06                ; the middle: white, with grey edges
        sta COLOR1
        lda #WHITE
        sta COLOR2
        lda #$80                ; the gear's first colour: blue
        sta hue
        jsr logocolour
        lda #HUESTEP
        sta huet
        lda #2
        sta state
        lda #LOGOTIME           ; until time is up, or fire
        sta wait

        ldy #<vbi               ; run vbi once per frame
        ldx #>vbi
        lda #7                  ; deferred vertical blank
        jsr SETVBV

idle:   jmp idle                ; everything happens in vbi and dli

; ---------------------------------------------------------------------
; Display list interrupt, at the end of every row: set the background
; colour for the next row. After the score line it also switches two
; text colours to the grass and soil colours.
dli:    pha
        txa
        pha
        ldx dliidx
        lda flash
        bne @set
        lda sky,x
@set:   sta WSYNC               ; wait for the end of this scan line
        sta COLBK
        cpx #0
        bne @done
        lda #GRASS
        sta COLPF1
        lda #SOIL
        sta COLPF2
@done:  inc dliidx
        pla
        tax
        pla
        rti

; ---------------------------------------------------------------------
; Once per frame.
vbi:
        lda #0
        sta dliidx
        jsr music
        jsr sfx
        jsr twinkle

        lda flasht              ; end a bomb flash
        beq @state
        dec flasht
        bne @state
        lda #0
        sta flash

@state: lda msgt                ; take the level message down again
        beq @which
        dec msgt
        bne @which
        jsr clearmsg
@which: lda state
        beq waiting
        cmp #1
        bne logo
        jmp playing

logo:   dec huet                ; logo: on to the next colour now and then
        bne @time
        lda #HUESTEP
        sta huet
        clc
        lda hue
        adc #$10
        bne @hue                ; skip $00, which is grey
        lda #$10
@hue:   sta hue
        jsr logocolour
@time:  dec wait                ; move on when time is up, or on fire
        beq @go
        lda STRIG0
        and STRIG1
        bne exit
@go:    jsr entertitle
exit:   jmp XITVBV

waiting:
        lda wait                ; title or game over: fire starts a game
        beq @fire
        dec wait
        jmp XITVBV
@fire:  lda STRIG0
        and STRIG1
        bne @no
        jsr newgame
@no:    jmp XITVBV

playing:
        lda STICK0              ; either joystick moves the paddle
        and STICK1
        pha
        and #4                  ; left?
        bne @right
        lda padx
        sec
        sbc #PADSTEP
        cmp #PADMIN
        bcs @setl
        lda #PADMIN
@setl:  sta padx
@right: pla
        and #8                  ; right?
        bne @moved
        lda padx
        clc
        adc #PADSTEP
        cmp #PADMAX+1
        bcc @setr
        lda #PADMAX
@setr:  sta padx
@moved: jsr placebasket

        lda hold                ; a short gap before the next item
        beq @live
        sta HITCLR
        dec hold
        jmp XITVBV

@live:  lda P1PL                ; did the item touch the basket while the
        sta HITCLR              ; last frame was drawn?
        and #$0C
        beq @fall
        jsr caught
        jmp XITVBV

@fall:  clc                     ; gravity: vy += grav, up to VMAX
        lda vy
        adc grav
        sta vy
        bcc @top
        inc vy+1
@top:   lda vy+1
        cmp #VMAX
        bcc @move
        lda #VMAX
        sta vy+1
        lda #0
        sta vy
@move:  clc                     ; fall: py.pyf += vy
        lda pyf
        adc vy
        sta pyf
        lda py
        adc vy+1
        sta py
        cmp #YMISS
        bcc @sway
        jsr missed
        jmp XITVBV

@sway:  lda swayon              ; a swaying item drifts either side of
        beq draw                ; where it started
        inc phase
        lda phase
        lsr a
        lsr a
        and #15
        tax
        clc
        lda basex
        adc swaytab,x
        sta px

draw:   jsr erase
        ldx py
        stx oldy
        ldy ishape
@row:   lda items,y             ; body
        sta PLAYER1,x
        lda items+8,y           ; detail, drawn on top
        sta PLAYER0,x
        inx
        iny
        cpy iend
        bne @row
        lda px
        sta HPOSP0
        sta HPOSP1

        lda itype               ; a bomb's fuse sparkles
        cmp #BOMB
        bne @out
        ldx #WHITE
        lda RTCLOK+2
        and #4
        beq @spark
        ldx #$2A
@spark: stx PCOLR0
@out:   jmp XITVBV

; ---------------------------------------------------------------------
; The logo's gear takes the colour in hue.
logocolour:
        lda hue
        ora #$08
        sta COLOR0
        rts

; Wipe the item from where it was last drawn.
erase:
        ldx oldy
        ldy #8
        lda #0
@row:   sta PLAYER0,x
        sta PLAYER1,x
        inx
        dey
        bne @row
        rts

; Both halves of the basket follow padx.
placebasket:
        lda padx
        sta HPOSP2
        clc
        adc #PADW/2
        sta HPOSP3
        rts

; Get the next item ready: its kind, how it falls, and where it appears.
; It stays hidden for HOLD frames first.
spawn:
        jsr erase
        lda #0
        sta HPOSP0
        sta HPOSP1
        sta vy+1
        sta pyf

        jsr pick                ; its kind, from the bag
        ldx itype
        txa
        asl a
        asl a
        asl a
        asl a
        sta ishape
        clc
        adc #8
        sta iend
        lda bodycol,x
        sta PCOLR1
        lda detcol,x
        sta PCOLR0
        lda startv,x            ; how fast it starts
        sta vy
        lda sways,x
        sta swayon

        clc                     ; gravity grows with the level;
        lda #GRAV0
        adc level
        cpx #STAR
        bne @grav
        clc                     ; a star feels half of it
        adc #1
        lsr a
@grav:  sta grav

        ; Where: a random distance to the left or right of the spot the
        ; basket would have to be to catch it. If that is off the field,
        ; try the other side.
        clc
        lda padx
        adc #PADW/2 - 4
        sta tmp
        lda RANDOM              ; a bomb: within 15 of the basket
        and #15
        cpx #BOMB
        beq @dist
        lda RANDOM              ; anything else: 12..75 away,
        and #63
        ldy level
        cpy #NEARLVL
        bcc @far
        and #31                 ; or 12..43 once things fall fast
@far:   clc
        adc #12
@dist:  sta tmp2

        lda RANDOM
        bmi @left
        clc                     ; to the right...
        lda tmp
        adc tmp2
        bcs @rleft
        cmp #XHI+1
        bcc @place
@rleft: sec                     ; ...no room: to the left
        lda tmp
        sbc tmp2
        bcc @lo
        cmp #XLO
        bcs @place
@lo:    lda #XLO
        bne @place
@left:  sec                     ; to the left...
        lda tmp
        sbc tmp2
        bcc @lright
        cmp #XLO
        bcs @place
@lright:clc                     ; ...no room: to the right
        lda tmp
        adc tmp2
        bcs @hi
        cmp #XHI+1
        bcc @place
@hi:    lda #XHI
@place: cmp #XHI+1              ; (a tiny step left from the far right
        bcc @set                ; edge can still be past XHI)
        lda #XHI
@set:   sta basex
        sta px

        lda #YTOP
        sta py
        lda RANDOM              ; a swaying item starts anywhere in its sway
        sta phase
        lda #HOLD
        sta hold
        rts

; Choose the next item's kind into itype. The kinds are drawn from a bag
; of eight slots without putting them back, so every eight items are 4
; apples, 2 stars, a gem and a bomb in a random order. A bomb is skipped
; if the item before it was a bomb, when anything else is left.
pick:
        lda bagmask             ; bag empty: refill it
        cmp #$FF
        bne @draw
        lda #0
        sta bagmask
@draw:  lda RANDOM              ; a random slot, then the next free one
        and #7
        tax
@scan:  lda bits,x
        and bagmask
        beq @free
        inx
        txa
        and #7
        tax
        jmp @scan
@free:  jsr slotkind
        cmp #BOMB
        bne @take
        ldy itype               ; the item before
        cpy #BOMB
        bne @take
        stx tmp                 ; two bombs running: look for another slot
        ldy #7
@other: inx
        txa
        and #7
        tax
        lda bits,x
        and bagmask
        bne @next
        jsr slotkind
        cmp #BOMB
        bne @take
@next:  dey
        bne @other
        ldx tmp                 ; only bombs left
        lda #BOMB
@take:  sta itype
        lda bits,x
        ora bagmask
        sta bagmask
        rts

; The kind in bag slot X. From level BOMBLVL slot 0 is a second bomb.
slotkind:
        lda kinds,x
        cpx #0
        bne @done
        pha
        lda level
        cmp #BOMBLVL
        pla
        bcc @done
        lda #BOMB
@done:  rts

; The item is in the basket.
caught:
        ldx itype
        cpx #BOMB
        bne @good
        lda #FLASH              ; a bomb: flash, bang, lose a heart
        sta flash
        lda #8
        sta flasht
        ldx #SFXBOMB
        jsr playsfx
        jmp hurt

@good:  ldy points,x            ; score its points
@point: jsr addone
        dey
        bne @point

        jsr showhud
        inc catches             ; every CATCHES catches: the next level
        lda catches
        cmp #CATCHES
        bcc @sound
        lda #0
        sta catches
        lda level
        cmp #LEVELHI
        bcs @sound
        inc level
        lda tempo               ; and faster music
        cmp #TEMPOHI+1
        bcc @level
        dec tempo
@level: jsr showlevel
        ldx #SFXLEVEL
        jsr playsfx
        jmp spawn

@sound: ldx #SFXCATCH
        jsr playsfx
        jmp spawn

; The item reached the ground. Letting a bomb go is the right thing.
missed:
        lda itype
        cmp #BOMB
        bne @lost
        jmp spawn
@lost:  ldx #SFXMISS
        jsr playsfx
        ; fall through

; Lose a heart; the game ends with the last one.
hurt:
        dec lives
        jsr showhud
        lda lives
        beq @over
        jmp spawn

@over:  jsr erase               ; hide the item, show the message,
        lda #0                  ; wait for fire
        sta HPOSP0
        sta HPOSP1
        sta state
        sta msgt
        lda #45                 ; ignore fire for 3/4 second
        sta wait
        ldx #39
@msg:   lda gameover,x
        sta MSG,x
        dex
        bpl @msg

        ldx #0                  ; a new best score?
@cmp:   lda score,x
        cmp hi,x
        bcc @sound              ; lower
        bne @best               ; higher
        inx
        cpx #4
        bne @cmp
        beq @sound              ; equal
@best:  ldx #3
@keep:  lda score,x
        sta hi,x
        dex
        bpl @keep
        jsr showhud
@sound: lda flash               ; a bomb's bang plays out; otherwise
        bne @done               ; a falling "game over" tone
        ldx #SFXOVER
        jsr playsfx
@done:  rts

; Add one to the score, digit by digit.
addone:
        ldx #3
@digit: inc score,x
        lda score,x
        cmp #10
        bne @done
        lda #0
        sta score,x
        dex
        bpl @digit
@done:  rts

; Fire was pressed: start a new game.
newgame:
        lda #0
        ldx #3
@score: sta score,x
        dex
        bpl @score
        ldx #39                 ; blank the two message lines
@blank: sta MSG,x
        dex
        bpl @blank
        sta catches
        sta level
        sta bagmask
        lda #BOMB               ; so the first item is not a bomb
        sta itype
        lda #LIVES0
        sta lives
        lda #TEMPO0
        sta tempo
        jsr showhud
        jsr showlevel
        jsr spawn
        sta HITCLR
        ldx #SFXSTART
        jsr playsfx
        lda #1
        sta state
        rts

; Put "LEVEL n" on the big message line for a moment.
showlevel:
        ldx #19
@char:  lda leveltext,x
        sta MSG,x
        dex
        bpl @char
        clc
        lda level
        adc #$D1                ; digit character for level + 1
        sta MSG+LEVELAT
        lda #MSGTIME
        sta msgt
        rts

; Blank the big message line.
clearmsg:
        lda #0
        ldx #19
@char:  sta MSG,x
        dex
        bpl @char
        rts

; Write score, best score and hearts into the top line.
showhud:
        ldx #3
@digit: lda score,x
        ora #$D0                ; digit character, in the numbers' colour
        sta HUD+3,x
        lda hi,x
        ora #$D0
        sta HUD+11,x
        dex
        bpl @digit
        ldx #LIVES0-1
@heart: lda #0
        cpx lives               ; heart number x shows if x < lives
        bcs @put
        lda #$43                ; the heart character, in red
@put:   sta HUD+16,x
        dex
        bpl @heart
        rts

; Leave the logo: switch to the game screen, sprites and interrupts.
entertitle:
        lda #<dlist
        sta SDLSTL
        lda #>dlist
        sta SDLSTL+1
        lda #>FONT
        sta CHBAS
        lda #$00                ; score line: black behind,
        sta COLOR4
        lda #WHITE              ; white messages and stars,
        sta COLOR0
        lda #HEARTS
        sta COLOR1
        lda #LABELS
        sta COLOR2
        lda #NUMBERS
        sta COLOR3
        lda #WICKER
        sta PCOLR2
        sta PCOLR3

        lda #>PM
        sta PMBASE
        lda #$2A                ; normal playfield + player DMA
        sta SDMCTL
        lda #2                  ; turn players on
        sta GRACTL
        lda #1                  ; players in front of the scenery;
        sta GPRIOR
        sta SIZEP2              ; basket halves double width
        sta SIZEP3
        lda #(PADMIN+PADMAX)/2
        sta padx
        jsr placebasket

        lda #<dli               ; sky gradient interrupts on
        sta VDSLST
        lda #>dli
        sta VDSLST+1
        lda #$C0
        sta NMIEN

        lda #0
        sta state
        lda #30                 ; ignore fire for half a second
        sta wait
        rts

; Swap the two star characters every half second or so.
twinkle:
        lda RTCLOK+2
        and #31
        bne @done
        lda twk
        eor #1
        sta twk
        ldx #7
@row:   lda twk
        beq @a
        lda stardot,x
        sta FONT+$41*8,x
        lda starbig,x
        sta FONT+$40*8,x
        jmp @next
@a:     lda stardot,x
        sta FONT+$40*8,x
        lda starbig,x
        sta FONT+$41*8,x
@next:  dex
        bpl @row
@done:  rts

; ---------------------------------------------------------------------
; Sound effects on channel 1: a tone that slides in pitch.
; X = one of the SFX numbers below.
playsfx:
        lda sfxtab,x
        sta sfxf
        lda sfxtab+1,x
        sta sfxd
        lda sfxtab+2,x
        sta AUDC1
        lda sfxtab+3,x
        sta sfxt
        rts

sfx:    lda sfxt
        beq @done
        lda sfxf
        sta AUDF1
        clc
        adc sfxd
        sta sfxf
        dec sfxt
        bne @done
        lda #0
        sta AUDC1
@done:  rts

; Music on channels 2 and 3. A track is a list of (pitch, steps) pairs;
; pitch 0 is a rest, steps 0 ends the track and it starts again. Both
; tracks are 64 steps long, so they stay together.
.macro  voice   track, pos, left, vol, audf, loud
        .local  next, play, rest
        dec left
        bne next                ; current note still sounding
        ldy pos
        lda track+1,y
        bne play
        ldy #0                  ; end of track: back to the top
        lda track+1,y
play:   sta left
        lda track,y
        sta audf
        beq rest
        lda #loud
rest:   sta vol
        iny
        iny
        sty pos
next:
.endmacro

music:  dec tick
        bpl menv
        ldx tempo
        dex
        stx tick
        voice melody, mpos, mleft, mvol, AUDF2, 6
        voice bass, bpos, bleft, bvol, AUDF3, 5

menv:   lda RTCLOK+2            ; notes fade a little as they sound
        and #3
        bne mout
        lda mvol
        cmp #3
        bcc mbass
        dec mvol
mbass:  lda bvol
        cmp #3
        bcc mout
        dec bvol

mout:   lda mvol
        beq mset
        ora #$A0                ; pure tone
mset:   sta AUDC2
        lda bvol
        beq bset
        ora #$A0
bset:   sta AUDC3
        rts

; ---------------------------------------------------------------------
        .rodata

; Pitches (the value for AUDF: lower is higher).
C3 = 243
E3 = 193
F3 = 182
G3 = 162
A3 = 144
C4 = 121
D4 = 108
E4 = 96
F4 = 91
G4 = 81
A4 = 72
B4 = 64
C5 = 60

melody: .byte E4,2, G4,2, C5,2, G4,2            ; C
        .byte E4,2, A4,2, C5,2, A4,2            ; A minor
        .byte F4,2, A4,2, C5,2, A4,2            ; F
        .byte D4,2, G4,2, B4,2, D4,1, G4,1      ; G
        .byte C5,3, G4,1, E4,2, G4,2            ; C
        .byte A4,3, E4,1, C4,2, E4,2            ; A minor
        .byte F4,2, A4,2, G4,2, F4,2            ; F
        .byte E4,2, D4,2, G4,4                  ; G
        .byte 0,0

bass:   .repeat 2
        .byte C3,2, G3,2, C3,2, G3,2
        .byte A3,2, E3,2, A3,2, E3,2
        .byte F3,2, C4,2, F3,2, C4,2
        .byte G3,2, D4,2, G3,2, D4,2
        .endrepeat
        .byte 0,0

; Sound effects: start pitch, change per frame, tone+volume, frames.
sfxtab:
SFXCATCH = * - sfxtab
        .byte $60, $F4, $A8, 6          ; quick rise
SFXMISS  = * - sfxtab
        .byte $90, $08, $A6, 14         ; sad fall
SFXBOMB  = * - sfxtab
        .byte $10, $06, $88, 24         ; noise
SFXOVER  = * - sfxtab
        .byte $50, $04, $A8, 40         ; long fall
SFXSTART = * - sfxtab
        .byte $80, $F8, $A8, 10         ; rise
SFXLEVEL = * - sfxtab
        .byte $A0, $F9, $A8, 20         ; long rise

; The falling items: 8 rows of body, then 8 rows of detail.
items:
        ; apple
        .byte %00000000
        .byte %01100110
        .byte %11111111
        .byte %11111111
        .byte %11111111
        .byte %11111111
        .byte %01111110
        .byte %00100100
        ; its stalk and leaf
        .byte %00001100
        .byte %00011000
        .byte 0,0,0,0,0,0
        ; star
        .byte %00010000
        .byte %00010000
        .byte %00111000
        .byte %11111110
        .byte %01111100
        .byte %00111000
        .byte %01101100
        .byte %11000110
        ; its shine
        .byte 0,0
        .byte %00010000
        .byte %00111000
        .byte %00010000
        .byte 0,0,0
        ; gem
        .byte %00000000
        .byte %00111100
        .byte %01111110
        .byte %11111111
        .byte %11111111
        .byte %01111110
        .byte %00111100
        .byte %00011000
        ; its glint
        .byte 0
        .byte %00100000
        .byte %01100000
        .byte %01000000
        .byte 0,0,0,0
        ; bomb
        .byte %00000000
        .byte %00000000
        .byte %00111100
        .byte %01111110
        .byte %01111110
        .byte %01111110
        .byte %01111110
        .byte %00111100
        ; its fuse and spark
        .byte %00000110
        .byte %00001000
        .byte 0
        .byte %00100000
        .byte 0,0,0,0

kinds:  .byte 0, 0, 0, 0, 1, 1, 2, 3   ; the bag: one kind per slot
bits:   .byte 1, 2, 4, 8, 16, 32, 64, 128
points: .byte 1, 2, 5, 0
startv: .byte $40, $20, $C0, $60       ; starting speed, rows/256 per frame
sways:  .byte 0, 1, 0, 0               ; only the star sways
bodycol:.byte $46, $1C, $58, $08       ; red, yellow, pink, grey
detcol: .byte $C8, WHITE, WHITE, $2A   ; green, white, white, orange
; A sway: 16 steps of a wave, 8 either side (negative numbers as $100-n).
swaytab:.byte 0, 3, 6, 7, 8, 7, 6, 3
        .byte 0, $FD, $FA, $F9, $F8, $F9, $FA, $FD

; The basket: six rows, left half and right half.
basketl:.byte %11111111
        .byte %11111111
        .byte %01111111
        .byte %01101101
        .byte %00111111
        .byte %00011111
basketr:.byte %11111111
        .byte %11111111
        .byte %11111110
        .byte %10110110
        .byte %11111100
        .byte %11111000

; A heart for the score line (one bit per pixel).
heart:  .byte %00000000
        .byte %01100110
        .byte %11111111
        .byte %11111111
        .byte %01111110
        .byte %00111100
        .byte %00011000
        .byte %00000000

; Our scenery characters, for ANTIC mode 4: four pixels a row, each
; '.' background, 'w' white, 'g' grass green or 'b' soil brown.
.macro  pix4    s
_pv     .set 0
        .repeat 4, i
        .if .strat(s, i) = 'w'
_pv     .set _pv | (1 << (6 - 2*i))
        .elseif .strat(s, i) = 'g'
_pv     .set _pv | (2 << (6 - 2*i))
        .elseif .strat(s, i) = 'b'
_pv     .set _pv | (3 << (6 - 2*i))
        .endif
        .endrepeat
        .byte _pv
.endmacro

glyphs:
stardot:                        ; $40: small star
        pix4 "...."
        pix4 "...."
        pix4 "...."
        pix4 ".w.."
        pix4 "...."
        pix4 "...."
        pix4 "...."
        pix4 "...."
starbig:                        ; $41: big star
        pix4 "...."
        pix4 "...."
        pix4 ".w.."
        pix4 "www."
        pix4 ".w.."
        pix4 "...."
        pix4 "...."
        pix4 "...."
        ; $42: grass
        pix4 "...."
        pix4 "...."
        pix4 ".g.."
        pix4 "gg.g"
        pix4 "gggg"
        pix4 "gggg"
        pix4 "bgbg"
        pix4 "bbbb"
        ; $43: soil
        pix4 "bbbb"
        pix4 "bbbb"
        pix4 "b.bb"
        pix4 "bbbb"
        pix4 "bbbb"
        pix4 "bbb."
        pix4 "bbbb"
        pix4 "bbbb"
        ; $44: soil with a pebble
        pix4 "bbbb"
        pix4 "bwwb"
        pix4 "bwwb"
        pix4 "bbbb"
        pix4 "bbbb"
        pix4 ".bbb"
        pix4 "bbbb"
        pix4 "bbbb"
        ; $45: moon, top left
        pix4 "...w"
        pix4 "..ww"
        pix4 ".www"
        pix4 ".www"
        pix4 "wwww"
        pix4 "www."
        pix4 "www."
        pix4 "www."
        ; $46: moon, top right
        pix4 "w..."
        pix4 "ww.."
        pix4 "w..."
        pix4 "...."
        pix4 "...."
        pix4 "...."
        pix4 "...."
        pix4 "...."
        ; $47: moon, bottom left
        pix4 "www."
        pix4 "www."
        pix4 "wwww"
        pix4 ".www"
        pix4 ".www"
        pix4 "..ww"
        pix4 "...w"
        pix4 "...."
        ; $48: moon, bottom right
        pix4 "...."
        pix4 "...."
        pix4 "...."
        pix4 "...."
        pix4 "w..."
        pix4 "ww.w"
        pix4 "www."
        pix4 "w..."
GLYPHS  = (* - glyphs) / 8

; Where the stars go: row * 40 + column, in the upper sky.
.macro  star    row, col
        .word   (row)*40 + (col)
.endmacro
starat: star 0, 3
        star 0, 17
        star 0, 29
        star 1, 9
        star 1, 24
        star 2, 1
        star 2, 14
        star 2, 38
        star 3, 21
        star 3, 31
        star 4, 6
        star 5, 12
        star 5, 27
        star 5, 36
        star 6, 2
        star 6, 19
        star 7, 33
        star 7, 9
        star 8, 25
        star 8, 15
STARS   = (* - starat) / 2

; Background colour for the row after each display list interrupt:
; nine rows of upper sky, the two message lines, nine rows of lower sky,
; the grass row and the soil row.
sky:    .byte $90, $90, $90, $92, $92, $92, $94, $94, $94
        .byte $94, $96
        .byte $96, $96, $96, $96, $98, $98, $98, $98, $98
        .byte $98
        .byte $20
SKYROWS = * - sky

; Game display list. $80 added to an instruction asks for an interrupt
; at the end of that row. 192 scan lines in all.
dlist:  .byte $70,$70,$70       ; 24 blank lines (top of every screen)
        .byte $C6               ; score line: mode 6 + screen address
        .addr SCREEN
        .res  9, $84            ; upper sky: 9 rows of mode 4
        .byte $87               ; big message line
        .byte $86               ; small message line
        .res  10, $84           ; lower sky and grass
        .byte $04               ; soil
        .byte $41               ; wait for vertical blank, jump to start
        .addr dlist
        .assert SKYROWS = 1 + 9 + 2 + 10, error, "one sky colour per interrupt"

; Logo display list: 192 rows of four-colour picture. The picture address
; is loaded again after row 100, where the picture crosses a 4K boundary
; (see atari.cfg).
SPLIT   = 100
splash: .byte $70,$70,$70
        .byte $4E               ; mode E + picture address
        .addr picture
        .res  SPLIT-1, $0E
        .byte $4E
        .addr picture + SPLIT*40
        .res  192-SPLIT-1, $0E
        .byte $41
        .addr splash

; Screen codes for text modes 6/7: ASCII - 32, top two bits the colour:
; $00 white, $40 red (green below the score line), $80 blue, $C0 yellow.
.macro  scr     str, colour
        .repeat .strlen(str), i
        .byte   (.strat(str, i) - 32) | colour
        .endrepeat
.endmacro

hudtext:
        scr "SC", $80
        scr " 0000 ", $C0
        scr "HI", $80
        scr " 0000 ", $C0
        .byte 0, 0, 0, 0        ; the hearts go here
        .assert * - hudtext = 20, error, "the score line is 20 characters"

title:  scr "     SKY CATCH      ", $00
        scr " PRESS FIRE TO PLAY ", $40
        .assert * - title = 40, error, "messages are 2 x 20 characters"

leveltext:
        scr "      LEVEL 1       ", $C0
        .assert * - leveltext = 20, error, "messages are 20 characters"

gameover:
        scr "     GAME OVER      ", $00
        scr " PRESS FIRE TO PLAY ", $40
        .assert * - gameover = 40, error, "messages are 2 x 20 characters"

        .assert * <= PM, lderror, "program runs into the sprite memory"

        .segment "BITMAP"
picture:
        .incbin "logo.gr15"
        .assert * - picture = 192*40, error, "picture must be 7680 bytes"
        .assert * <= SCREEN, lderror, "picture runs into the screen memory"
