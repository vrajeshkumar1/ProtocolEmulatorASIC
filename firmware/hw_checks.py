# SPDX-FileCopyrightText: (c) 2026 Vrajesh Kumar
# SPDX-License-Identifier: Apache-2.0
"""Protocol checks for the FPGA build (or the chip) that run with no host
after loading, so the Analog Discovery can be handed to WaveForms to watch
them. All four engines run at once:

  engine 0  UART line echo, 115200 8N1: receives on in3 (ui_in[3], JA4) and,
            after each line feed, sends the line back on out4 (uo_out[4], JB7)
  engine 1  I2C target at address 0x42 on io6 (SCL, AR6) and io7 (SDA, AR7),
            programs/i2c_target.s, register map preset to "PROTOCOL EMU 1.0"
            (16 bytes); needs pull-ups on both lines
  engine 2  10BASE-T: the same 60-byte frame over and over on out6 (TD+, JB9)
            and out7 (TD-, JB10), programs/eth_tx.s with the host's part
            (frame length, shared flag 5) replaced by a fixed length
  engine 3  SPI controller, mode 0, 1 MHz: "SPI!" every 0.2 ms on io0 (CS,
            AR0), io1 (MOSI, AR1), io3 (SCK, AR3); io2 (MISO, AR2) is read
            but not used

The same function is used by test_hardware_checks in test/test.py, with
faster clock settings, and by firmware/ad3_host.py --all on the board.
"""

UART_ECHO = """
; Receives bytes into a buffer in the memory block; after a line feed, sends
; the whole line back. 8 ticks per bit (CLKDIV 64: 115,385 baud at 60 MHz).
; A line longer than 64 bytes wraps round the buffer instead of running into
; the program.
.define RX in3
.define TX out4
.define BUF 960                      ; 64 bytes, words 240..255
        nop               side 1     ; line idle high
line:   set r2, 0                    ; bytes stored
        wait pin RX, 0               ; start bit of the first byte
        jmp first
next:   wait pin RX, 0               ; start bit of a later byte
        and r2, r2, 63               ; store the byte before it: 5 ticks
        add r1, r2, BUF
        stm r3, [r1]
        add r2, r2, 1
        set r0, 7          [5]       ; 11 ticks after the edge: middle of bit 0
        jmp rbit
first:  set r0, 7          [9]
rbit:   in pin RX, 1
        jmp r0--, rbit         [6]
        mov r3, isr                  ; middle of the stop bit
        cmp r3, 10
        jmp ne, next                 ; not a line feed: wait for the next byte
        and r2, r2, 63               ; line feed: store it, send the line
        add r1, r2, BUF
        stm r3, [r1]
        set r1, BUF
send:   ldm r3, [r1]      side 1     ; stop bit of the byte before: 8 ticks
        mov osr, r3       side 1 [2]
        add r1, r1, 1     side 1 [1]
        nop               side 0 [7] ; start bit
tbit:   out pin TX, 1
        jmp !osre, tbit        [6]
        jmp r2--, send    side 1     ; r2 = bytes before the line feed
        jmp line          side 1
"""

SPI_LOOP = """
; Four bytes from the memory block, CS low around them, 4 ticks per bit;
; side-set target 0 = SCK, target 1 = CS (side 2: CS high; 0: SCK low; 1: SCK high).
.define CS   io0
.define MOSI io1
.define MISO io2
.define SCK  io3
.define MSG  960
        set dir MOSI, 1
        set dir SCK, 1
        set dir CS, 1
frame:  set r1, MSG       side 2 [15]
        set r2, 3         side 2 [15]
        nop               side 0 [3]  ; CS low
byte:   ldm r3, [r1]      side 0
        mov osr, r3       side 0
        add r1, r1, 1     side 0
bit:    out pin MOSI, 1   side 0 [1]
        in pin MISO, 1    side 1
        jmp !osre, bit
        jmp r2--, byte    side 0
        nop               side 0 [3]
        set r4, 40        side 2      ; CS high, then a pause
pause:  jmp r4--, pause   side 2 [15]
        jmp frame         side 2
"""

ETH_HOST_PART = """send:   irq clear 5
        pull
        mov r3, osr                  ; frame length, low byte
        pull
        mov r4, osr
        shl r4, r4, 8
        or r3, r3, r4                ; frame length
"""

I2C_ADDRESS = 0x42
I2C_MAP = list(b"PROTOCOL EMU 1.0")              # 16 bytes
SPI_MSG = list(b"SPI!")
ETH_FRAME = ([0xFF] * 6 + [0x02, 0x00, 0x00, 0x00, 0x00, 0x01, 0x88, 0xB5]
             + list(b"PROTOCOL EMULATOR ASIC, 10BASE-T TEST FRAME"))
ETH_FRAME = ETH_FRAME + [0] * (60 - len(ETH_FRAME))


def eth_repeat_source(eth_tx_source, length):
    """programs/eth_tx.s with the length taken as a constant and shared flag 5
    left set, so that it sends the frame over and over."""
    assert ETH_HOST_PART in eth_tx_source
    return eth_tx_source.replace(ETH_HOST_PART, "send:   set r3, %d\n" % length)


def start_all(chip, assemble, eth_tx_source, i2c_target_source,
              uart_clkdiv=64, spi_clkdiv=14):
    """Load and start all four checks. assemble: tools/pasm.assemble."""
    c = chip
    c.enable(0)
    c.restart(0x0F)

    c.load(0, assemble(UART_ECHO).words)
    c.configure(0, clkdiv=uart_clkdiv, side0="out4")

    c.load(1, assemble(i2c_target_source).words)
    c.write_memory(1, 1008, I2C_MAP)
    c.configure(1, out_dir=1, in_dir=1)
    c.set_reg(1, 7, I2C_ADDRESS << 1)

    c.load(2, assemble(eth_repeat_source(eth_tx_source, len(ETH_FRAME))).words)
    c.write_memory(2, 528, ETH_FRAME)
    c.configure(2, side0="out6", side1="out7")
    c.set_crc(2, 0xEDB88320, 32)

    c.load(3, assemble(SPI_LOOP).words)
    c.write_memory(3, 960, SPI_MSG)
    c.configure(3, clkdiv=spi_clkdiv, out_dir=1, in_dir=1, side0="io3", side1="io0")

    c.pins(out={4: 0, 6: 2, 7: 2}, io={0: 3, 1: 3, 3: 3, 6: 1, 7: 1}, open_drain=[6, 7])
    c.enable(0x0F)
    c.set_flags(1 << 5)
    c.drive(out=[4, 6, 7], io=[0, 1, 3, 6, 7])


def eth_expected():
    """The frame as it appears on the line after the delimiter, FCS included."""
    import zlib
    return ETH_FRAME + list(zlib.crc32(bytes(ETH_FRAME)).to_bytes(4, "little"))
