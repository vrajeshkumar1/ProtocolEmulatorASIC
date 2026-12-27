# Changelog

Written 26 December 2026 from the git history (41 commits, up to `8785d7c`).
Newest first. Each entry lists removals separately. Reasons and measurements
are in `docs/decisions.md`.

## Summary of removals

- **RTL (`src/*.sv`, `src/*.v`)**: between 14 November and 26 December only
  the licence headers changed. On 27 December the 24-bit buffer for host
  program writes was removed (below).
- **Tests**: no protocol or whole-chip test has been removed. The two that
  went on 12 November tested the memory probe that the engines replaced.
  Counts have only gone up, to 25 whole-chip tests.
- **Layout settings**: no setting present in the first routed layout
  (18 November) has been removed.
- **Files**: three deleted in total: `src/project.v` (template example),
  `SETUP.md` (first-time setup steps) and `firmware/hwtest.txt` (empty).
- **Documentation**: the largest cut, on 7 December; see below.

## 27 December, run 8 (not yet committed)

- Changed: `local_build/` replaced with run 8, which meets 60 MHz at all
  three corners and has no slew violations.
- Changed: timing statements in `README.md`, `docs/info.md` and the write-up
  to match. The write-up's paragraph on work in progress and its estimate for
  conditions between the corners were removed, since both were about the
  shortfall that is gone.
- Changed: one comment in `src/config.json`. No setting or RTL changed.

## 26 and 27 December (`265b7d2`, `861ccfd`)

- Added: 10BASE-T receiver (`programs/eth_rx.s`), its host driver
  (`EthernetReceiver` in `firmware/pe_host.py`), a sender model and two
  whole-chip tests (21 to 23).
- Added: streaming 10BASE-T transmitter (`programs/eth_tx_stream.s`), the
  RP2350's side of it (`firmware/eth_stream.py`), a model of the PIO in
  `test/models.py` and `test_ethernet_stream` (24 whole-chip tests).
- Changed: the driver's `Ethernet` helper can also run on engine 3, and
  refuses a frame that is too long for the engine. Default behaviour is the
  same.
- Changed: documents that said Ethernet receive was not written.
- Changed: the description in `info.yaml` now mentions Ethernet.
- Changed: `src/config.json` for run 7. `SYNTH_STRATEGY` back to `AREA 0`
  after run 6 failed, and `GRT_RESIZER_SETUP_SLACK_MARGIN` added at 0.6.
- Changed: program memory is written one byte at a time (`src/pe_regs.sv`,
  `src/project.sv`, `src/pe_engine.sv`; test bench
  `test/engine/tb_engine.sv` and `docs/spec.md` to match).
- Added: `test_single_byte_writes` (25 whole-chip tests).
- Changed: `local_build/` replaced with run 7, which has the change above;
  slow-corner figures in `README.md`, `docs/info.md` and the write-up.
- Changed: `src/config.json` for run 8: `GRT_DESIGN_REPAIR_MAX_SLEW_PCT`
  added at 70.
- Removed: `wbuf_q`, the 24-bit buffer that change replaces. Nothing else.

## 26 December (`8785d7c`)

- Changed: `local_build/` replaced with run 5; `SYNTH_STRATEGY` `AREA 0` to
  `AREA 2` for run 6; slow-corner figures in `README.md` and the write-up
  (55 to 58 MHz).
- Fixed: `tools/synth_explore.sh` deleted its run folder without recreating
  it, so it did nothing.
- Added: run 5 results and the comparison of nine synthesis recipes in
  `docs/decisions.md`.
- Moved: one paragraph in `docs/decisions.md`, back to the run 2a entry it
  belongs to.
- Removed: nothing.

## 25 December (`9066e85`)

- Added: `tools/synth_explore.sh`, `tools/synth_explore_summary.py`; results
  of the partial run 4; plan for run 5.
- Changed: `SYNTH_STRATEGY` back from `DELAY 4` to `AREA 0`;
  `RUN_POST_GRT_DESIGN_REPAIR` on.

