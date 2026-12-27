# Programmable Protocol Emulator for IHP CMOS5L

Vrajesh Kumar's Entry to the Jane Street protocol emulator ASIC competition
[1], [2].

This is the competition's requested write-up; it includes information on architecture
and instruction set, software, example protocols, verification, physical design and the use of AI tools.
The full instruction set and register map are in `docs/spec.md`, and the
reasoning behind individual decisions, with the measurements that drove
them(*cough* routing failed miserably ; also something from the reports about that probably *cough*),
 is in `docs/decisions.md`.

## 1. Overview

The chip is a set of four small processors (also referred to later as "cores", and "engines") built for
bit-level I/O. Each core runs a program from its own memory block and
drives its own pins. Every instruction takes a fixed, known number of clock
ticks, and the line coding of a protocol (bit timing, start and stop conditions, bit stuffing, NRZI or
Manchester coding, CRCs) is done by the program rather than by
protocol-specific hardware (but some of the cores are strictly better for certain things - maybe I should call this revolutionary new idea a "performance core"? I have three different types so maybe I'll even throw in a "super core").

Supporting a new protocol only requires a new program (great communication on my part to describe what a "Protocol Emulator" is so early in; you only had to check the repository titled that, go through the readme, have it point you to docs, and read some stuff here).

Programs have been written for UART, SPI, I2C (controller and target), a
low-speed USB device and 10BASE-T Ethernet (transmit and receive), and four protocols
can run at once, one per engine. A host, likely the RP2350 on the Tiny Tapeout demo
board, loads programs and exchanges data with the engines over SPI.

The design is laid out on an 8x4 Tiny Tapeout [3] tile in IHP's CMOS5L process
and passes routing, antenna, DRC and LVS checks. It meets 60 MHz at the
typical and fast timing corners but not at the slow corner (section 6). The
same RTL (mostly, I'm not making a latch on an FPGA - there's no space to save over a flip-flop doing that) runs on an FPGA board, where the host link and a UART transmitter
have been checked with test equipment (the rest have not been, mostly because turning on all the equipment and plugging in all the wires is not exactly riveting work, and I'm not lacking for the sort that, at least comparatively, is).

## 2. Architecture

### 2.1 Engines

Each engine has eight 16-bit registers, 8-bit input and output shift
registers, a transmit and a receive FIFO toward the host, a small data
memory, and a program memory of its own: one IHP SRAM block, of which a
program normally uses only a small part. Eight shared flags let the cores and
the host signal each other.

The four engines run the same instruction set but are not the same size.
Four full-size engines did not fit the tile's routing,
and the very first design couldn't store an ethernet frame, so changes were made:

| Engine | Program memory | FIFOs | Data memory | CRC unit | Shifter |
|---|---|---|---|---|---|
| 0, 1 | 256 words | 8 bytes | 4 bytes | no | single-bit |
| 2 | 512 words | 8 bytes | 4 bytes | yes | 0 to 15 places |
| 3 | 256 words | 16 bytes | 16 bytes | yes | 0 to 15 places |

The host can read each engine's sizes and units from its registers, so a
host program can check that an engine can run a given protocol before
loading it.

### 2.2 Instruction set

Instructions are 32 bits. Besides the opcode, each carries a condition (run
always, or only if the test flag is set or clear), a delay of up to 15 extra
ticks, and a side-set field that changes up to two pins on the instruction's
first tick at no extra cost. Side-set, the shift registers with automatic
push and pull, and the shift-direction setting are borrowed from the RP2040's
programmable I/O block [4]. The rest was chosen for the protocols the
competition names:

- Timing is deterministic: an instruction takes one tick plus its delay
  whether or not it is executed, and pin reads and writes have fixed
  latencies. This is what makes tick-exact protocol code possible.
- General-purpose registers and an ALU let a program count bytes, hold an
  address or compute a pointer, which helps reduce constant host intervention to do that.
- `wait` stalls on a pin level, on a change of either of two pins, or on a
  flag, and can give up after a timeout held in a register. Clock recovery
  in the USB program is built from timed waits.
- A CRC unit (engines 2 and 3) with a programmable polynomial, width and bit
  order is advanced by any one-bit shift. It covers the CRCs of USB,
  Ethernet, CAN, SD cards, Modbus and 1-Wire.
- `ldm` and `stm` access single bytes of the engine's own memory block, so
  the unused part of the block serves as a data buffer. The I2C target keeps
  its register map there and the Ethernet transmitter its frame.

Jump conditions only test bits that are already stored, never the result
being computed, which keeps the critical path short (section 6.3).

### 2.3 Host interface

The demo board's microcontroller has no private connection to the chip, so
the host link has to share the 24 I/O pins with the protocols. One input is
reserved as host select. While it is high, the SPI clock and data pins are
ordinary protocol pins; while it is low, the host owns them and the engines
keep running, seeing those inputs frozen at their last levels. A lock bit
can give all 24 pins to the engines once setup is finished.

The SPI clock is sampled by the chip clock rather than used as a clock, so
the whole design has a single clock domain, at the cost of limiting the SPI
clock to one eighth of the chip clock. Transfers carry an address and can
run as bursts; a byte leaves a receive FIFO only once all of its bits have
been shifted out, so an interrupted transfer loses nothing. The host can
write an engine's registers and memories while it is stopped. Reading them
back was removed to save area, so programs report values through their
receive FIFO.

### 2.4 Pins

Any engine can read any pin, but each output belongs to one engine at a
time, chosen by the host. Outputs are registered and inputs pass through a
two-stage synchroniser, so every pin has the same latency whichever engine
uses it. Bidirectional pins can be set to open-drain for I2C-style buses,
and the host enables pin drivers only after the programs have set their
idle levels.

## 3. Software

- `tools/pasm.py`: the assembler, with labels and named constants.
- `programs/`: the example protocol programs (section 4).
- `firmware/pe_host.py`: the host driver. It runs under MicroPython on the
  demo board's RP2350 or any other board, and under CPython on a PC, and
  includes host-side helpers for the USB and Ethernet programs.
- `firmware/ad3_host.py`: the same driver on a PC, using an Analog Discovery
  3's digital pins as the SPI link; used for the FPGA bring-up.
- `fpga/`: a build of the unchanged RTL for the PYNQ-Z2 FPGA board.

## 4. Example protocols

| Program | Role | Notes |
|---|---|---|
| `uart_tx.s`, `uart_rx.s` | UART transmitter and receiver | The receiver tolerates a 2% baud-rate mismatch |
| `spi_controller.s` | SPI controller, mode 0 | |
| `i2c_controller.s`, `i2c_target.s` | I2C controller and target | The target runs at 400 kHz with a 16-byte register map |
| `usb_ls_device.s` | Low-speed USB device | Engine 3; described below |
| `eth_tx.s`, `eth_rx.s` | 10BASE-T transmitter and receiver | Engines 2 and 3, either way round; described below |
| `eth_tx_stream.s` | 10BASE-T transmitter fed through the input pins | Engine 2 or 3; described below |

The USB device shows how much of a protocol an engine can do on its own. It
recovers the bit clock from the data transitions, undoes NRZI coding and bit
stuffing, checks the CRC of data packets, and answers within the bus
turnaround time without involving the host: it acknowledges good data and
answers IN tokens with either the packet the host has prepared or a NAK.
When sending it adds the sync pattern, bit stuffing, NRZI coding, CRC and
end-of-packet [5]. The host handles everything above packet level. Token
CRCs are not checked, because the CRC unit holds one polynomial at a time.

The Ethernet transmitter takes a frame the host has written into engine 2's
memory block, computes the frame check sequence in the CRC unit, and sends
preamble, frame and FCS in Manchester code, followed by the end-of-frame
pulse and periodic link pulses while idle [6], [7]. At 60 MHz a 10 Mbit/s
bit is six clocks, so the bit loop is unrolled and every half-bit edge lands
on its exact clock.

A second transmitter, `eth_tx_stream.s`, stores no frame. A source outside
the chip hands it four bits at a time on five input pins, and one output pin
asks for the next four. The program reads the pins and computes the frame
check sequence in the ticks left over between line changes, so frames can
follow each other at the full 10 Mbit/s with the standard's 9.6 us between
them, faster than the SPI link could supply them. On the demo board the
source is one of the RP2350's PIO state machines
(`firmware/eth_stream.py`). If it runs out of data inside a frame, the frame
ends with a wrong check sequence, so that a receiver drops it.

The Ethernet receiver runs on another engine at the same time. Manchester
code changes level in the middle of every bit, and sometimes between bits
too. The receiver waits for each mid-bit change, takes the bit, and has
exactly three ticks of work before it must watch the line again, just after
the point where a change between bits could fall. In those ticks it feeds
the CRC unit, stores each byte in its memory block and looks for the end of
the frame. Timing every bit from the one before means the sender's clock
does not have to match. The host reads the frame out before the next one can
be received. Engine 2 has room for a full-size frame, engine 3 for 636 bytes.

Jitter is the receiver's limit. At six clocks per bit it accepts changes up
to 8 ns from their ideal place; the standard asks for 13.5 ns [13]. At that
extreme the short and long gaps between changes overlap, so telling them
apart takes a clock averaged over many bits, which this program does not
have.

### 4.1 Other protocols

The instruction set was checked on paper against several protocols that
have not been written: 1-Wire, WS2812 LED data, PS/2, SD cards in SPI mode,
CAN, HDLC, SpaceWire at its 10 Mbit/s start-up rate, and JTAG and SWD
controllers. Each fits the timing rules and, where it needs a CRC, the CRC
unit.

The real limit is data rate rather than line timing. Engines work out of
small FIFOs and their memory block, and the SPI host link moves under
1 MB/s. Bursts can run at full line rate from on-chip buffers, as the
Ethernet transmitter does with a whole frame, but a continuous stream faster
than the host link, such as back-to-back Ethernet frames or video, cannot be
fed through it. Because an engine can read a group of input pins in one
instruction, a faster source wired to spare inputs can feed it directly, as
`eth_tx_stream.s` shows. This serves one engine at a time, since the source
needs five of the seven spare inputs.

## 5. Verification

### 5.1 Approach

Verification uses cocotb [8] and Icarus Verilog at four levels:

| Level | What it covers |
|---|---|
| Single engine | Every instruction, the timing rules, FIFOs, the CRC unit and both shifter variants, plus the protocol programs against bus models |
| Whole chip | Through the pins only: the host link, registers, program loading, pin sharing, every example program, four protocols at once, and the host driver itself |
| Gate level | The whole-chip tests on the netlist from the final layout |
| FPGA sources | The whole-chip tests on the source set the FPGA build uses |

All 19 single-engine and 25 whole-chip tests pass at every level that
applies.

Protocols are checked against models of the device at the other end of the
wire rather than against the engine's own expectations: UART, an SPI target,
an I2C controller and target with clock stretching, a low-speed USB host,
a 10BASE-T receiver that decodes frames and checks the FCS independently,
and a 10BASE-T sender with adjustable rate and jitter. Timing is checked as
well as data. The UART, USB and Ethernet tests require every transmitted edge on its exact tick, and the
receivers are run against senders with deliberate clock errors: 2% for
UART, the 1.5% the USB specification allows for low speed [5], and 1% for
Ethernet.

The whole-chip tests talk to the design only through its pins, with an SPI
host model timed in nanoseconds as on the real board. That is what lets the
same tests run on the gate-level netlist, where internal signals have no
names. The host driver that will run on the board is also run against the
RTL, through cocotb's bridge between blocking code and the simulation.

To check that the tests can catch bugs, faults were inserted into the RTL
one at a time (for example, pins not frozen during a host transfer, or
program writes allowed while an engine runs); each was caught. The tests
also found one real bug, in how the host link counted clock edges at the
start of a transfer.

### 5.2 Hardware

The unchanged RTL was built for a PYNQ-Z2 board [9] at 60 MHz, with the
memory blocks and latch-based storage replaced by FPGA equivalents. An
Analog Discovery 3 [10] serves as both host and test equipment. On the board, the
self-test passes (chip ID, every engine's size registers, a program on each
engine, the shared flags), and a UART transmitter's output decodes
correctly on the logic analyser.

Bring-up also turned up two quirks of the Analog Discovery's SPI function,
not of the design: it samples data late in the bit at low clock rates, and
it drops the last few bits of each transfer. Both were found by sweeping
the clock rate and reading back known values, and both are worked around
in the host script. `firmware/hw_checks.py` loads four checks that run
without the host, one per engine, so the analyser can watch them; they pass
in simulation and have not yet been run on the board.

### 5.3 UVM testbench

A UVM testbench is being written separately by the author.

### 5.4 Not yet verified

Only the host link, the self-test and UART transmit have run on hardware.
The chip's timing is verified only by static analysis at the three corners
the process provides, and CMOS5L pads have no characterised figures yet
[2]. The USB device has been tested against a host model, not a real
computer.

## 6. Physical design

### 6.1 Floorplan

The tile is 1.72 x 0.71 mm. Signals route on Metal2 to Metal4, and Metal3 is
the only horizontal routing layer, which made horizontal wiring the scarce
resource throughout. The four SRAM blocks sit in the corners, each next to
its engine. The method for adding IHP SRAM blocks to a tile follows Ken
Pettit's walkthrough [11].

### 6.2 Getting it to route

The first four-engine layouts did not route, and the final design is the
result of a series of runs, each read for where and why it failed. The main
steps were:

1. Synthesising for area instead of speed, which removed most of the
   buffers the timing-driven recipe had added.
2. Trimming engines 0 and 1, moving the FIFOs and data memories to
   latch-based storage behind clock gates, and removing host read-back of
   registers: together about 18% fewer cells.
3. Swapping the positions of two memory blocks, after a third of the
   remaining violations turned up over the largest one, and turning on
   routability-driven placement.
4. Tuning how much routing capacity the global router reserves, and keeping
   standard cells out of a narrow band along the memory blocks' pin edges,
   which had caused violations that stayed in one place run after run.

Once it routed, the largest timing gain came from the wire model used
during placement and repair. Those steps took wire capacitance from the
technology file, which gives about half of what sign-off extraction finds,
so they worked from timing several nanoseconds better than the real
result. Setting the capacitance per layer to match the extraction cut the
slow-corner shortfall from 4.2 ns to 1.6 ns. Repeating the slew and
capacitance repair after global routing, once it could see realistic wire
loads, cut it to 0.5 ns and removed about 70% of the slew and capacitance
warnings. Making the timing repair at that stage aim for 0.6 ns to spare,
instead of stopping as soon as its own estimate was met, and simplifying the
write path of the program memories left one failing path, at 0.35 ns.

The last runs took longer than GitHub's six-hour job limit, so the layout
is hardened locally with the same Tiny Tapeout flow [12], and the GDS
workflow publishes the committed result.

### 6.3 Results and timing

The final layout has no routing, antenna, DRC or LVS violations, and hold
timing is met at every corner. Setup timing is met at 60 MHz at the typical
(1.2 V, 25 C) and fast corners.

At the slow corner (1.08 V, 125 C, slow silicon) one path misses by
0.35 ns, which limits the chip to about 58.7 MHz there. It runs from the
read output of engine 2's memory block through the instruction decode back
to the same block's enable input, and contains a wire that the router took
851 um to lay between points 201 um apart. The memory block alone takes
6.8 ns from clock to data at that corner. A register after the memory read
would give a wide margin, but it adds a tick to every instruction and
changes the timing of every program, so the design is specified for 60 MHz
at typical conditions. The process provides timing
data only for these three corners, so intermediate cases, such as slow
silicon at nominal supply and moderate temperature, cannot be checked
directly; a rough scaling estimate suggests they would pass.

Work in progress (`docs/decisions.md`) is reducing the slow-corner shortfall
and the remaining electrical design-rule warnings (fanout, slew and
capacitance) through flow settings, without changing instruction timing.

## 7. Use of AI tools

The competition allows AI tools and asks entrants to describe their use
[2]. Claude (Anthropic) was used throughout. The author made the design
decisions, ran the layout flow and chose its settings, built the FPGA
prototype and debugged it on the bench, and reviewed and edited the
results. Claude researched the process, cell library and flow, proposed the
architecture and instruction set, and wrote most of the RTL, the assembler,
the example programs, the cocotb tests and bus models, the host software and
the documentation, and analysed the reports of each layout run.

Code was checked by simulation and by the tools it was written for, and
claims about the layout were checked against the flow's own reports.
`docs/ai_usage.md` lists each piece of AI-written work with how it was
checked.

## References

[1] Jane Street, "Protocol emulator ASIC competition," Jane Street Tech
Blog. <https://blog.janestreet.com/protocol-emulator-asic-competition/>

[2] Jane Street ASIC competition organisers, "Protocol emulator ASIC
competition: update and FAQ," email to entrants, 9 Oct. 2026.

[3] Tiny Tapeout, "Tiny Tapeout." <https://tinytapeout.com/>

[4] MicroPython, "rp2 — functionality specific to the RP2040," MicroPython
documentation. <https://docs.micropython.org/en/latest/library/rp2.html>

[5] USB Implementers Forum, *Universal Serial Bus Specification*, rev. 2.0,
Apr. 2000, secs. 7.1.8, 7.1.9 and 7.1.11.

[6] *IEEE Standard for Ethernet*, IEEE Std 802.3, clause 14, "Twisted-pair
medium attachment unit (MAU) and baseband medium, type 10BASE-T."

[7] University of New Hampshire InterOperability Laboratory, "10BASE-T MAU,"
knowledge base.
<https://www.iol.unh.edu/sites/default/files/knowledgebase/ethernet/10basetmau.pdf>

[8] cocotb contributors, *cocotb* documentation. <https://docs.cocotb.org/>

[9] TUL, *PYNQ-Z2 Reference Manual*, v1.0.

[10] Digilent, *Analog Discovery 3 Specifications*.
<https://assets.testequity.com/te1/Documents/pdf/digilent/Digilent_Analog-Discovery-3-Specifications_1123.pdf>

[11] K. Pettit, "Adding an IHP SRAM macro to a CMOS5L tile."
<https://kdp1965.github.io/ihp-um-janestreet-prism/ihp_sram_macro.html>

[12] Tiny Tapeout, "Local hardening."
<https://tinytapeout.com/guides/local-hardening/>

[13] University of New Hampshire InterOperability Laboratory, "Embedded MAU
Test Suite," v5.2, test 14.2.2, citing IEEE Std 802.3-2008, sec.
14.3.1.3.1.
<https://www.iol.unh.edu/sites/default/files/testsuites/ethernet/CL14_MAU/MAU_Test_Suite_v5.2.pdf>
