![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg)

# ProtocolEmulatorASIC

A programmable protocol emulator ASIC: four small processors ("engines") that
speak serial protocols in software, designed for the Jane Street protocol
emulator ASIC competition on an 8x4 Tiny Tapeout tile in IHP CMOS5L (130 nm).

Every instruction takes a fixed number of clock ticks, so a program is also a
timing diagram, and the line coding of a protocol (bit timing, start and stop
conditions, bit stuffing, NRZI or Manchester coding) is done in instructions
rather than in protocol-specific hardware. UART, SPI, I2C, a low-speed USB
device and a 10BASE-T Ethernet transmitter are written as programs; none of
them is built into the hardware. Four protocols can run at once, one per
engine.

**Start with [`docs/writeup.md`](docs/writeup.md)**: architecture, instruction
set, programs, verification, physical design, hardware results and the use of
AI tools, in one document.

## Highlights

- Custom 32-bit instruction set with tick-exact timing, side-set pin changes,
  waits with timeouts, a configurable CRC unit and byte access to each
  engine's own memory block; an assembler (`tools/pasm.py`) and seven
  example programs from 5 to 232 instructions.
- Low-speed USB device: clock recovery from the data transitions, NRZI, bit
  stuffing, CRC16 and the handshake within the bus turnaround time, all in
  instructions. 10BASE-T transmit: Manchester coding with every half-bit
  change on the exact clock, and the frame check sequence in the CRC unit.
- Verification at five levels: 19 single-engine tests, 21 whole-chip tests
  through the pins against bus models (UART, SPI, I2C, USB host, 10BASE-T
  receiver), the same tests on the gate-level netlist of the layout and on
  the FPGA sources, and checks on an FPGA board with an Analog Discovery 3.
- Layout passes routing, antenna, DRC and LVS; 60 MHz at the typical and fast
  corners. Getting four engines and four memory blocks to route took a series
  of measured changes, recorded in `docs/writeup.md`, section 6.

## Status

| Part | State |
|---|---|
| Specification (`docs/spec.md`) | v0.5, implemented |
| Assembler (`tools/pasm.py`) | Working |
| Engine (`src/pe_engine.sv`) | Passes 19 simulation tests |
| Whole chip (`src/project.sv`, `pe_spi.sv`, `pe_regs.sv`, `pe_pins.sv`) | Passes 21 whole-chip simulation tests, at RTL and on the gate-level netlist of the layout |
| Example programs (`programs/`) | UART, SPI, I2C, low-speed USB device and 10BASE-T transmit, each run in simulation against a model of the other end |
| Layout | Passes routing, antenna, DRC and LVS; timing met at 60 MHz at the typical and fast corners, about 47.5 MHz at the slow corner (`docs/writeup.md`, section 6.3). Hardened locally; the GDS is in `local_build/` |
| Host software (`firmware/`) | Driver tested against the RTL; on the FPGA board through an Analog Discovery 3 |
| FPGA build for the PYNQ-Z2 (`fpga/`) | Meets 60 MHz; host link, self-test and UART transmit checked on the board |
| UVM testbench | In progress |

## Layout of the repository

| Path | Contents |
|---|---|
| `docs/writeup.md` | Design and verification write-up for the competition |
| `docs/spec.md` | Instruction set, host interface, pins |
| `docs/decisions.md` | What was decided, what is deferred, what is still open |
| `docs/ai_usage.md` | Which parts an AI tool wrote and how each was checked |
| `docs/info.md` | Tiny Tapeout datasheet page |
| `programs/` | Example protocol programs |
| `firmware/` | Host software: driver for the demo board's RP2350 (MicroPython), other boards, or an Analog Discovery 3 from a PC |
| `fpga/` | Build of the design for the PYNQ-Z2 FPGA board |
| `tools/pasm.py` | Assembler |
| `src/` | Hardware source and the layout configuration |
| `test/` | Simulation tests (cocotb, Icarus Verilog). `test/test.py` tests the whole chip through its pins, with the SPI host model in `test/host.py`; `test/engine/` tests one engine on its own |
| `local_build/` | The hardened layout, committed because the flow takes longer than a GitHub job may run |
| `odb_stripes.py`, `librelane_plugin_jsasic_pdn.py` | Layout-flow step that powers the memory blocks |

## Running the tests

```
pip install -r test/requirements.txt
python test/engine/run.py      # one engine: instruction and protocol tests
cd test && make                # the whole chip, through its pins
```

Both need Icarus Verilog. The memory block's simulation model is in
`test/ihp_sram/`, so no PDK is needed.

To assemble a program and see its words and label addresses:

```
python tools/pasm.py programs/uart_tx.s
```

## Running the layout flow

The layout takes longer than a GitHub job may run, so it is hardened locally,
following https://www.tinytapeout.com/guides/local-hardening/ with the PDK set
to `ihp-sg13cmos5l`, and the result is committed in `local_build/`. The `gds`
workflow publishes that result and runs the Tiny Tapeout precheck and the
gate-level tests on it. Any change to `src/` needs a new local harden.

Host software and the FPGA build: see `firmware/README.md` and
`fpga/README.md`.

## Licence

Apache License 2.0 (`LICENSE`). Files taken from other projects are under the
same licence and keep their own copyright notices; `NOTICE.md` lists them.
