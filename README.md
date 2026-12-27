![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg)

# ProtocolEmulatorASIC

A programmable protocol emulator chip for the Jane Street protocol emulator
ASIC competition, built on a Tiny Tapeout tile in IHP's 130 nm CMOS5L
process.

The chip has four small heterogeneous cores designed for bit-level I/O, with instructions
executing deterministically (2 clock cycles for operations accessing SRAM, 1 for all others) so protocols are
written as programs: UART, SPI, I2C, a low-speed USB device and 10BASE-T
Ethernet, both ways, all run on the same hardware, up to four at once. A
host loads the programs over SPI.

The write-up, [`docs/writeup.md`](docs/writeup.md), covers the architecture,
instruction set, verification, layout and hardware results in one place.

## Status

- **RTL**: complete; passes the single-engine and whole-chip test suites at
  RTL and on the gate-level netlist of the layout.
- **Layout**: passes routing, antenna, DRC and LVS. Meets 60 MHz at the
  typical and fast corners; one path limits the slow corner to about 58.7 MHz
  (writeup, section 6.3). Work on that and on the remaining electrical
  warnings is ongoing.
- **FPGA prototype**: the same RTL runs on a PYNQ-Z2 board; the host link,
  self-test and a UART transmitter have been checked with test equipment, others are expected to shortly be too.
  Would have been done before the GDS flow but particularly congested routing for this design, so that was done first to not have
  to test a design that won't route.
- **UVM testbench**: in progress, not very far yet though. Has been disrupted quite often by me working on the other bits of this project.

## Repository

| Path | Contents |
|---|---|
| `docs/writeup.md` | The competition write-up |
| `docs/spec.md` | Instruction set, host interface and pins |
| `docs/decisions.md` | Design decisions and the measurements behind them |
| `docs/ai_usage.md` | What was written with AI tools and how it was checked |
| `src/` | RTL and layout configuration |
| `programs/` | Example protocol programs |
| `tools/pasm.py` | Assembler |
| `test/` | cocotb tests: `test/engine/` for one engine, `test/test.py` for the whole chip through its pins |
| `firmware/` | Host driver (MicroPython or a PC) |
| `fpga/` | FPGA build for the PYNQ-Z2 |
| `local_build/` | The hardened layout (built locally; see below) |

## Running the tests

```
pip install -r test/requirements.txt
python test/engine/run.py      # one engine
cd test && make                # whole chip, through its pins
```

Both need Icarus Verilog. Simulation models of the memory blocks are
included, so no PDK is needed. To assemble a program:

```
python tools/pasm.py programs/uart_tx.s
```

## Layout

Hardening takes longer than a GitHub job may run, so it is done locally
with the Tiny Tapeout flow
(<https://www.tinytapeout.com/guides/local-hardening/>, PDK
`ihp-sg13cmos5l`), and the result is committed in `local_build/`. The `gds`
workflow publishes it and runs the Tiny Tapeout precheck and gate-level
tests.

## Licence

Apache License 2.0. Files from other projects keep their own notices; see
`NOTICE.md`.
