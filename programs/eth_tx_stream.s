; 10BASE-T (10 Mbit/s Ethernet) transmitter that takes its data from the input
; pins while it sends. Engine 2 or 3.
;
; eth_tx.s sends a frame the host has first written to the memory block over
; SPI. This program stores nothing: a source on in3..in7 hands it four bits at
; a time, twice per byte, and it computes the frame check sequence (FCS) as
; the bits go out. Frames can therefore follow each other at the full line
; rate, and the memory block sets no limit on their length.
;
; Pins: TD+ on out6, TD- on out7, as in eth_tx.s. REQ on out5. From the
; source: VALID on in3, four data bits on in4..in7 (lowest bit on in4).
;
; Handshake: the source presents one item (VALID and four bits) and holds it
; until REQ changes level, then presents the next.
;   - A byte is two items with VALID high, low half first.
;   - After the last byte come two items with VALID low and data 0000.
;   - A source whose next byte is not there yet shows VALID low and data 1111
;     until it is. If the engine finds that, it cannot wait: it ends the frame
;     with a wrong FCS, so that the receiver drops it, and halts. The host
;     then restarts the engine and the source.
;   - Between frames VALID is low. VALID going high with the first item of a
;     frame starts it.
; The pins are read once every 24 ticks (400 ns), in turn with the changes of
; REQ. A frame is the destination address to the end of the data, at least 60
; bytes; the source adds any padding.
;
; Settings: CLKDIV = 0 (one tick per clock, so 3 ticks per half bit at 60 MHz),
;           OUT_DIR = 0 (lowest bit first), SIDE0 = out6 level,
;           SIDE1 = out7 level (side 1 = high, 2 = low, 0 = idle),
;           checksum direction 0, polynomial 0xEDB88320, width 32.
;
; Timing: one bit every 6 ticks, t0 to t5; the line changes at t0 and t3 by
; side-set, as in eth_tx.s. Every path from one bit to the next is exactly 6
; ticks. In each bit t1 and t2 are free for other work.
;
; Registers: r0 counter, r2 next byte, r3 FCS bytes left, r4 first item as
; read (bit 3 = VALID), r5 second item, at the end not 0 if the source ran
; out of data, r6 scratch and upper half of the FCS, r7 0xFFFF (timeout).

.define REQ out5
.define VALID in3
.define NLP_WAITS 14                 ; link pulse after 15 waits of 65,536 ticks
.define GAP 519                      ; with the rest of the path: 96 bit times between frames

        set pin REQ, 0
idle:   nop side 0                   ; both lines low
        set r7, 0xFFFF
nlp:    set r0, NLP_WAITS
nwait:  wait pin VALID, 1, timeout r7
        jmp !t, send                 ; a frame is waiting
        jmp r0--, nwait
        nop side 1 [5]               ; link pulse: 100 ns high
        nop side 0
        jmp nlp

send:   nop [1]                      ; let the data bits settle after VALID
        mov r4, pins_in              ; low half of the first byte
        toggle pin REQ
        mov crc_lo, null, inv        ; CRC32 starts at 0xFFFFFFFF
        mov crc_hi, null, inv
        set r3, 4
        shr r2, r4, 4 [15]
        nop [3]
        mov r5, pins_in              ; high half
        toggle pin REQ
        and r6, r5, 0xF0
        or r2, r2, r6                ; first byte
        set r0, 30
; Preamble (7 x 0x55) and start-of-frame delimiter (0xD5): 31 pairs of bits
; 1, 0 and then 1, 1.
        nop side 2 [2]
pl:     nop side 1 [5]
        jmp r0--, pl side 2 [5]
        nop side 1 [2]
        nop side 2 [2]
        mov osr, r2 side 1           ; t3 of the last delimiter bit
        out t, 1, feed               ; t4: bit 0 of the first byte
        jmp t, o0                    ; t5
; Data bits. zK / oK send bit K of a byte when it is 0 / 1. Each block takes
; the next bit at t0, passing it through the checksum unit, and chooses the
; next block at t5; one choice falls through to the next line.
z0:     out t, 1, feed side 1
        mov r4, pins_in              ; next byte: low half
        toggle pin REQ
        nop side 2 [1]
        jmp !t, z1
o1:     out t, 1, feed side 2
        shr r2, r4, 4 [1]
        nop side 1 [1]
        jmp t, o2
z2:     out t, 1, feed side 1
        nop [1]
        nop side 2 [1]
        jmp !t, z3
o3:     out t, 1, feed side 2
        nop [1]
        nop side 1 [1]
        jmp t, o4
z4:     out t, 1, feed side 1
        mov r5, pins_in              ; next byte: high half
        toggle pin REQ
        nop side 2 [1]
        jmp !t, z5
o5:     out t, 1, feed side 2
        and r6, r5, 0xF0
        or r2, r2, r6
        nop side 1 [1]
        jmp t, o6
