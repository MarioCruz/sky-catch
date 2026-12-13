; xexboot.s - boot loader that runs an Atari .xex program from a disk.
;
; tools/xex2atr.py puts this loader in the boot sectors of a disk image
; and the .xex file, unchanged, in the sectors straight after it. The
; Atari's OS loads the boot sectors to $0700 at power-on and calls the
; loader, which reads the .xex a sector at a time and runs it.
;
; A .xex is a list of segments: start address, end address, data. A
; segment may set INITAD (called as soon as that segment has loaded) or
; RUNAD (jumped to once the whole file has loaded).
;
; The loader lives at $0700 and uses $0400-$047F as its sector buffer and
; $43-$44 as a pointer, so a program must not load over those.
;
; Build:  make    (-> build/xexboot.bin, a raw binary for xex2atr.py)

PTR     = $43           ; where the next byte goes
COLDST  = $0244         ; non-zero: the Reset key reboots the disk
RUNAD   = $02E0
INITAD  = $02E2
BUF     = $0400         ; sector buffer (the OS cassette buffer)
COLBK   = $D01A
SIOV    = $E459         ; OS serial I/O routine

DDEVIC  = $0300         ; SIO request block
DUNIT   = $0301
DCOMND  = $0302
DSTATS  = $0303
DBUFLO  = $0304
DBUFHI  = $0305
DTIMLO  = $0306
DBYTLO  = $0308
DBYTHI  = $0309
DAUX1   = $030A
DAUX2   = $030B

        .code
; Boot header, read by the OS. xex2atr.py fills in the patched fields;
; their offsets (1, 9, 11) are fixed.
boot:   .byte 0                 ; boot flag
        .byte 0                 ; number of boot sectors (patched)
        .word boot              ; load address
        .word return            ; called by the OS on Reset: do nothing
        jmp load                ; the OS calls here after loading
sector: .word 0                 ; next sector of the .xex (patched)
remain: .word 0                 ; bytes of the .xex left (patched)
bufpos: .byte 128               ; next byte in BUF; 128 = buffer empty
seen:   .byte 0                 ; non-zero after the first segment
endp:   .word 0                 ; last address of the current segment

load:   lda #$FF
        sta COLDST

segment:
        lda remain              ; end of file: run the program
        ora remain+1
        bne @start
        jmp (RUNAD)

@start: jsr getbyte             ; segment start address
        sta PTR
        jsr getbyte
        sta PTR+1
        and PTR
        cmp #$FF                ; $FFFF is just a marker: skip it
        beq @start
        jsr getbyte             ; segment end address
        sta endp
        jsr getbyte
        sta endp+1

        lda seen                ; a file with no RUNAD runs from its
        bne @init               ; first segment
        inc seen
        lda PTR
        sta RUNAD
        lda PTR+1
        sta RUNAD+1

@init:  lda #<return            ; no init routine unless this segment
        sta INITAD              ; sets one
        lda #>return
        sta INITAD+1

@data:  jsr getbyte
        ldy #0
        sta (PTR),y
        lda PTR
        cmp endp
        bne @next
        lda PTR+1
        cmp endp+1
        beq @done
@next:  inc PTR
        bne @data
        inc PTR+1
        bne @data               ; always

@done:  jsr init
        jmp segment

init:   jmp (INITAD)
return: rts

; Return the next byte of the .xex in A, reading a sector when needed.
getbyte:
        ldx bufpos
        bpl @have               ; 0..127: still bytes in the buffer

        lda #$31                ; disk drive
        sta DDEVIC
        lda #1                  ; D1:
        sta DUNIT
        lda #'R'                ; read sector
        sta DCOMND
        lda #$40                ; data comes from the drive
        sta DSTATS
        lda #<BUF
        sta DBUFLO
        lda #>BUF
        sta DBUFHI
        lda #7                  ; timeout
        sta DTIMLO
        lda #128                ; bytes per sector
        sta DBYTLO
        lda #0
        sta DBYTHI
        lda sector
        sta DAUX1
        lda sector+1
        sta DAUX2
        jsr SIOV
        bmi fail
        inc sector
        bne @first
        inc sector+1
@first: ldx #0

@have:  lda BUF,x
        inx
        stx bufpos
        ldy remain              ; one byte fewer to go
        bne @low
        dec remain+1
@low:   dec remain
        rts

; A sector could not be read: red border, stop.
fail:   lda #$34
        sta COLBK
        jmp fail