## 7 to 8 December: slow-corner work (`40df64c` to `259a587`)

- Added: `LAYERS_RC` (wire capacitance matched to extraction) and
  `RUN_POST_GRT_RESIZER_TIMING`.
- Changed: `local_build/` replaced with run 1, then run 2c;
  `SYNTH_STRATEGY` to `DELAY 4`.
- Tried and withdrawn: `DESIGN_REPAIR_MAX_WIRE_LENGTH` 300 (run 3 failed
  hold), `DRT_OPT_ITERS` 100 (OpenROAD's limit is 64).

## 7 December: documentation shortened (`ff6f62d`)

- Changed: `README.md`, `docs/writeup.md`, `fpga/README.md` and
  `programs/README.md` rewritten to be shorter, then edited by the author.
- Removed, still available elsewhere in the repository:
  - the table of failed layout runs (`docs/decisions.md`);
  - per-program word counts and tick figures (program headers, tests);
  - FPGA pin numbers (`fpga/pynq_z2.xdc`);
  - Analog Discovery 3 wiring (`firmware/ad3_host.py`).
- Removed, and not recorded anywhere else:
  - **the host's I/O must be 3.3 V** when wired to the FPGA board;
  - the table of how to check each protocol with the Analog Discovery 3
    (pins, instrument, sample rate and buffer limits);
  - the USB receive FIFO holds exactly one SETUP token and its data packet,
    so the host must empty it between transactions;
  - programs with protocol-fixed timing (USB, Ethernet) need different tick
    counts if the chip runs below 60 MHz;
  - the reason each unwritten protocol fits (1-Wire, WS2812, PS/2, SD, CAN,
    HDLC, SpaceWire, JTAG, SWD); only the list of names was kept.

## 6 December (`9d1fbd5`, `18acb4c`)

- Added: `MAX_FANOUT_CONSTRAINT` 8; a power-grid check after the stripe
  extension (`check_power_grid.tcl` and a second step in
  `librelane_plugin_jsasic_pdn.py`).
- Changed: `DRT_OPT_ITERS` 40 to 64.

## 2 December (`a0d86e2`)

- Changed: documentation brought up to date.
- Removed: `SETUP.md`, `firmware/hwtest.txt`.

## 18 to 21 November: first routed layout, FPGA, hardware checks

- Added: `local_build/`; host driver (`firmware/`); FPGA build (`fpga/`);
  Analog Discovery 3 host; USB, Ethernet, driver and hardware-check tests
  (15 to 21 whole-chip tests); `docs/writeup.md`.
- Changed: licence from MIT to Apache-2.0; `gds` workflow publishes the
  local layout.
- Changed: tests read engine registers through the receive FIFO instead of
  looking inside the simulation, so that they also run on the gate-level
  netlist. The same values are checked.
- **Relaxed: `SETUP_VIOLATION_CORNERS` lists the typical and fast corners
  only, so a setup failure at the slow corner does not fail the flow.** The
  slow-corner result is still computed and reported.

## 12 to 17 November: changes to make the design route

Functions removed from the hardware, all to save area or routing:

- Engines 0, 1 and 2: FIFOs cut from 16 to 8 bytes and data memory from 16
  to 4 bytes (13 November).
- Engines 0 and 1: no CRC unit, and shifts by one place only (14 November).
- Host read-back of engine registers and data memory (14 November). The
  code is still there, switched off by `HOST_RB` in `src/project.sv`.

FIFO and data memory storage changed from flip-flops to latches on
14 November; its behaviour, including reset to zero, is unchanged.

Added: a 512-word memory for engine 2, and the `ldm` and `stm` instructions.
The rest were layout settings: routing capacity margin, memory positions and
halo, routing passes, antenna margin.

## 11 to 12 November

- Added: first draft, then the engines, host interface, assembler, example
  programs and tests.
- Removed: `src/project.v`, the Tiny Tapeout template's example.
