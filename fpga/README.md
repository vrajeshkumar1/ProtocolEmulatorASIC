# FPGA build for the PYNQ-Z2

The design from `src/` on the PYNQ-Z2's FPGA (a Zynq XC7Z020) at the chip's
60 MHz clock, with its 24 pins on the board's headers, so that the programs
and host software can be tested on real hardware before the chip exists.

Only two kinds of block are replaced. The IHP memory blocks become block
RAM with the same ports (`fpga_ram.v`), and the latch-based FIFO and data
memory storage becomes flip-flops (`pe_lmem_ff.sv`), since latches behind
clock gates do not suit an FPGA. Every other source file is used unchanged,
and the whole-chip tests pass on this source set
(`python fpga/sim_fpga_sources.py`).

## Build and load

```sh
vivado -mode batch -source fpga/build.tcl
```

The bitstream and timing reports go to `fpga/build/`; the build meets
60 MHz. To load it, set boot jumper JP1 to JTAG, connect micro-USB port J8,
and use the Vivado hardware manager [1]. BTN0 resets the design; the LEDs
show clock lock, reset, host activity and `uo_out[0]`.

## Pins

| Design pins | Board |
|---|---|
| `ui_in[0..7]` | Pmod JA (pins 1–4, then 7–10) |
| `uo_out[0..7]` | Pmod JB (pins 1–4, then 7–10) |
| `uio[0..7]` | Arduino header AR0–AR7 (with the board's 200 ohm series resistors) |

FPGA pin numbers are in `pynq_z2.xdc`. Host select (`ui_in[0]`) has a
pull-up, so the design sees no host while nothing is connected.

## Host and test equipment

The host is either a MicroPython board running `firmware/pe_host.py`, or an
Analog Discovery 3 driven from a PC by `firmware/ad3_host.py` [2]. The SPI
link uses JA1 (host select), JA2 (clock), JA3 (data in) and JB1 (data out),
plus ground.

```
python firmware/ad3_host.py           # self-test
python firmware/ad3_host.py --uart    # then leave a UART transmitter running on JB7
python firmware/ad3_host.py --all     # then leave four protocol checks running, one per engine
```

The `--all` checks (`firmware/hw_checks.py`) keep running after the script
exits, so the same instrument can then watch them in WaveForms: a UART line
echo, an I2C target, a repeating Ethernet frame and a repeating SPI message.
The script prints the pins and expected data for each.

Two quirks of the Analog Discovery's SPI function had to be worked around,
both found on the board: at low clock rates it samples data late in the
bit, so the link runs at 4 MHz, and it drops the last few bits of each
transfer, so each transfer is padded with bits the chip discards. The
script's `--sweep`, `--mosi` and `--diag` modes are the checks used to find
them.

## Status

The bitstream builds and meets timing, the self-test passes on the board,
and the UART transmitter's output decodes correctly on the logic analyser.
The `--all` checks pass in simulation but have not yet been run on the
board.

## References

[1] TUL, *PYNQ-Z2 Reference Manual*, v1.0.

[2] Digilent, *Analog Discovery 3 Specifications*.
<https://assets.testequity.com/te1/Documents/pdf/digilent/Digilent_Analog-Discovery-3-Specifications_1123.pdf>
