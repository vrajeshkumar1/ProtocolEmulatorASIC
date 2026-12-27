# SPDX-FileCopyrightText: (c) 2026 Vrajesh Kumar
# SPDX-License-Identifier: Apache-2.0
"""Continuous Ethernet transmission: the RP2350's side of
programs/eth_tx_stream.s. One PIO state machine hands the frames to the chip
through ui_in[3..7], four bits at a time, while the chip sends them. The SPI
link is used only to set the engine up.

On the Tiny Tapeout demo board (version 3):

    from machine import Pin
    import rp2
    from pe_host import TTBoardLink, Chip
    from programs import PROGRAMS
    from eth_stream import EthernetStream, state_machine
    chip = Chip(TTBoardLink())
    eth = EthernetStream(chip, PROGRAMS, state_machine())
    eth.send([frame1, frame2, frame3])
"""

from array import array

import rp2
from pe_host import ST_HALTED

# RP2350 pins on the demo board, version 3 (ttboard/pins/gpio_map_dbv3.py).
UI_IN3 = 20            # VALID; ui_in[4..7], the data, are the next four
UO_OUT5 = 38           # REQ


@rp2.asm_pio(out_init=(rp2.PIO.OUT_LOW,) * 4, sideset_init=rp2.PIO.OUT_LOW,
             out_shiftdir=rp2.PIO.SHIFT_RIGHT, fifo_join=rp2.PIO.JOIN_TX)
def nibble_source():
    # Side-set: VALID. Out pins: data. In pin 0: REQ. A frame in the FIFO is
    # one word with its number of bytes less one, then the bytes, four to a
    # word, lowest first.
    wrap_target()
    pull(block)                 .side(0)      # between frames: VALID low
    out(x, 32)                  .side(0)
    label("byte")
    mov(pins, invert(null))     .side(0)      # 1111: next byte not there yet
    pull(ifempty, block)        .side(0)
    out(pins, 4)                .side(0) [2]  # data settles before VALID rises
    wait(1, pin, 0)             .side(1)
    out(pins, 4)                .side(1)
    wait(0, pin, 0)             .side(1)
    jmp(x_dec, "byte")          .side(1)
    mov(pins, null)             .side(0)      # 0000: end of the frame
    wait(1, pin, 0)             .side(0)
    wait(0, pin, 0)             .side(0)
    wrap()


def state_machine(sm=4, valid=UI_IN3, req=UO_OUT5):
    """State machine number sm (4 to 7 are in PIO block 1), not yet running.
    A PIO block reaches 32 pins, so for REQ on pin 38 the whole block is
    moved to pins 16..47; nothing else may be using the block."""
    from machine import Pin
    if req > 31:
        rp2.PIO(sm // 4).gpio_base(16)
    return rp2.StateMachine(sm, nibble_source, out_base=Pin(valid + 1),
                            sideset_base=Pin(valid), in_base=Pin(req))


def pack(frames):
    """The words nibble_source() expects, for a list of frames. A frame is
    the destination address to the end of the data; short ones are padded to
    60 bytes."""
    words = array("I")
    for frame in frames:
        data = bytearray(frame)
        data.extend(bytes(max(0, 60 - len(data))))
        words.append(len(data) - 1)
        data.extend(bytes(-len(data) % 4))
        for i in range(0, len(data), 4):
            words.append(data[i] | data[i + 1] << 8 | data[i + 2] << 16 | data[i + 3] << 24)
    return words


class EthernetStream:
    """TD+ on out6, TD- on out7, REQ on out5, in3..in7 from the state
    machine. Engine 2 or 3."""

    def __init__(self, chip, programs, sm, engine=2):
        self.chip = c = chip
        self.E = engine
        self.sm = sm
        c.stop(engine)
        c.load(engine, programs["eth_tx_stream"])
        c.configure(engine, side0="out6", side1="out7")
        c.set_crc(engine, 0xEDB88320, 32)
        c.pins(out={5: engine, 6: engine, 7: engine})
        self.restart()
        c.drive(out=[5, 6, 7])

    def restart(self):
        """Start both sides afresh, also after the source ran out of data."""
        c, sm = self.chip, self.sm
        c.stop(self.E)
        sm.active(0)
        while sm.tx_fifo():            # restart() leaves the FIFO as it is
            sm.exec("pull(noblock)")
        sm.restart()                   # back to the first instruction
        sm.active(1)                   # VALID goes low
        c.restart(1 << self.E)
        c.start(self.E)

    def failed(self):
        """True if the source ran out of data inside a frame. That frame went
        out with a wrong FCS; the engine has stopped until restart()."""
        return bool(self.chip.status(self.E) & ST_HALTED)

    def send(self, frames):
        """Send a list of frames, one straight after the other. Returns when
        the last words are in the state machine's FIFO. Pack the frames
        beforehand (pack()) and pass the result to send_words() to leave no
        gap between two calls."""
        self.send_words(pack(frames))

    def send_words(self, words):
        self.sm.put(words)
