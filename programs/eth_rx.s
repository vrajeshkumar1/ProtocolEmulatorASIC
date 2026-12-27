; 10BASE-T (10 Mbit/s Ethernet) receiver for engine 2 or 3.
;
; Waits for the line to be idle, finds the start-of-frame delimiter, stores the
; frame (destination address to the end of the FCS) in the engine's memory
; block from byte FRAME (384), and checks the frame check sequence (CRC32) in
; the checksum unit as the bits arrive. It then pushes three bytes, sets shared
; flag 6 and halts:
;   length, low byte then high byte: whole bytes received, FCS included
;   status: bit 0      1 = the frame check sequence is right
;           bits 6:4   extra bits after the last whole byte (normally 0)
;           bit 7      1 = the frame did not fit; the length is what was stored
; The host stops the engine, reads the frame from the memory block, restarts
; and enables the engine for the next frame; nothing is received in between.
; Frames shorter than 64 bytes (collision fragments, noise) are dropped without
; a report and the engine keeps listening.
;
; Before starting, the host writes r6 = bytes free from FRAME to the end of the
; memory block, or less: 1,664 on engine 2 (a full 1,518-byte frame fits), 640
; on engine 3. The byte before FRAME is overwritten.
;
; Pin: RXD on in6, the received line as a logic level: 1 while the line is
; positive, steady while it is idle. A 10BASE-T line needs a transformer, a
; termination and a comparator with a threshold outside the chip.
; Settings: CLKDIV = 0 (6 ticks per bit at 60 MHz), IN_DIR = 0 (lowest bit
;           first), checksum direction 0, polynomial 0xEDB88320, width 32.
;
; Timing: every bit has a change in its middle, and the level after it is the
; bit. There may be another change 3 clocks later, between two bits, which must
; be ignored. Each bit is one "wait change" that ends on the middle change, then
; exactly three ticks of work, so that the next "wait change" takes its
; reference level 4 ticks after the change: after a change between two bits
; (3 ticks) and before the next middle (6 ticks). Every bit is timed from the
; one before, so a difference between the two clocks does not add up.
;
; Registers: r1 address of the next byte, r2 the last whole byte, r3 bytes of
; room left, r4 length, r5 status, r6 room (from the host), r7 timeout: the line
; is idle after this many ticks without a change.

.define RXD in6
.define FRAME 384                    ; word 96: must be past the program
.define FRAME_M1 383
.define MIN 64

start:  set r7, 6
        set r1, FRAME_M1             ; the first store and step come before byte 0
        mov r3, r6
        set r5, 0
        mov crc_lo, null, inv        ; CRC32 starts at 0xFFFFFFFF
        mov crc_hi, null, inv
quiet:  wait change RXD, timeout r7  ; not in the middle of a frame
        jmp !t, quiet
        tst !t                       ; T <- 0
        wait change RXD              ; first change of a preamble or link pulse
        jbit pin RXD, 1, isone
        nop [1]
; Preamble: 1 0 1 0 ..., so the only changes are the middle ones and the first
; few bits lock the timing. The delimiter ends it with the first pair 1 1.
zero:   wait change RXD, timeout r7  ; the bit before was 0
        jbit pin RXD, 1, isone
        jmp t, start                 ; idle again: it was a link pulse
        jmp zero
isone:  jmp t, start
        nop
one:    wait change RXD, timeout r7  ; the bit before was 1
        jbit pin RXD, 1, sfd
        jmp t, start
        jmp zero
sfd:    jmp t, start
        jmp b0
; One byte, unrolled over its bits. A bit that timed out is not shifted in, so
; the checksum covers exactly the bits received. xN: the line went idle after N
; bits of this byte. Bit 1 stores the byte before; if the frame ends in that
; bit, bit 2 finds out.
b1:     wait change RXD, timeout r7
        ifn in pin RXD, 1, feed
        stm r2, [r1]
        wait change RXD, timeout r7  ; bit 2
        ifn in pin RXD, 1, feed
        add r1, r1, 1
        jmp t, x2
        wait change RXD, timeout r7  ; bit 3
        ifn in pin RXD, 1, feed [1]
        jmp t, x3
        wait change RXD, timeout r7  ; bit 4
        ifn in pin RXD, 1, feed [1]
        jmp t, x4
        wait change RXD, timeout r7  ; bit 5
        ifn in pin RXD, 1, feed [1]
        jmp t, x5
        wait change RXD, timeout r7  ; bit 6
        ifn in pin RXD, 1, feed [1]
        jmp t, x6
        wait change RXD, timeout r7  ; bit 7
        ifn in pin RXD, 1, feed
        mov r2, isr
        jmp t, x7
b0:     wait change RXD, timeout r7  ; bit 0 of the next byte, or the end
        ifn in pin RXD, 1, feed
        jmp t, x0
        jmp r3--, b1
        set r5, 0x80                 ; no room for more than the byte in r2
        jmp x0
x7:     add r5, r5, 0x10
x6:     add r5, r5, 0x10
x5:     add r5, r5, 0x10
x4:     add r5, r5, 0x10
x3:     add r5, r5, 0x10
x2:     add r5, r5, 0x20
        jmp done
x0:     stm r2, [r1]                 ; the last byte is still in r2
        add r1, r1, 1
done:   sub r4, r1, FRAME            ; length
        cmp r4, MIN
        jmp lt, start                ; too short to be a frame
        mov r2, crc_lo               ; after a good FCS: 0xDEBB20E3
        set r3, 0x20E3
        cmp r2, r3
        jmp ne, tell
        mov r2, crc_hi
        set r3, 0xDEBB
        cmp r2, r3
        jmp ne, tell
        add r5, r5, 1
tell:   mov isr, r4
        push
        shr r4, r4, 8
        mov isr, r4
        push
        mov isr, r5
        push
        irq set 6
        halt