z6:     out t, 1, feed side 1        ; the last bit of this byte goes into the checksum
        jbit r4.3, 0, z6end         ; VALID was low: no next byte
        mov osr, r2
        nop side 2 [1]
        jmp !t, z7
o7:     out t, 1, feed side 2
        nop [1]
        nop side 1
        jmp t, o0e
        jmp z0
o0e:    nop                          ; t5: early entry to o0
o0:     out t, 1, feed side 2
        mov r4, pins_in
        toggle pin REQ
        nop side 1 [1]
        jmp t, o1
z1:     out t, 1, feed side 1
        shr r2, r4, 4 [1]
        nop side 2 [1]
        jmp !t, z2
o2:     out t, 1, feed side 2
        nop [1]
        nop side 1 [1]
        jmp t, o3
z3:     out t, 1, feed side 1
        nop [1]
        nop side 2 [1]
        jmp !t, z4
o4:     out t, 1, feed side 2
        mov r5, pins_in
        toggle pin REQ
        nop side 1 [1]
        jmp t, o5
z5:     out t, 1, feed side 1
        and r6, r5, 0xF0
        or r2, r2, r6
        nop side 2 [1]
        jmp !t, z6
o6:     out t, 1, feed side 2
        jbit r4.3, 0, o6end
        mov osr, r2
        nop side 1 [1]
        jmp t, o7
z7:     out t, 1, feed side 1
        nop [1]
        nop side 2
        jmp t, o0e
        jmp z0

; End of the data: bit 6 of the last byte, from t2, then its bit 7. The
; checksum is complete; r6:r2 take the FCS.
z6end:  mov osr, crc_lo, inv         ; t2
        mov r2, crc_lo, inv side 2   ; t3
        mov r6, crc_hi, inv          ; t4
        jmp !t, z7end                ; t5
o7end:  out t, 1 side 2
        and r5, r5, 0x08             ; VALID in the second item
        and r4, r4, 0x80             ; data 1111 in the first
        nop side 1
        jmp t, x0e
        jmp y0
o6end:  mov osr, crc_lo, inv
        mov r2, crc_lo, inv side 1
        mov r6, crc_hi, inv
        jmp t, o7end
z7end:  out t, 1 side 1
        and r5, r5, 0x08
        and r4, r4, 0x80
        nop side 2
        jmp t, x0e
        jmp y0
; FCS bits, lowest byte first. yK / xK send bit K when it is 0 / 1. r6:r2
; move down by one byte for each byte sent. r5 is 0 when the source ended the
; frame properly; otherwise it spoils the FCS.
y0:     out t, 1 side 1
        or r5, r5, r4
        xor r6, r6, r5
        nop side 2 [1]
        jmp !t, y1
x1:     out t, 1 side 2
        shr r2, r2, 8 [1]
        nop side 1 [1]
        jmp t, x2
y2:     out t, 1 side 1
        shl r4, r6, 8
        or r2, r2, r4
        nop side 2 [1]
        jmp !t, y3
x3:     out t, 1 side 2
        shr r6, r6, 8
        sub r3, r3, 1
        nop side 1 [1]
        jmp t, x4
y4:     out t, 1 side 1
        set r4, 0 [1]
        nop side 2 [1]
        jmp !t, y5
x5:     out t, 1 side 2
        nop [1]
        nop side 1 [1]
        jmp t, x6
y6:     out t, 1 side 1
        mov osr, r2 [1]
        nop side 2 [1]
        jmp !t, y7
x7:     out t, 1 side 2
        jmp !r3, last1 [1]
        nop side 1
        jmp t, x0e
        jmp y0
x0e:    nop                          ; t5: early entry to x0
x0:     out t, 1 side 2
        or r5, r5, r4
        xor r6, r6, r5
        nop side 1 [1]
        jmp t, x1
y1:     out t, 1 side 1
        shr r2, r2, 8 [1]
        nop side 2 [1]
        jmp !t, y2
x2:     out t, 1 side 2
        shl r4, r6, 8
        or r2, r2, r4
        nop side 1 [1]
        jmp t, x3
y3:     out t, 1 side 1
        shr r6, r6, 8
        sub r3, r3, 1
        nop side 2 [1]
        jmp !t, y4
x4:     out t, 1 side 2
        set r4, 0 [1]
        nop side 1 [1]
        jmp t, x5
y5:     out t, 1 side 1
        nop [1]
        nop side 2 [1]
        jmp !t, y6
x6:     out t, 1 side 2
        mov osr, r2 [1]
        nop side 1 [1]
        jmp t, x7
y7:     out t, 1 side 1
        jmp !r3, last0 [1]
        nop side 2
        jmp t, x0e
        jmp y0
; End of frame: finish the last bit, TP_IDL (high for 300 ns more), then low
; for the rest of the gap between frames.
last0:  nop side 2 [1]               ; t3 .. t5
        jmp tpidl
last1:  nop side 1 [2]
tpidl:  nop side 1 [15]
        nop
        set r0, GAP side 0
rest:   jmp r0--, rest
        jmp !r5, idle
        halt                         ; the source ran out of data
