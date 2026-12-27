# Decisions

Last updated 27 December 2026. Each entry says what was decided and why, so the
reasoning does not have to be reconstructed later.

## Settled

| Topic | Decision | Reason |
|---|---|---|
| Tile and process | 8x4 tiles, IHP CMOS5L, Tiny Tapeout flow | Competition rules; 8x4 confirmed on 9 November 2026 |
| Clock | One 60 MHz clock | The demo board can supply it. It is 40 clocks per low-speed USB bit, which leaves room to do line coding in instructions |
| Reset | Asynchronous assert, synchronized release | Every flip-flop in the cell library has an asynchronous reset pin and none comes without one |
| Engines | Four, as a build parameter | UART in both directions needs two engines; four lets UART, SPI and I2C run together. One engine synthesizes to 0.091 mm2 of cells plus a 0.050 mm2 memory block; the host registers add 0.040 mm2 and the pin and SPI logic 0.009 mm2. The whole four-engine design is 0.414 mm2 of cells (3,259 flip-flops), about 41% of the area outside the memory blocks. A fifth engine would bring that to about 54% and a sixth to about 68%, above the flow's 60% target |
| Program memory | One 256 x 32 memory block per engine | A sketch of a low-speed USB device came to 120 to 150 instructions. Jump targets are 9 bits so 512 stays possible |
| Instruction word | 32 bits | The memory blocks are 32 bits wide, so the bits are free |
| Registers | Eight 16-bit registers, 8-bit shift registers | The largest value any listed protocol counts is an 11-bit frame length; the I2C target uses 5 registers and the USB sketch about 6 |
| Tick | Whole-number divider, 16 bits | A fractional divider makes tick length vary, which breaks cycle-exact timing. At 60 MHz, 115200 baud is 0.16% off with a whole number |
| Taken jumps | No extra tick | The probe layout run showed the memory output arriving 5.34 ns after the clock edge in the slow corner. A trial placement and global route of the four-engine design (see "Found while building the four-engine design") puts the whole loop, memory output through decode to memory address and to the registers, at about the full 16.66 ns in the slow corner and at about 10.4 ns in the typical corner. To be confirmed by the real layout run |
| Program wrap | Not included | Without it the shortest loop is 2 ticks, a 30 Mbit/s ceiling. Nothing on the protocol list needs more |
| Conditional execution | Every instruction can run only if T is set, or only if T is clear | Both outcomes take the same time, which keeps line-coding loops at a constant length |
| FIFOs | 16 bytes each way, flip-flops | A low-speed USB packet (up to 9 bytes) cannot pause mid-way, so it must fit whole |
| Data memory | 16 bytes per engine, flip-flops | A shared memory block allows one access per clock across all engines |
| Host link | SPI gated by one host-select pin; three pins borrowed during a transfer; a lock bit | The demo board's microcontroller has no private connection to the chip, so every host pin comes out of the 24 |
| Line coding | In instructions, not hardware | Reprogrammability is the main judging criterion |
| General-purpose hardware | Checksum unit, wait time readable, parity and bit reversal | Each has uses in several protocols |
| Ethernet | No Ethernet-specific hardware | It is the only listed protocol that instructions cannot handle at 60 MHz |
| Host for the demo board | RP2350 running Tiny Tapeout's MicroPython firmware | It is what the board ships with. Custom firmware only if a specific need appears |
| Host for the FPGA prototype | Raspberry Pi Pico (RP2040) running MicroPython | The board is marked 2020; the Pico 2 came out in August 2024. The same host script should carry over to the RP2350 |
| Licence | Apache License 2.0 for the whole repository (original work was MIT until 18 Nov 2026) | Owner's choice. Template and third-party files are under the same licence and keep their notices (`NOTICE.md`) |
| Work split | Owner: board bring-up, design choices, UVM testbench, small edits. AI tool: RTL, assembler, example programs, the template's minimal tests | Recorded for the write-up |

## Chosen while writing the specification

These were not discussed first. Each is small and can be changed before the RTL
depends on it.

| Choice | Alternative |
|---|---|
| `Z` and `C` are set only by `cmp`; `T` is a separate flag written by `tst`, `tbit`, `out` to `T`, parity and wait timeouts | One flag set shared by everything |
| `halt` exists as an instruction, and an illegal word acts as `halt` | Illegal words as no-operations |
| `call` and `ret` share one opcode; `ret` is still written `ret` | Separate opcodes (none are spare) |
| Pin writes (`set pin`, `toggle pin`, `set dir`) have their own opcode | Folding them into `mov` |
| Pin numbers 0 to 7 mean input pins when read and output pins when written | A 5-bit pin number |
| `wait change` watches two pins named in the instruction | A 16-bit pin mask held in a register |
| Host reads have one dummy byte after the address | No dummy byte, with a slower SPI clock |
| Shift direction is a per-engine setting | A bit in each `in` and `out` |
| Open-drain is a per-pin setting on the bidirectional pins | Programs writing the direction themselves |

## Chosen while writing the host interface and the top level

These were not discussed first either.

| Choice | Reason | Alternative |
|---|---|---|
| Register numbers and pin numbers sit in the same bits of every instruction (register read A in 12:10, register read B in 9:7, pin in 16:13) | The engine can start the register read as soon as the word leaves the memory, without decoding the opcode first. Measured on a trial placement in the slow corner: the longest path went from 16.3 ns to 15.3 ns, and the area fell by 1%. Only the encoding changed; the assembler notation is the same | The v0.2 layout, where each instruction put its register wherever was convenient |
| Every output pin has a flip-flop after the owner selection | All pins change at the same delay after the clock edge, whichever engine drives them and wherever it sits on the die. Costs one clock of latency (timing rule 6) | Driving the pins from the engines' own flip-flops through the selection logic |
| SPI data to the host changes after the rising edge, not the falling edge | The clock is sampled, so the chip reacts 2 to 5 clocks after an edge. Changing after the rising edge leaves a whole SPI clock period for the bit to reach the host instead of half | Changing after the falling edge, which halves the fastest usable SPI clock |
| A FIFO byte is removed only when the host has clocked out all 8 bits | A transfer cut short, or the extra clock edge when the host puts the borrowed clock pin back to a high level, cannot lose a byte | Removing the byte when it is loaded into the SPI shift register |
| The host reaches a program memory, the registers and the program counter only while that engine's `ENABLE` bit is 0 | The memory block has one port; the engine needs it on every tick while running | A halted engine also giving way to the host |
| `DRIVE_OUT` and `DRIVE_IO` are written after `ENABLE` | Pin levels are 0 after reset. Starting the program first lets it set its idle levels before the drivers are connected | A host-writable starting level per pin |
| The lock bit also turns `in0`, `in1`, `in2` and `out0` into ordinary pins | Lets a finished setup use all 24 pins | Keeping host select reserved after the lock |
| Memory blocks in the four corners, the top-left one moved right to x = 273 | The tile's own pins are on the top edge between x = 30 and x = 191. Each engine's logic can sit next to its memory block. Every block is on the same stripe and routing-track position as the block that passed the probe run | All four along the bottom edge (they do not fit on the stripe grid: 4 x 449.6 um is wider than the tile) |

## Deferred, to revisit

| Item | What it is | When to revisit |
|---|---|---|
| Divider restart on a pin edge | An option that restarts an engine's tick divider when a chosen pin changes, so ticks line up with an incoming signal. Uses: CAN resynchronisation, Manchester-coded links, Ethernet receive | After the four-engine design passes layout |
| Fixed-position register write number | The register an instruction writes is still in one of four places (18:16, 15:13, 12:10, 7:5). It is not on the longest path today | If the layout run shows the register write path failing |
| One large attachable buffer | A 1,024-byte memory block (49,419 um2, 4% of the die) that the host attaches to one engine's FIFO. Uses: SD card blocks, long captures, Ethernet frames. Without it Ethernet cannot be demonstrated | After the first full layout shows the spare area |
| Input glitch filter | Per pin, accept a change only after 3 identical samples | Only if I2C or PS/2 testing on hardware shows a need |
| Engine count above four | Five engines (six does not fit, see Engines above). The host address map and the two-bit pin owner fields hold four, so a fifth also needs a wider map | After the four-engine layout shows how routing and timing cope |
| Shared memory block for FIFOs and data memory | Rejected for now: one access per clock across engines | Only if six engines do not fit otherwise |
| USB example role | Device or host | When the USB program is written |
| Custom host firmware | Replacing MicroPython on the RP2350 | If measured host latency makes 16-byte FIFOs too small |

## Found while testing the first engine

| Finding | Consequence |
|---|---|
| Pins are inputs at level 0 after reset, so an open-drain line is pulled low until the program releases it | Every program starts by setting its pin directions and idle levels |
| A `wait` on a line the engine has just released takes two ticks: the engine cannot see its own pin change within the same tick | The I2C controller's delays were reduced by one tick each to keep 6 ticks per bit |
| The checksum unit advances one step per instruction | `feed` is only allowed on one-bit `in` and `out` |
| The cell area outside flip-flops (0.060 mm2) is larger than estimated (0.02 to 0.03 mm2) | Mostly read multiplexers for the flip-flop FIFOs, data memory and registers, and the variable shifters. A candidate for trimming if area gets tight |

## Found while building the four-engine design

| Finding | Consequence |
|---|---|
| An engine sees a pin it has written four clocks after the start of the next tick: one clock for the output flip-flop, two for the input synchronizer (`test_pin_round_trip`) | A `wait` on a line the engine has just released takes two ticks only when a tick is at least four clocks (five on the chip, allowing for pad delay). The I2C programs run at 10 clocks per tick or more |
| The host link works in simulation with an SPI clock period down to about 5 chip clocks | The specification asks for 8, leaving 3 clocks (50 ns) for pad and board delays |
| First trial placement and global route in the AI tool's workspace (OpenROAD 26Q3, a Yosys netlist of 0.41 mm2, no power grid, no capacity reduction) reported no routing overflow and Metal3 51% used | That figure was too optimistic and should not be relied on: the trial left out the flow's 30% reduction of routing capacity, its power stripes and the blockages over the memory blocks, and used a smaller netlist than the flow's default synthesis produces. See the next section. Its timing figures (about 0 ns of setup slack in the slow corner, +6.2 ns in the typical corner) were measured the same way and are estimates only |
| A clock pin that rose on the same chip clock as host select fell was counted as an SPI clock edge, shifting the whole transfer by one bit. Found by the FIFO test once it ran with `in1` idling high | Fixed in `src/pe_spi.sv`: a rising edge counts only after the pin has been seen low while selected |
| The same synthesized netlist passes the whole-chip tests in gate-level simulation | The design does not depend on simulation-only behaviour such as undefined memory contents |
| The memory block's address pins need 0.85 ns of hold time in the slow corner, more than a flip-flop followed by one gate provides | The flow will add delay cells on the address pins, as the trial run did. They sit on the longest path, so this is one place the real run may differ from the trial |

## The first four-engine layout run (13 Nov 2026)

The run on GitHub stopped at step 33 of the flow with "Detailed placement
failed" for one cell. The cause was upstream of that step.

| Finding | Source | Consequence |
|---|---|---|
| The flow synthesized with its `DELAY 4` recipe: 0.497 mm2 of cells, of which 9,559 were buffers | Run log, step 6 | 20% more cells than the area-oriented recipe gives |
| Global placement runs in "routability-driven" mode: where it predicts routing congestion it inflates the cells to push them apart. It predicted congestion in a third of the tile, inflated the cells by 76% and filled the whole core, including the 85 um strips beside the right-hand memory blocks. A cell in the top-right strip then had no legal position within the allowed displacement | Run log, step 29: "Number of overflowed tiles: 8117 (34.66%)", "Final placement area: 955325 (+76.21%)" | The placement failure is a symptom of predicted routing congestion |
| The tile routes signals on three layers only (Metal2 to Metal4). Metal2 and Metal4 run top to bottom; Metal3 is the only layer that runs left to right. Metal4 also carries the power stripes (19% of it in this floorplan). The flow reduces every layer's capacity by a further 30% as a safety margin | Run configuration (`RT_MAX_LAYER`, `GRT_ADJUSTMENT`), stripe geometry in the placed design | Left-to-right wiring is the scarce resource. Global routing of the run's own placement wants 103% of the reduced Metal3 capacity (72% of the unreduced capacity) |
| With the area-oriented recipe (`AREA 0`) the same design is 0.41 mm2 with one buffer. With that and routability-driven placement off, the real flow run locally places the design, builds the clock tree and finishes global routing: Metal3 at 78% of the reduced capacity, some congestion left, setup slack +6.2 ns in the typical corner | Local run of LibreLane 3.1.0.dev4, the version the GitHub run used, with the same PDK version, OpenROAD 26Q3 | These two settings are now in `src/config.json` |
| One engine on its own, placed and routed locally with those settings: detailed-routing violations 8192, 5140, 4850, 315, 69, 36, 36, 2 over eight passes. The probe design shows the same shape in the real flow (216, 59, 63, 1, 1, 0) and locally (359, 105, 102, 5, 1, 1, 0) | Local runs; probe run log | An engine's logic is routable at the flow's 60% placement density. The large counts in the first three passes are normal for this cell library (they are pin-access conflicts on Metal2 and clear on the fourth pass) |
| Four engines: detailed routing was run locally for two passes only (66,881 then 45,607 violations; a pass takes 40 to 50 minutes on two processor cores). That is the same ratio as the one-engine run at that point, but one in four of the violations is on Metal3 or Metal4, where the one-engine run had almost none | Local run | Not known yet whether four full engines finish detailed routing. The GitHub run decides |
| Smaller variants, global routing only (share of reduced Metal3 capacity; remaining congestion): three engines 56%, low; four engines with 8-byte FIFOs 73%; four engines with 8-byte FIFOs and 8-byte data memory 63%, low | Local runs | The fallback if four full engines do not route. FIFO depth and data memory size are now parameters of `pe_engine` (`FIFO_AW`, `DM_AW`), set in `src/project.sv` |
| Halving the power stripes over the memory blocks (`EXTEND_STRIPES_SRAM_ARRAY_EVERY_OTHER` off) takes the stripes from 19.4% to 12.5% of Metal4 | Local run of the power-grid steps | Not applied: Metal4 is not the scarce layer, and the present setting is the one that passed the probe run's checks. Available if top-to-bottom routing becomes the limit |

## Unequal engines (13 Nov 2026)

The four-engine design with the changed flow settings was hardened locally by
the author: detailed routing stalled at about 43,000 violations by its 11th
pass, and the GitHub run of the same design exceeded the 6-hour job limit.
Four full-size engines do not fit the tile's routing. The author chose to keep
four engines and make them different sizes.

| Decision | Reason | Alternative |
|---|---|---|
| Engines 0 and 1: 8-byte FIFOs, 4-byte data memory | UART, SPI and I2C do not need more; two 16-byte FIFOs alone are a quarter of a full engine's cells | Three full engines, which loses the four-protocols-at-once demonstration |
| Engine 3 keeps 16-byte FIFOs and 16 bytes of data memory | A low-speed USB data packet is up to 9 bytes after the checksum unit supplies the last two, which does not fit an 8-byte FIFO | The same size as engines 0 and 1, to be tried only if this design routes and an application needs it |
| Engine 2 has a 512-word memory block (IHP 512 x 32, 416.64 x 191.34 um) | 2,048 bytes hold a program and a full 1,526-byte Ethernet frame. The host link is slower than 10 Mbit/s, so a frame has to be in the chip before it is sent. The block has the same width and power columns as the 256-word one | A separate 1,024-byte buffer block shared between engines |
| `ldm` / `stm`: one byte of the engine's own memory block, two ticks | Gives every engine a large byte memory with no new storage: the largest example program uses 55 of 256 words. The block has one port, so the access takes the tick in which the next instruction would have been fetched, and the fetch follows on the second tick | Replacing the flip-flop data memory altogether (the author wants one-tick `ld` / `st` kept) |
| `ldm` / `stm` are a mode bit of `ld` / `st` | All 16 opcodes are in use; bit 18 of both was free | |
| Program memory at 0x4000 + 0x800 x e in the host map; `SIZES` and `DM_SIZE` registers | Room for 512 words per engine; the host can read what each engine has instead of assuming | |

Measured for this design with the real flow run locally up to the clock tree
stage: 0.344 mm2 of cells after synthesis (four full engines: 0.409), Metal3
at 68% of the flow's reduced capacity in a quick global route (four full
engines: 78%), setup slack +6.4 ns in the typical corner. Detailed routing was
left to the author's machine.

Chosen by the AI tool without asking: the two-tick timing (the author had
allowed three), the register-only address of `ldm` / `stm` (an offset would
put an adder in front of the memory address, the slowest path in the design),
the `SIZES` / `DM_SIZE` registers, the `.org` directive, and the block's
position (same corner as before, y = 514.08).

## Fewer cells (14 Nov 2026)

The unequal-engine design was hardened by the author on an 88-vCPU machine:
detailed routing stayed at about 9,600 to 11,000 violations after more than 40
passes. The tile has three routing layers and only Metal3 runs left to right;
the competition page suggests about 1,000 logic cells per tile (32,000 for
this project) and the design had 33,231 after the clock tree stage. Moving the
memory blocks, lowering the placement density and thinning the power stripes
were tried in the flow and did not remove the overflow, so the cell count was
reduced instead. The author chose the list; cell counts are from Yosys with
the flow's area-oriented recipe, before buffering.

| Change | Cells saved | Cost |
|---|---|---|
| FIFO and data-memory bytes kept in latches behind clock gates (`pe_lmem` in `src/pe_fifo.sv`) instead of flip-flops with a write multiplexer | 2,250 | 864 latches and 108 clock-gate cells in the design; timing of these paths relies on the flow's latch analysis (below) |
| No checksum unit on engines 0 and 1 | 1,163 | Those engines cannot compute a CRC in hardware |
| Shifts by one place only on engines 0 and 1 | 546 | A longer shift takes a loop |
| Host cannot read `r0`..`r7` or the data memory | 607 | No register visibility for the host on the chip; a program sends values to the host through its RX FIFO instead (`report()` in `test/host.py`, used by the whole-chip tests since 18 Nov so that they also run on the gate-level netlist) |
| Total: 25,358 to 20,792 | 4,566 | |

Not done: moving engine 1's FIFOs into its memory block. The author had
approved it. A synthesis with engine 1's FIFOs cut from 8 bytes to 2 saved 195
cells, so removing them entirely saves about 260 before the address counters,
the two-clock access sequencing and the buffer registers it would need are
added back, and it would add a rule that engine 1 must leave free clocks for
host FIFO access. Latches had already taken most of what the move would save.

How the latch storage is kept safe: the byte to store is first captured in a
flip-flop; the latch enable comes only from a library clock-gate cell
(`sg13cmos5l_lgcp_1`), whose enable is taken while the clock is low; the
latches follow the flip-flop for the high half of one clock and close half a
clock before it can change. Static timing in the flow run reports the latch
hold check met by 8.4 ns and the clock-gate enable check by 0.5 ns (slow
corner, placement estimate). The latches have a reset, so the data memory is
still zero after reset. In simulation the clock gate is a behavioural
description; `PE_USE_LIB_CELLS` (set in `src/config.json`) selects the cell.

Measured with the real flow run locally up to the clock tree stage, power
stripes over the memory arrays also removed (`EXTEND_STRIPES_SRAM_ARRAY_EVERY_OTHER`
false): 26,724 standard cells (33,231 before), of which 1,983 are hold-time
buffers the earlier run did not insert (it inserted 10; the paths are from
flip-flops to the memory blocks' inputs and exist in both designs). Metal3 at
58% of the flow's reduced capacity in a quick three-iteration global route
(68% before) with an overflow of 4,230 (7,335 before, measured the same way).
The overflow is lower but not zero; detailed routing has not been run.

Known side effect: the flow's timing-repair step counts the 864 latch inputs
as setup violations it cannot repair (they borrow time by design and report a
slack of exactly zero, inside its 0.05 ns margin). It spent about five minutes
on them and changed nothing.

## Where the violations are (16 Nov 2026)

The reduced design was hardened by the author twice. Without routability-driven
placement the result was the same as before the reduction: 9,704 violations at
the best of 32 passes. With it, and with the violation report saved after every
pass, six passes left 5,849 (20,278 at the same pass without it). This was the
first time the positions of the violations were available.

| Where | Violations after six passes |
|---|---|
| On top of the 512-word block (`u_mem2`, then at the top, x = 273 to 690) | 2,215 |
| On top of engine 0's block (`u_mem0`) | 123 |
| Elsewhere, most of it directly under `u_mem2` and to its right (x = 450 to 780) | 3,511 |
| Right of x = 1,050 (engines 1 and 3 and their blocks) | almost none |

On the block the violations are Metal4 shorts between signal wires and the
block, its power stripes and the routing blockage. The global router had put
wires across the block although it is blocked on every layer: with congestion
allowed it prefers a blocked area to a more congested open one, and the block
took 191 um of the 711 um of height in the busiest part of the design, with
`u_mem0` taking another 119 um below it between x = 273 and 420.

Change: the two blocks swap places. The large block is in the bottom-left
corner and engine 0's block, which is 72 um shorter, is at the top. Measured
with the real flow to the clock tree stage and a quick three-iteration global
route, routability-driven placement on in both: Metal3 overflow 3,459 before,
1,867 after; wiring put across the two blocks 581 track segments before, 257
after. Three other arrangements on the power-stripe grid were tried and were
no better than the old one (3,540, 3,748 and 4,801). Detailed routing of the
new arrangement has not been run.

Open fault: in the author's last run the clock tree step left the clock input
of two of the 108 clock-gate cells unconnected (`g_eng[2]...u_rx...g_byte[7]`
and `g_eng[3]...u_tx...g_byte[8]`). The flow reports it at the end as "2
critical disconnected pins". It did not happen in the author's previous run or
in seven local runs, and running the clock tree step locally on the same
placement did not reproduce it, so the cause is not known. A run with this
error must not be used.

## Wires across the memory blocks (17 Nov 2026)

With the blocks of engines 0 and 2 swapped and routability-driven placement,
the author's run reached 208 violations after 25 detailed-routing passes. The
violation reports per pass show where the remainder is:

| Pass | On the 512-word block (`u_mem2`) | On engine 0's block (`u_mem0`) | Open area |
|---|---|---|---|
| 8 | 187 | 247 | 675 |
| 16 | 140 | 68 | 148 |
| 24 | 144 | 26 | 38 |

The open area and `u_mem0` kept falling; `u_mem2` stayed at about 145 for
ten passes. Those violations come from seven nets whose pins are all outside
the block (for example `_06740_`, from x = 290 to x = 535 just above the block)
but whose global-routing guides run through it. The block is blocked on all
three routing layers, so the detailed router cannot make those wires legal
whatever the number of passes.

The global router puts wires there only as overflow: with its default 30%
capacity reduction it saw 1,875 units of Metal3 overflow, while the detailed
router resolved the open-area part of it to about 40 violations, so the
reduction is more pessimistic than the real routing. On the author's placement,
a quick global route with a 15% reduction gave a Metal3 overflow of 37 against
1,781, and no wire across any block against 260 units of usage over
`u_mem0` and `u_mem2`. The same setting also changes routability-driven
placement; a placement made with it (real flow, run locally to the clock tree
stage) gave an overflow of 40 and nothing across the blocks.
`GRT_ADJUSTMENT` is now 0.15. Detailed routing with it has not been run.

Two other observations from the run:

- The lines in `error.log` from the power-grid step ("Unconnected instance
  u_mem*/VDD!", "Check connectivity failed") appear in every run since the
  first one with memory blocks. The check runs before
  `Project.ExtendPowerStripes`, which is the step that connects the blocks to
  the grid (`src/pdn_cfg.tcl`). They are expected at that point; the final
  layout-versus-schematic check is what confirms the blocks are powered.
- After the 25 passes the router found 40 antenna violations, inserted 44
  diodes and started a second full routing run, as the flow does up to three
  times (`DRT_ANTENNA_REPAIR_ITERS`). The second run starts from the first
  run's wiring.

## Capacity reduction of 15% (17 Nov 2026, second run)

The author's run with `GRT_ADJUSTMENT` 0.15: global routing finished with no
overflow, and the first detailed-routing run ended at 402 violations after 25
passes (still falling slowly: 498, 497, 402, 402). Only 6 were on a memory
block. The other 396 were in one area, x = 570 to 750 um and y = 330 to 520 um,
below the right end of engine 0's block, and 355 of them were Metal2 shorts and
spacing errors between signal wires. With 30% the same area had been clean;
there, the open area was down to 38 violations at pass 24. The likely
reason is placement: routability-driven placement uses the same setting, so at
15% it predicted less congestion and spread the cells less. After the 25
passes, 70 nets had antenna violations; 88 diodes were inserted and the second
routing run stalled at about 1,260.

Change: `GRT_ADJUSTMENT` 0.2. Real flow run locally to the clock tree stage,
then a quick global route: Metal3 overflow 51, nothing across any block.
Whether the dense area clears has not been tested.

## First complete run (17 Nov 2026, capacity reduction 20%)

The flow ran to the end for the first time. Results of its checks:

| Check | Result |
|---|---|
| Detailed routing | 92 violations, unchanged for the last 10 passes of the third routing run |
| Antenna | Passed (65 diodes) |
| KLayout DRC | Passed |
| LVS | Failed: one short, between pins `A_DIN[31]` and `A_BIST_DIN[31]` of engine 0's block (`u_mem0`) |
| Hold | Met in all three corners |
| Setup | Met at typical and fast; slow corner (1.08 V, 125 C) fails by 4.4 ns on 757 paths |
| Clock gates | All 108 connected |

The 92 violations are in one area, x = 630 to 720 um and y = 430 to 590 um,
starting at the pin edge of `u_mem0`; 83 of them are Metal2 shorts and spacing
errors between signal wires. In the global routing of that area Metal2 is at
90 to 97% of the reduced capacity and Metal3 at 91 to 97%. The cell and pin
density there is not higher than elsewhere in the design.

Change: `FP_MACRO_VERTICAL_HALO` 10 (was 0.48), so no cells are placed within
10 um of the edges that carry the blocks' pins. Tested locally to global
routing: overflow 58 (51 without it), nothing across the blocks. A local test
cannot show whether the detailed-routing hotspot clears: the run above reported
almost no global-routing overflow and still left the 92.

Setup at the slow corner: the worst paths start at a memory block. The
512-word block takes 6.8 ns from clock to data at that corner, and the
instruction decode after it does not fit in the remaining 9.9 ns. At the
typical corner every path meets 60 MHz. At the slow corner the limit is
about 47 MHz (1 / (16.66 + 4.41) ns). The 864 "recovery" endpoints in the
report are the resets of the storage latches; the latch endpoints themselves
borrow time by design.

Not examined: 78 maximum-capacitance and 91 maximum-slew warnings at the
typical corner (317 slew at slow), and 255 "illegal overlap" notes from the
extraction step, all between the memory blocks' Metal4 obstruction and Metal4
shapes. The flow does not treat the overlaps as errors.

## First passing layout (18 Nov 2026)

Settings: capacity reduction 20%, 10 um cell-free band along the blocks' pin
edges, antenna repair margin 30%, 40 routing passes. Detailed routing reached
0 violations; two rounds of antenna repair followed. Final checks: routing 0,
antenna 0 (83 diodes), KLayout DRC 0, LVS 0, hold met in all corners, setup
met at the typical and fast corners. The harden still reported failure: the
flow's setup check covers every corner by default, and the slow corner fails
by 4.36 ns on 786 paths (the memory read path described above). The check
runs after the final layout files are written, so the layout itself was
complete.

Decision: `SETUP_VIOLATION_CORNERS` is set to the typical and fast corners.
The chip is specified for 60 MHz at typical conditions and about 47 MHz at
the slow corner (1.08 V, 125 C). Closing the slow corner at 60 MHz would need
a register after the memory read, which adds a tick to every instruction.

## Programs, host software and FPGA build (18 Nov 2026)

With the layout passing, `src/` is frozen: any change to it means a new
harden. The work below changes only programs, tests, host software and the
FPGA build.

| Decision | Reason |
|---|---|
| The USB example is a low-speed device on engine 3 (`programs/usb_ls_device.s`) | Settles the deferred "USB example role". A device can be tested against any computer; the RP2350 runs the protocol above the packets |
| The engine answers within the bus turnaround time by itself (ACK, NAK, prepared data) and reports packets to the host through the RX FIFO, except IN tokens answered with NAK | A host computer repeats a NAKed IN token until the device is ready; reporting each one would fill the 16-byte RX FIFO while the RP2350 is still preparing the answer, and a full FIFO stalls the engine and makes it miss the bus |
| Ethernet transmit on engine 2 (`programs/eth_tx.s`), with the frame written by the host into the spare part of the 512-word block and read with `ldm` | Uses the block for the purpose it was chosen for. The bit chain is unrolled over the eight bit positions and both bit values, so every bit is exactly 6 ticks; the frame check sequence is computed in a pass over the frame before sending |
| `i2c_target.s` keeps its register map in the memory block (`ldm` / `stm`) | Runs on engines with 4 bytes of data memory |
| Divider restart and the attachable buffer (deferred items) will not be added | Both are hardware changes after a passing layout |
| Host software in MicroPython (`firmware/pe_host.py`) with programs assembled on a PC into a module | The assembler is CPython; the board only needs words and label addresses |
| The FPGA build replaces the latch storage with flip-flops and the IHP blocks with block RAM, and reads every other source file unchanged | Latches behind clock gates do not map well onto an FPGA. `fpga/sim_fpga_sources.py` runs the whole-chip tests on exactly that source set |

Ethernet receive was not written at this point (it was on 26 Dec, below). Earlier notes called it impossible at
60 MHz; working through the timing for this write-up gives a narrower
answer. A Manchester receiver must, after each mid-bit transition, ignore the
possible transition at the bit boundary 3 clocks later and catch the next
mid-bit transition 6 clocks later. An engine sees a transition at the first
clock edge after it plus two synchroniser clocks, so between 2 and 3 clocks
after it happens. If the next `wait change` takes its reference level 4
ticks after the previous one ended, that reference falls between 6 and 7
clocks after the transition and reflects the line 4 to 5 clocks after it:
after the boundary transition and before the next mid-bit transition, with
about one clock (16.7 ns) of margin on each side for jitter in the received
edges. That leaves three instruction ticks per bit between waits: one for
`in` (with `feed`, so the checksum unit checks the frame check sequence), and
two that, over a byte, have room for storing the byte with `stm` and the
end-of-frame check. On paper this fits; it has not been written or
simulated, and how much of the margin the jitter of a real cable uses has not
been checked against the standard. The line also needs a receiver outside the
chip (transformer and comparator).

### Ethernet receive written (26 Dec 2026)

`programs/eth_rx.s` implements the loop worked out above; no hardware changed.

| Finding or decision | Reason or evidence |
|---|---|
| Each bit is one `wait change` and three ticks, unrolled over the eight bits of a byte | The spare 16 ticks per byte hold the store (`stm`, 2), the address step, the copy of the byte, seven checks for the end of the frame and the loop with its room count |
| The end of a frame is a `wait` that times out after 6 ticks, and `in` runs only if it did not | The CRC unit then covers exactly the bits received, so a good frame leaves the fixed value 0xDEBB20E3 |
| Jitter: no errors up to 8 ns on every edge, one frame in twelve lost at 9 ns, all at 13.5 ns | Simulation, 12 random 204-byte frames at each value, each edge moved independently and evenly over the range. The loop has one clock of margin between two edges, 16.7 ns, or 8.3 ns on each |
| The standard's 13.5 ns is not met | It allows gaps of 23 to 77 ns and 73 to 127 ns between changes (UNH-IOL MAU Test Suite v5.2, test 14.2.2). The ranges overlap, so no receiver that times each bit only from the last change can cover it |
| Sender clock errors up to 8% either way were accepted | Every bit is timed from the one before. The standard allows 0.01% |
| The engine halts after each frame until the host has read it | The host can read a memory block only while its engine is stopped. Frames arriving in between are missed |
| Engine 3 receives and engine 2 sends by default; `pe_host.py` allows the reverse | Only engine 2 holds a full-size frame, and only one direction can have it |
| Extra bits after the last byte are reported, and the driver then checks the FCS itself | The engine's check has covered the extra bits as well |

All 23 whole-chip tests pass in RTL simulation, on the FPGA source set and on
the run 5 netlist. Not tested: a real line, or any receiver circuit in front of `in6`.

### Streaming Ethernet transmitter (27 Dec 2026)

`programs/eth_tx_stream.s` is the example of feeding an engine faster than
the SPI link can. No hardware changed.

| Finding or decision | Reason or evidence |
|---|---|
| Data comes in on `in4..in7`, with a valid mark on `in3` | `in0` to `in2` belong to the SPI link. Five neighbouring pins let one RP2350 state machine drive them all, and one `mov` reads them together |
| The engine asks for each four bits by changing `out5` | Two pin reads and two changes per byte fit in the ticks between line changes; the side-set bits are taken by TD+ and TD- |
| The checksum runs over the bits as they are sent | Nothing is stored. The FCS is ready at the last bit of the data, and a second set of eight bit blocks sends it |
| The end of a frame is marked in the data (valid low, data 0000), without a length | The host is not involved per frame, and the frame length has no limit in the program |
| "No data yet" is valid low with data 1111. It ends the frame with a wrong FCS and halts the engine | The engine cannot pause inside a frame. Without the distinction, a late source would produce a cut-off frame that looks correct |
| Gap between frames: exactly 576 clocks, 9.6 us | Measured in simulation; the 96 bit times of the standard |
| At 150 MHz the source could answer 270 ns later than it does; at 280 ns frames failed | Simulation with a model of the PIO. An answer later than this is not detected: the old four bits are read again |
| 208 of 256 words | Fits engine 3 as well as engine 2 |

The RP2350's side (`firmware/eth_stream.py`) follows the MicroPython
documentation of `rp2` and the pin map of the demo board, version 3, in Tiny
Tapeout's firmware. `test_ethernet_stream` passes in RTL simulation, on the
FPGA source set and on the run 5 netlist, on engines 2 and 3. Not tested: a
real RP2350, or a real line.

## Slow-corner and electrical-violation work (from 6 Dec 2026)

Aim: reduce the slow-corner setup failure and clear the max-fanout, max-slew
and max-capacitance violations without changing any instruction's tick count
(no register after the memory read). One change per hardening run, so each
effect can be measured; the committed layout in `local_build/` stays the
fallback until a run is better on every count and still clean on routing,
antenna, DRC, LVS and hold.

### Baseline

The run committed in `local_build/` until 7 Dec 2026 ("Run 1 to pass mostly"). Checked
against `local_build/metrics.json` and the netlist on 6 Dec 2026:

| Measure | Value |
|---|---|
| Setup, slow corner (1.08 V, 125 C) | WNS -4.36 ns, 786 failing paths |
| Worst path | `u_mem2` A_DOUT (6.88 ns clock to data, output load 0.086 pF against a 0.064 pF limit) -> instruction-register bit -> four `buf_1` in series (about 3.1 ns, slews 0.6-1.0 ns) -> decode -> `u_mem2` address |
| Delay cells | 2,049 `dlygate4sd3_1` in the netlist (the `hold_buffer` metric of 13 is only the repair's last batch); 135 of them on failing slow-corner setup paths |
| Max fanout | 291 (152 in repair buffer trees, 128 at clock-tree leaves) |
| Max slew, slow corner | 319 (81 on memory-block input pins; 238 on 42 long nets driven by x1 cells, mainly `prog_wdata` and the `bus_addr` decode) |
| Max capacitance | 79 to 82 per corner (40 memory-block data outputs; 39 small drivers, mostly on `prog_wdata` and `bus_wdata`) |
| Standard-cell area | 367,868 um2 |
| Routing | Clean after 40 iterations; Metal3, the only horizontal signal layer, carries 51% of the wire |
| Power-grid metric | 913,193, stale (see below) |
| Static IR drop | Worst 0.63 mV with the flow's default supply points |

### Planned runs

| Run | Change | Motivating report line | Mechanism | Expected movement |
|---|---|---|---|---|
| 1 | `MAX_FANOUT_CONSTRAINT` 10 -> 8 | 152 max-fanout violations on buffer trees with 9 or 10 loads | `base.sdc` applies this value with `set_max_fanout`; the repair step after global placement builds buffer trees to it, while sign-off STA also applies the library's `default_max_fanout` of 8. Synthesis is unaffected: the `AREA 0` recipe only uses the limit when ABC buffering is on, and it is off | The 152 tree violations go; the 128 clock-tree leaves stay (CTS groups sinks by `CTS_SINK_CLUSTERING_SIZE`, not by this setting); a few hundred more buffers; slow-corner WNS within a few tenths of a nanosecond either way |
| 2a | `RUN_POST_GRT_DESIGN_REPAIR` on | Slew and capacitance violations on long nets driven by x1 cells | Repeats slew, capacitance and fanout repair after global routing, when the wire lengths are known instead of estimated | Fewer slew and capacitance violations; more cells after placement, a routing risk |
| 2b | `RUN_POST_GRT_RESIZER_TIMING` on | 786 failing slow-corner paths | Setup and hold repair again with global-routing parasitics | Some slow-corner WNS and TNS; more cells |
| 3 | Buffer each memory data output next to the block; find why the instruction-register fanout tree uses only `buf_1` | A_DOUT load 0.086 pF against 0.064 pF; four `buf_1` in series on the worst path | To be worked out from OpenROAD's buffer selection before anything is changed | Removes the 40 data-output capacitance violations; less delay after the memory read |
| 4 | Delay cells on setup-critical paths | 135 delay cells on failing slow-corner paths, 0.59-1.12 ns each | Remove, move to the short path's own branch, or use a smaller delay cell, each re-checked for fast-corner hold | Recovers up to about 1 ns on the paths concerned |
| 5 | Write one byte per program-memory write using the memory's bit mask (`A_BM`), and remove the 24-bit `wbuf_q` assembly buffer | `prog_wdata` and `bus_wdata` dominate the slew and capacitance violations | The 32-bit broadcast becomes 8 bits; engine-side fetch, `ldm` and `stm` are untouched | Fewer long nets and their violations; fewer cells. RTL change: all whole-chip tests and the gate-level run must pass unchanged |

Run 1 also carries a measurement-only change, which does not alter the
layout: the power-grid check repeated after the stripes are extended (below).

#### Run 1, first attempt (AWS, 6 Dec 2026): stopped during routing

Compared with the baseline run at the same steps:

| Measure, after global routing | Baseline | Run 1 |
|---|---|---|
| Max-fanout violations | 275 | 141 |
| Max-slew violations, typical corner | 22 | 21 |
| Max-capacitance violations, typical corner | 3 | 5 |
| Cells | 27,548 | 27,629 (+81) |
| Standard-cell area | 367,416 um2 | 367,824 um2 (+0.1%) |
| Global-route wire length | 2,477,282 um | 2,509,444 um (+1.3%) |
| Metal3 usage in global routing | 51.85% | 52.04% |
| First detailed-routing round | 0 at pass 39 | 72 at pass 39, 24 at pass 40 |

The fanout change did what it was meant to: 134 fewer fanout violations,
against an expected 152, and the remaining 141 are mostly the 128
clock-tree leaves. It does not change the slew or capacitance counts, which
are the electrical checks behind the fanout guideline, and the extra
buffers made detailed routing slower to converge. The slow-corner effect is
not visible yet: the timing step between placement and detailed routing
(`OpenROAD.STAMidPNR`) analyses only the typical corner. The run was
stopped when the antenna-repair round restarted routing at pass 0, so it
has no final result.

Second attempt: `DRT_OPT_ITERS` back to LibreLane's default of 64 (it had
been set to 40). Routing stops at the first pass with no violations, so the
higher limit only costs time when routing has not converged, and the run
is left to finish all antenna-repair rounds, whose last round gives the
final result.

#### Run 1, result (AWS, 7 Dec 2026)

`MAX_FANOUT_CONSTRAINT` 8, `DRT_OPT_ITERS` 64, power-grid check after the
stripe extension. The flow completed. From `final/metrics.json`, the
post-route STA reports and the final netlist:

| Measure | Baseline | Run 1 |
|---|---|---|
| Setup, slow corner | WNS -4.36 ns, TNS -1,481 ns, 786 failing | WNS -4.17 ns, TNS -1,395 ns, 768 failing |
| Setup, typical and fast corners | met | met |
| Hold WNS, fast / typical / slow | 0.050 / 0.262 / 0.603 ns | 0.055 / 0.266 / 0.603 ns |
| Max fanout (metric) | 291 | 156 |
| Max slew, slow / typical / fast | 319 / 84 / 65 | 273 / 80 / 67 |
| Max capacitance, slow / typical / fast | 79 / 81 / 82 | 96 / 96 / 98 |
| Delay cells in netlist | 2,049 | 2,048 |
| Delay cells on failing slow-corner paths | 135 | 130 |
| Standard-cell area | 367,868 um2 | 368,183 um2 (+0.09%) |
| Cells | 27,627 | 27,691 |
| Routed wire length | 1,855,613 um | 1,868,864 um (+0.7%) |
| Detailed routing, pass reaching 0 violations, per round | 39, 40, 14 (limit 40) | 64, 46, 20 (limit 64) |
| Antenna repair | 62 -> 7 -> 0 nets | 54 -> 5 -> 0 nets |
| DRC (KLayout), LVS, antenna | clean | clean |
| Power-grid check | 913,193 (stale, see below) | 0 |
| Static IR drop, worst | 0.63 mV | 0.57 mV |
| Runtime | 5.2 h (routing 4.8 h) | 8.5 h (routing 8.2 h) |

By driver, from the slow-corner violator lists in `checks.rpt` (these
name pins, so the totals differ from the metric):

| Violation | Driver | Baseline | Run 1 |
|---|---|---|---|
| Fanout | repair-buffer trees (`fanout*`) | 166 | 32 |
| Fanout | clock-tree leaves | 128 | 128 |
| Fanout | memory data outputs | 40 | 49 |
| Capacitance | memory data outputs | 40 | 49 |
| Capacitance | other cells | 39 | 47 |

The worst path is the same one as in the baseline: `u_mem2` A_DOUT (6.87 ns
clock to data) into four `buf_1` in series, now 2.8 ns for the four.

Reading: the fanout change removed the buffer-tree violations it targeted
and gained 0.18 ns at the slow corner, but the smaller trees put more load
directly on the memory data outputs, so capacitance violations went up by
17 per corner. Detailed routing converged only on the last allowed pass of
its first round (the baseline also reached 0 on its last allowed pass, in
its second round), so later runs that add cells have no routing margin.

Decision: run 1 replaces the baseline in `local_build/`, as an exception to
the rule above, since its capacitance count is worse. It is better on setup,
fanout, slew and hold, equally clean on routing, antenna, DRC and LVS, and
its metrics carry the power-grid count from the new check instead of the
stale 913,193. The baseline remains in the repository history. The setting
stays in `src/config.json` as the base for run 2a, and run 3 (buffering
each memory data output next to the block) addresses the capacitance
increase directly.

#### Run 2a: design repair after global routing (set 7 Dec 2026)

`RUN_POST_GRT_DESIGN_REPAIR` on, on top of run 1's settings.

Report lines behind it: the repair after global placement (run 1, step
`34-openroad-repairdesignpostgpl`) found 200 slew, 80 capacitance and 955
fanout violations across all three corners, inserted 3,449 buffers and
finished with 0 remaining, yet sign-off after routing found 273 slew and 96
capacitance violations at the slow corner. The repair worked from placement
parasitics, which do not include the routed length of the wires, so nets
that looked within limits after placement were over them once routed. The
same repair resized no cells (the "Resized" column stays 0 for every
iteration); it only added buffers.

Mechanism: `OpenROAD.RepairDesignPostGRT` runs after global routing and
before antenna repair. It re-runs global routing, estimates parasitics from
the global routes (`estimate_parasitics -global_routing`), runs
`repair_design` with 10% slew and capacitance margins at every corner,
legalises the new cells with detailed placement, then routes globally
again.

Expected movement: fewer slew and capacitance violations, including the
memory data outputs, since those are capacitance limits on nets the repair
can buffer. Slow-corner WNS may move either way: buffers added on long nets
sharpen slow edges but add a stage. More cells after placement, so detailed
routing may need more passes, and run 1's first round already used all 64.
`DRT_OPT_ITERS` is raised to 100 for this run: it is only a ceiling, since
routing stops at the first pass with no violations, and a run that hits
the ceiling unconverged costs a full rerun.

Checks for this run beyond the usual list: fast-corner hold (0.055 ns in
run 1), since faster edges shorten some short paths and no hold repair runs
after this step; and the step's own log, as LibreLane marks it experimental
and warns of long run times.

#### Run 2a, result (AWS, 7 Dec 2026): stopped at detailed routing

The run stopped at the start of detailed routing, after 31 minutes, with
`drt.tcl, 107 Wrong number of arguments: utl::warn tool id msg`. OpenROAD's
`detailed_route` caps `-droute_end_iter` at 64 and is meant to warn and
continue above that; the installed version calls `utl::warn` with the
wrong arguments, so the value of 100 ended the run instead. 64 is therefore
the most passes available, and `DRT_OPT_ITERS` is back at 64.

The repair step itself had already run (`43-openroad-repairdesignpostgrt`,
20 minutes). With parasitics from the global routes it found 65 slew and
13 capacitance violations, fewer than sign-off reports after detailed
routing, and finished with "Remaining 0" after inserting no buffers and
resizing no cells (area +0.0%, displacement 0 in the following detailed
placement). The netlist after the step is the same as before it, so
finishing the run would have reproduced run 1 apart from a second global
route. The log also has `EST-0026` warnings ("Missing route to pin") up to
the message limit of 1,000, covering 144 nets in the printed part, so some
nets had no global-route parasitics during the repair. Why the repair made no changes is not yet
established; it is the same pattern as the repair after placement, which
only ever inserted `buf_1` and never resized, and is taken up with run 3.

Decision: `RUN_POST_GRT_DESIGN_REPAIR` is turned off again, so that run 2b
changes one thing relative to run 1.

#### Run 2b: timing repair after global routing (set 7 Dec 2026)

`RUN_POST_GRT_RESIZER_TIMING` on, on top of run 1's settings.

Report lines behind it: the setup repair after clock-tree synthesis (run
1, `39-openroad-resizertimingpostcts`) started from 886 failing endpoints
and a WNS of -0.44 ns, then stopped with "Unable to repair all setup
violations" after resizing 2 cells and inserting 1 buffer. Sign-off after
routing reports -4.17 ns at the slow corner, so the repair worked from
parasitics that understated the problem by several nanoseconds. On the
worst path, four `buf_1` in series after the memory output take 2.8 ns.

Mechanism: `OpenROAD.ResizerTimingPostGRT` re-runs global routing,
estimates parasitics from it, then runs `repair_timing -setup` (margin
0.025 ns, at most 50% more buffers) followed by `repair_timing -hold`
(margin 0.05 ns). It can resize cells, insert or remove buffers and clone
gates on failing paths.

Expected movement: some slow-corner setup gain if it upsizes the `buf_1`
chains; the memory's 6.9 ns clock-to-data does not change, so the corner
will still fail. Hold is repaired in the same step, so fast-corner hold
should stay met. If this step also makes no changes, the cause is likely
shared with run 2a and is looked at before any further runs.

#### Run 2b, result (AWS, 7 Dec 2026)

The flow completed. Against run 1 (the current `local_build/`):

| Measure | Run 1 | Run 2b |
|---|---|---|
| Setup, slow corner | WNS -4.17 ns, TNS -1,395 ns, 768 failing | WNS -4.38 ns, TNS -1,190 ns, 730 failing |
| Setup, typical and fast corners | met | met |
| Hold WNS, fast / typical / slow | 0.055 / 0.266 / 0.603 ns | 0.064 / 0.241 / 0.565 ns |
| Max fanout | 156 | 154 |
| Max slew, slow / typical / fast | 273 / 80 / 67 | 523 / 81 / 61 |
| Max capacitance, slow / typical / fast | 96 / 96 / 98 | 108 / 109 / 111 |
| Delay cells in netlist / on failing paths | 2,048 / 130 | 2,166 / 131 |
| Standard-cell area | 368,183 um2 | 370,310 um2 (+0.6%) |
| Routed wire length | 1,868,864 um | 1,913,216 um (+2.4%) |
| Detailed routing, violations at first pass | 49,137 | 36,291 |
| Detailed routing rounds | 3, first round to pass 64 | 3, about 36, 8 and 6 passes |
| DRC (KLayout), LVS, antenna | clean | clean |
| Power-grid check | 0 | 0 |
| Static IR drop, worst | 0.57 mV | 0.97 mV |
| Runtime | 8.5 h (routing 8.2 h) | 1.5 h (routing 0.6 h) |

What the step did (`45-openroad-resizertimingpostgrt`): the setup repair
started from 1,082 failing endpoints with a WNS of -1.54 ns, resized 40
cells up, inserted 21 buffers, removed 3 and swapped 12 pins, and stopped
with "Unable to repair all setup violations" at 864 failing endpoints. The
hold repair then fixed 161 endpoints with 21 hold buffers. Unlike run 2a,
the step changed the netlist, and it does resize cells, so the resizer is
not blocked from resizing in general.

The worst path is still memory to memory through `u_mem2`. The memory's
clock to data is now 6.99 ns (6.87 ns in run 1) with 0.17 pF on the output
net, and the buffer chain after it now mixes `buf_2` and `buf_1`. The
heavier memory output accounts for 0.12 ns of the 0.21 ns loss in WNS; the
repair gained on the many smaller failures, which shows in TNS and the
failing count.

The slew increase at the slow corner is spread over ordinary logic inputs
and outputs (A1/A2/Y pins) and 59 antenna-diode inputs, consistent with the
longer routed wire after resizing. The 128 clock-tree leaf drivers and the
55 memory data inputs are unchanged, and memory data outputs went from 49
to 45.

Main finding: the repair steps judge timing from a much better position
than sign-off. After clock-tree synthesis the resizer saw -0.44 ns, after
global routing -1.54 ns, while sign-off after detailed routing reports
-4.17 to -4.38 ns at the same corner. Every repair so far has worked
against that understated picture. The step's log again reaches the 1,000
message limit of `EST-0026` ("Missing route to pin"), so nets without
global-route parasitics are one candidate cause; another is a difference in
how the memory outputs are loaded or modelled before detailed routing.
Neither is confirmed yet.

Detailed routing converged far faster than in run 1, starting from 26%
fewer violations, after the step re-ran global routing. The cause is not
established; it may not repeat.

Decision: `local_build/` stays at run 1, since WNS, slew and capacitance
are worse. `RUN_POST_GRT_RESIZER_TIMING` stays on as the base for the next
run: TNS and the failing count improved, hold is met with more margin at
the fast corner, and run 3 targets the slew and capacitance on the memory
outputs. Before run 3, the gap between the resizer's timing and sign-off
is checked locally on run 2b's database, since run 3's buffering depends
on the resizer seeing the memory-output nets correctly.

#### Why the repair steps see better timing than sign-off (checked 7 Dec 2026)

Run 2b's final database was loaded in OpenROAD at the slow corner with the
same netlist and constraints, and timed three ways:

| Parasitics | Slow-corner WNS | Total wire capacitance | Memory output net `ir[12]` |
|---|---|---|---|
| Sign-off SPEF (OpenRCX) | -4.38 ns | 360 pF | 0.168 pF |
| Placement estimate | met | not summed | 0.037 pF |
| Global-route estimate | -0.17 ns | 197 pF | 0.091 pF |

The gap is not missing routes: on the finished design every net had a
global-route estimate, and no `EST-0026` warnings appeared. It is the wire
capacitance per unit length. LibreLane sets no `LAYERS_RC` for this PDK,
so the estimates use the values from the tech LEF (about 0.09 fF/um on
Metal2 to Metal4), while extraction finds close to twice that. Per net, the
SPEF wire capacitance is a median 1.92 times the global-route estimate
(10th percentile 1.43, 90th 2.23, over the 7,461 nets above 5 fF), so the
error is a consistent scale factor rather than a few outliers.

Scaling the capacitance by 1.85 in the same check gives 365 pF in total and
a slow-corner WNS of -3.85 ns (TNS -1,012 ns), against -4.38 ns (TNS -1,190
ns) at sign-off. Resistance barely matters: 1.5 and 2 times the LEF value
moved WNS by 0.02 and 0.04 ns. The remaining 0.5 ns is consistent with
detailed routes being longer than global routes.

The same check shows the worst path's memory output pin and its first
buffer about 380 um apart, which is where the 0.17 pF on that net comes
from. This is run 3's target.

#### Run 2c: calibrated wire capacitance (set 7 Dec 2026)

`LAYERS_RC` set for all corners: resistance at the LEF-derived values,
capacitance at 1.85 times them (Metal1 0.127, Metal2 0.172, Metal3 0.170,
Metal4 0.170 fF/um). Run 2b's settings are kept.

Mechanism: every estimate before sign-off (placement repair, clock-tree
synthesis, the timing repairs after clock-tree synthesis and after global
routing) now uses wire capacitance close to what extraction finds, so the
repairs work from timing within about 0.5 ns of sign-off instead of 2 to 4
ns.

Expected movement: more buffering and upsizing in every repair step, so
higher area and cell count, fewer slew and capacitance violations, and
better slow-corner WNS and TNS; the memory clock to data time is fixed, so
the corner will still fail. Clock-tree synthesis also sees realistic wire
load, so clock skew and hold change; hold is repaired after global routing.
More cells may make detailed routing harder, and run 2b's fast routing may
not repeat.

This is outside the five planned changes, but each of runs 3 to 5 relies
on the repair steps seeing realistic timing, so it goes first.

#### Run 2c, result (AWS, 7 Dec 2026)

The flow completed.

| Measure | Run 1 | Run 2b | Run 2c |
|---|---|---|---|
| Setup, slow corner: WNS / TNS / failing | -4.17 ns / -1,395 ns / 768 | -4.38 ns / -1,190 ns / 730 | -1.63 ns / -23.1 ns / 68 |
| Setup, typical and fast corners | met | met | met |
| Hold WNS, fast / typical / slow | 0.055 / 0.266 / 0.603 ns | 0.064 / 0.241 / 0.565 ns | 0.013 / 0.220 / 0.577 ns |
| Max fanout | 156 | 154 | 158 |
| Max slew, slow / typical / fast | 273 / 80 / 67 | 523 / 81 / 61 | 366 / 104 / 75 |
| Max capacitance, slow / typical / fast | 96 / 96 / 98 | 108 / 109 / 111 | 80 / 81 / 83 |
| Delay cells in netlist / on failing paths | 2,048 / 130 | 2,166 / 131 | 2,030 / 12 |
| Standard-cell area | 368,183 um2 | 370,310 um2 | 371,968 um2 (+1.0% on run 1) |
| Routed wire length | 1,868,864 um | 1,913,216 um | 1,900,131 um |
| Detailed routing | 3 rounds, first to pass 64 | 3 rounds | 2 rounds, about 17 and 8 passes |
| DRC (KLayout), LVS, antenna, power grid | clean | clean | clean |
| Static IR drop, worst | 0.57 mV | 0.97 mV | 1.27 mV |
| Runtime | 8.5 h | 1.5 h | 1.1 h |

The slow-corner maximum frequency goes from about 48 MHz to about 55 MHz.
All 68 failing paths start at a memory read output: 50 at `u_mem3`
(engine 3, 256 words), 11 at `u_mem0` and 7 at `u_mem2`. The worst path
leaves `u_mem3` (5.50 ns clock to data, 0.04 pF on the output net) through
a chain of four `buf_1` fanout buffers, then the instruction decode. The
512-word block is no longer the worst start point.

What is worse than run 1: slew violations at all three corners, three more
fanout violations, and fast-corner hold slack down to 0.013 ns. Hold is
still met at every corner, but with little margin; any later run that
moves cells on short paths is checked for it.

Decision: run 2c replaces run 1 in `local_build/`, as a second exception to
the every-count rule, since it removes about 60% of the slow-corner
shortfall and 98% of its TNS and is clean on every sign-off check. The
calibrated `LAYERS_RC` stays as the base for later runs.

Next, per the plan, is run 3: the `buf_1` fanout chains on memory outputs
are still on the worst paths, so why the repairs never upsize them is
checked in the LibreLane and OpenROAD settings before anything is changed.

#### Why the fanout buffers are `buf_1` (checked 8 Dec 2026)

Nothing in the settings restricts buffer size. The PDK's excluded-cell
list does not name any buffer, and the libraries mark none as
`dont_use`. In run 2c's netlist the fanout buffers are 3,141 `buf_1`, 90
`buf_2`, 30 `buf_4` and 14 `buf_8`, and other repair buffers are mostly
`buf_2` to `buf_8`.

The `buf_1` trees come from `repair_design` after placement, which builds a
tree for every net over the fanout limit (955 nets in run 2c) and sizes
its buffers only to meet the slew, capacitance and fanout limits, not for
timing. Upsizing for timing is left to `repair_timing`. After global
routing in run 2c, `repair_timing` resized 293 cells up and inserted 211
buffers, and stopped at -0.64 ns in its own view, with its worst endpoints
at memory address inputs (`u_mem0/A_ADDR[6]`, `u_mem2/A_ADDR[7]`). The
four-`buf_1` chain on the sign-off worst path was not among its worst
paths, because the global-route estimate still differs from sign-off by
about 1 ns.

#### Why memory pins have slew violations (checked 8 Dec 2026)

At the typical corner, 111 of 185 slew violations are memory pins: data,
byte-mask, address and enable inputs, plus data outputs that drive a heavy
first net. The worst, `u_mem2/A_ADDR[4]` (1.58 ns against a 0.48 ns
limit), is driven by an `a22oi_1` about 420 um from the pin through 0.14
pF of wire; `u_mem2/A_WEN` is driven by a `nand2_1` about 400 um away
through 0.19 pF. The address and enable logic sits with the engine, near
the middle of the tile, and its last gate drives the whole wire to the
memory's pin edge. A buffer placed at the memory pin would not help these
inputs, since the long wire is on the driver's side of it; the wire itself
needs repeaters or a stronger driver.

The data outputs no longer have this problem after run 2c: with the
calibrated wire model the first buffer sits next to the pin (0.04 pF on
the worst path's output net, from 0.17 pF in run 2b).

#### Run 3: repeaters on long wires (set 8 Dec 2026)

`DESIGN_REPAIR_MAX_WIRE_LENGTH` 300 um (default 0, off), on top of run 2c.

Mechanism: the repair after placement splits every net longer than 300 um
with buffers, sized by the repair, so no gate drives more than about 300
um of wire. This covers the memory input nets above, the long nets from
the memory outputs to the decode logic, and long nets elsewhere.

Local check: the repair step was rerun on run 2c's placement with the
calibrated wire model. Without a limit it inserts 3,690 buffers and the
estimated worst slack is -2.08 ns; with 400, 300 and 200 um it inserts
4,297, 4,946 and 6,648 buffers, and the estimate improves to -1.48, -1.30
and -1.11 ns. 300 um adds 1,256 buffers (mostly `buf_4` and `buf_2`,
about 16,500 um2, roughly 4% of standard-cell area). 200 um doubles that
for 0.2 ns more, with more risk to routing. These estimates use an ideal
clock and placement parasitics, so they show direction, not sign-off
values. The local rerun did not reproduce the run's netlist exactly (it
found 311 slew violations where the run found 217), and in it the
specific `u_mem2` address and enable nets were already buffered after
placement, so whether this change fixes those particular pins is only
known from the run.

Expected movement: fewer slew and capacitance violations, slow-corner WNS
and TNS better; about 4% more area; more cells for detailed routing.
Fast-corner hold (0.013 ns in run 2c) is checked, since repeaters change
delays on short paths too; hold is repaired after global routing.

An attempt to test design repair after global routing locally with the
calibrated wire model did not finish: global routing alone took over 15
minutes here.

#### Run 3, result (AWS, 8 Dec 2026): failed on hold

The flow ran to the end and wrote its outputs, but LibreLane's hold checker
found violations, so the harden command returned an error.

| Measure | Run 2c | Run 3 |
|---|---|---|
| Setup, slow corner: WNS / TNS / failing | -1.63 ns / -23.1 ns / 68 | -1.53 ns / -45.6 ns / 150 |
| Hold WNS, fast / typical / slow | 0.013 / 0.220 / 0.577 ns | -0.261 / -0.007 / 0.454 ns |
| Hold violations, fast / typical | 0 / 0 | 93 / 3 |
| Max slew, slow / typical / fast | 366 / 104 / 75 | 131 / 65 / 23 |
| Max capacitance, slow / typical / fast | 80 / 81 / 83 | 34 / 35 / 35 |
| Max fanout | 158 | 140 |
| Standard-cell area | 371,968 um2 | 387,380 um2 (+4.1%) |
| Delay cells in netlist | 2,030 | 2,149 |
| DRC, LVS, antenna, power grid | clean | clean |
| Static IR drop, worst | 1.27 mV | 0.30 mV |
| Runtime | 1.1 h | 2.6 h (routing 1.5 h) |

The repeaters did what they were for: slew and capacitance violations fell
by about 60%. They also made the paths into the memories and into the
FIFO clock gates faster at the fast corner, and those paths had almost no
hold margin in run 2c. The worst hold failures are the clock gates in
engine 2's transmit FIFO (-0.26 ns) and data inputs of `u_mem2` (-0.23
ns).

Both endpoint types are clocked from the macro branch of the clock tree,
which arrives later than the register branch: at the slow corner `u_mem3`
is clocked at 2.01 ns and a typical capture flop at 1.47 ns, and at the
fast corner the clock gates in engine 2 are clocked about 0.45 ns after the
flops that feed them. Clock-tree synthesis inserted 22 delay buffers to
balance the two branches (5 in front of `u_mem3`, 0.54 ns at the slow
corner), the same number as in run 2c. On top of that skew come the 0.25
ns clock uncertainty and the memory's own hold time (0.24 ns on
`A_DIN[9]` at the fast corner).

The hold repair after global routing found 94 violating endpoints, inserted
10 hold buffers and reported a worst hold slack of +0.055 ns; sign-off
found -0.26 ns on the same netlist. Timing the finished design here with a
fresh global-route estimate reproduces sign-off within 0.01 ns for setup
and hold, so the repair step's view was wrong at the time it ran, most
likely on the nets its own setup repair had just changed (the log again
has `EST-0026`, missing routes, on new hold buffers).

Local repair tests on run 3's finished design, using that estimate:

| Hold repair settings | Slow-corner setup WNS / TNS | Fast-corner hold WNS |
|---|---|---|
| none (sign-off state) | -1.54 / -36.9 ns | -0.265 ns |
| margin 0.05 ns (current) | -1.54 / -56.0 ns | -0.056 ns, `u_mem2/A_ADDR` left failing |
| margin 0.05 ns, setup violations allowed | -2.04 / -147 ns | +0.052 ns |
| margin 0.35 ns, setup violations allowed | -5.52 / -728 ns | +0.350 ns |

The remaining conflict is on `u_mem2`'s address inputs: they are setup
critical at the slow corner and hold critical at the fast corner, so with
the faster wiring they cannot meet both. Fixing hold this way costs 0.5 ns
or more of slow-corner WNS, which undoes run 3's gain and more.

Decision: `DESIGN_REPAIR_MAX_WIRE_LENGTH` is removed again, so the
configuration is back to run 2c, which met hold. `local_build/` stays at
run 2c. No rerun is needed for that.

The common factor in the remaining setup failures and in the hold
conflict is the clock skew between the macro and register branches of the
clock tree. All but 3 failing setup paths start at a memory, where a later
memory clock costs setup directly, and the hold failures are at endpoints
on the late branch. Making the macro branch earlier would help both;
the CTS settings that control this (`CTS_DELAY_BUFFER_DERATE_PCT` and the
macro clustering options) are the next thing to look at, before another
run.

#### Where the slow-corner time goes, and run 4 (8 Dec 2026)

Clock-tree options checked first, by rerunning clock-tree synthesis here
on run 2c's placed design (25 s per run):

| CTS option | Delay buffers | Slow-corner setup WNS (placement estimate) | Fast-corner hold WNS |
|---|---|---|---|
| current | 26 | -2.37 ns | -0.28 ns |
| `-delay_buffer_derate` 0, 0.01 or 0.5 | 26 | unchanged | unchanged |
| `-no_insertion_delay` | 0 | -2.44 ns | -0.23 ns |
| `-balance_levels` | 26 | unchanged | unchanged |

The derate option documented to control the delay buffers has no effect in
this OpenROAD version, and removing the buffers another way moves setup and
hold by under 0.1 ns. The clock tree is not where the large gain is.

Run 2c's worst path at the slow corner, by component: 1.51 ns clock to the
memory, 5.50 ns memory clock to data, 4.68 ns in 11 fanout and repair
buffers, 7.25 ns in 18 logic gates, and 0.21 ns of wire. Wire is small
after the capacitance calibration, so moving the memory blocks would gain
little on this path. The buffers and logic, 11.9 ns between them, come
from the synthesized netlist: `AREA 0` maps for minimum area and leaves
high-fanout instruction bits to the buffer trees built after placement.

Synthesis recipes compared here: each netlist was synthesized with the
run's own synthesis script and settings, buffered with `repair_design` (no
placement, so no wire), and timed at the slow corner on flip-flop data
inputs.

| Recipe | Worst flip-flop slack | TNS | Failing | Cells | Area after buffering (incl. memories) |
|---|---|---|---|---|---|
| `AREA 0` (current) | -2.72 ns | -635 ns | 483 | 20,699 | 0.516 mm2 |
| `DELAY 0` | -4.70 ns | -1,497 ns | 538 | 20,845 | 0.539 mm2 |
| `DELAY 1` | -4.63 ns | -1,789 ns | 711 | 20,544 | 0.535 mm2 |
| `DELAY 2` | -5.79 ns | -1,973 ns | 594 | 20,754 | 0.536 mm2 |
| `DELAY 3` | -3.62 ns | -971 ns | 544 | 20,538 | 0.537 mm2 |
| `DELAY 4` | +0.10 ns | 0 | 0 | 24,916 | 0.565 mm2 |

The memory-to-flip-flop paths confirm it: from `u_mem3` the worst is -1.55
ns with `AREA 0` and +2.30 ns with `DELAY 4`. `DELAY 4` restructures the
logic for depth (repeated `&if -g` and `&synch2` passes in ABC). The
absolute numbers leave out wires and the timing repair the flow does, so
only the difference of about 2.8 ns is meaningful.

`DELAY 4` was the recipe of the first four-engine run, which did not
route (0.497 mm2 of cells, 9,559 buffers, Metal3 overloaded). This netlist
has 4,521 synthesis buffers and about 13% more cell area than run 2c's
netlist would have after the same buffering; run 3 routed with 4% more
area than run 2c in 57 passes, and the Metal3 capacity problem was fixed
afterwards by the power-stripe change.

#### Run 4: `SYNTH_STRATEGY` `DELAY 4` (set 8 Dec 2026)

On top of run 2c's settings (calibrated `LAYERS_RC`, timing repair after
global routing, fanout limit 8, no wire-length limit).

Expected movement: a large slow-corner setup gain, possibly meeting it;
about 13% more standard-cell area; more cells for detailed routing. Hold
is the main risk: shorter logic paths reach the memories and clock gates
earlier, and run 3 showed that the repair after global routing can
misjudge hold on those endpoints. If routing does not converge or hold
fails, run 2c stays in `local_build/`.

#### Run 4 status and next steps (9 Dec 2026)

Run 4 was stopped before it finished, for lack of cloud credits to leave it
running overnight; its results are logged when the partial reports are in.
To do next:

1. Run 4 again (`SYNTH_STRATEGY` `DELAY 4` on run 2c's settings) to
   completion.
2. Then, as its own run, the slew, capacitance and fanout repair after
   global routing (`RUN_POST_GRT_DESIGN_REPAIR`). In run 2a it made no
   changes, but that was before the wire capacitance was calibrated. The
   repair after placement is the only slew and capacitance repair in the
   flow, so violations created later (timing-repair resizing, hold and
   clock-tree buffers, routes longer than estimated) are never revisited.

Slew and capacitance violations only produce warnings in this flow:
`MAX_SLEW_VIOLATION_CORNERS` and `MAX_CAP_VIOLATION_CORNERS` match no
corners, setup fails the flow only at the typical corner, and hold fails it
at every corner. A pin over its slew limit is timed by extrapolation: the
memory libraries' timing tables stop at 0.476 ns input transition at the
typical corner, which is also their `max_transition`. For example, the
512-word block's address setup time at that corner rises from 0.20 ns to
0.61 ns across the table, and `u_mem2/A_ADDR[4]` was at 1.58 ns in run 2c,
well past the last measured point.

#### Run 4, partial result (AWS, stopped 9 Dec 2026)

The run was stopped during detailed routing. Everything up to the timing
repair after global routing finished; the comparison below is with run 2c
at the same steps (same step numbers, same settings apart from the
synthesis recipe).

| Measure | Run 2c (`AREA 0`) | Run 4 (`DELAY 4`) |
|---|---|---|
| Synthesized cell area (Yosys) | 284,648 um2 | 331,413 um2 (+16%) |
| Buffers added by the repair after placement | 3,474 | 618 |
| Hold buffers added after clock-tree synthesis | 33 | 1,634 (+4.5% area) |
| Standard-cell area after the repairs (step 46) | 371,745 um2 | 389,221 um2 (+4.7%) |
| Cells after the repairs | 27,859 | 27,579 |
| Estimated wire length after placement | 1.38 m | 1.77 m (+28%) |
| Global-route wire length | 2.50 m | 3.67 m (+47%) |
| Global-route overflow (Metal2 / Metal3 / Metal4) | 1 / 36 / 3 | 783 / 4,762 / 141 |
| Global-route layer usage (Metal2 / Metal3 / Metal4) | 46% / 52% / 21% | 69% / 71% / 30% |
| Slow-corner setup seen by the timing repair after global routing, at its start | WNS -5.53 ns, TNS -1,301 ns, 1,645 endpoints | WNS -2.10 ns, TNS -129 ns, 1,029 endpoints |
| Detailed routing, first round | 0 violations at pass 17 | 1,280 after all 64 passes |
| Detailed routing, second round | 0 at pass 8 | 2,337 at pass 50, when stopped |
| Runtime: post-CTS repair / global route / post-GRT repair | 1.5 / 3.7 / 26 min | 6.2 / 17.6 / 42 min |

Timing: at the same point in the flow and with the same estimate, the
`DELAY 4` netlist starts the post-routing timing repair 3.4 ns better on
WNS and with a tenth of the TNS, in line with the local comparison (about
2.8 ns). Sign-off timing for run 4 is not available, since the run did not
reach it.

Routing: the `DELAY 4` netlist has about the same number of cells after the
repairs but 28% more wire after placement, from the restructured logic
connecting more widely across the engines. Global routing then overflowed
by 5,686 units, mostly on Metal3, the only left-to-right layer, and
detailed routing did not converge. Of the 1,280 violations left after the
first round, 1,153 are shorts and 127 spacing errors (Metal4 593, Metal2
351, Metal3 336), clustered at the right edge of the tile (x above
1,150 um) at y = 100 to 150 um and y = 550 to 600 um, near the pin edges of
the two right-hand memory blocks, and at the bottom left (x = 200 to
400 um, y = 0 to 50 um). This is the same failure as the first four-engine
run with `DELAY 4`: the restructured netlist does not fit the routing
resources of this floorplan.

Hold: the faster logic made fast-corner hold much worse before repair, and
the repair after clock-tree synthesis added 1,634 hold buffers against 33
in run 2c, which also adds to the routing load.

Decision: `SYNTH_STRATEGY` is back to `AREA 0`. A delay-oriented netlist
would need more routing room than the tile has: a larger tile, fewer
engines, or synthesis that restructures only the instruction decode after
each memory read (the paths that fail) rather than the whole design. None
of these is set up.

#### Run 5: slew, capacitance and fanout repair after global routing (set 13 Dec 2026)

`RUN_POST_GRT_DESIGN_REPAIR` on, on top of run 2c's settings; it is the
only difference from run 2c.

Reason: the repair after placement is the only slew and capacitance repair
in the flow, and the timing repairs, hold buffers, clock-tree buffers and
longer-than-estimated routes after it leave violations nobody revisits:
run 2c ended with 366 slew violations at the slow corner, 104 at the
typical corner (111 of the 185 typical-corner pins in the violator list
are memory pins) and 80 capacitance violations per corner. In run 2a the
same step found 65 slew and 13 capacitance violations and changed nothing,
but it was working from the uncalibrated wire model, which made those nets
look about half as loaded as they are.

Mechanism: the step re-runs global routing, estimates parasitics from the
global routes, and runs `repair_design` with 10% slew and capacitance
margins at every corner, then legalises and routes globally again. It runs
before the timing repair after global routing, so that repair, including
its hold repair, sees the buffered nets.

Expected movement: fewer slew and capacitance violations at sign-off,
especially on long nets into the memories; small changes to setup either
way. The risk, from run 3, is hold: buffering the long nets into the
memories made those paths faster and broke fast-corner hold, and the hold
repair after global routing misjudged those endpoints. If hold fails, the
remaining option is a larger hold margin limited to those endpoints, which
LibreLane does not offer directly.

Not tested locally: this session's container was replaced, and the layout
tools and PDK used for the earlier local checks are no longer installed.

#### Before run 5: comparing every synthesis recipe (set 13 Dec 2026)

Only `AREA 0` and `DELAY 4` have been through full runs; `DELAY 0` to `3`
were compared locally on timing only, and `AREA 1` to `4` not at all. The
recipes are separate ABC command sequences, not levels of one setting
(LibreLane's `construct_abc_script.py`), so no ranking can be assumed.
`tools/synth_explore.sh` compares them in two stages:

1. `synth`: LibreLane's `SynthesisExploration` flow, which synthesizes
   with `AREA 0` to `3` and `DELAY 0` to `4` and times each netlist before
   placement (gates, area, worst register-to-register setup slack, worst
   setup slack, TNS). The project's power-grid steps are removed from the
   copy of the config it uses, since this flow stops before them. Caveat:
   with no placement there is no fanout buffering, so recipes that buffer
   inside ABC (`AREA 3`, `DELAY 4`) are favoured.
2. `route <recipes>`: the normal flow up to global routing for chosen
   recipes, summarised by `tools/synth_explore_summary.py`: synthesized
   and placed cell area, estimated wire after placement, hold buffers after
   clock-tree synthesis, global-route wire length and overflow per layer.
   This is the check that would have caught run 4 (28% more wire after
   placement, overflow 5,686 against 40).

A recipe replaces `AREA 0` only if it times better in stage 1 and its
overflow in stage 2 is close to `AREA 0`'s.

#### Run 5, result (26 Dec 2026, hardened locally)

The flow completed. The only setting that differs from run 2c is
`RUN_POST_GRT_DESIGN_REPAIR`.

| Measure | Run 2c | Run 5 |
|---|---|---|
| Setup, slow corner: WNS / TNS / failing | -1.63 ns / -23.1 ns / 68 | -0.50 ns / -18.3 ns / 104 |
| Setup, typical and fast corners | met | met |
| Hold WNS, fast / typical / slow | 0.013 / 0.220 / 0.577 ns | 0.027 / 0.213 / 0.477 ns |
| Max slew, slow / typical / fast | 366 / 104 / 75 | 115 / 22 / 13 |
| Max capacitance, slow / typical / fast | 80 / 81 / 83 | 23 / 24 / 24 |
| Max fanout | 158 | 150 |
| Delay cells in netlist / on failing paths | 2,030 / 12 | 2,003 / 10 |
| Standard-cell area | 371,968 um2 | 373,788 um2 (+0.5%) |
| Routed wire length | 1,900,131 um | 1,900,622 um |
| Detailed routing, passes per round | about 17, 8 | 49, 8, 4 |
| DRC (KLayout), LVS, antenna, power grid | clean | clean |
| Static IR drop, worst | 1.27 mV | 1.33 mV |
| Runtime | 1.1 h (AWS) | 3.3 h (local PC, routing 2.4 h) |

The slow-corner maximum frequency goes from about 55 MHz to about 58 MHz.
The repair found 150 slew and 88 capacitance violations from the global
routes and inserted 165 buffers in 220 nets. In run 2a, before the wire
capacitance was calibrated, the same step changed nothing. The hold failure
expected from run 3 did not happen.

Remaining slew violations at the typical corner are 22 pins, 20 of them
memory inputs, and the worst is 1.5 times its limit (3.3 times in run 2c).
`u_mem2/A_ADDR[4]`, the worst pin in run 2c, is within its limit. The 104
failing setup paths start at `u_mem3` (58), `u_mem2` (45) and `u_mem0` (1).

Decision: run 5 replaces run 2c in `local_build/`. The number of failing
endpoints is higher, but the worst and total shortfall are both lower and
every other count is better or about equal.

#### Synthesis recipes compared after placement (26 Dec 2026)

`tools/synth_explore.sh` did nothing in the overnight run: LibreLane
requires the folder given to `--force-run-dir` to exist, and the script
deleted it without recreating it. This is fixed. The comparison was then
run separately, with the same OpenROAD and Yosys builds as the 3.1.0.dev4
container. `AREA 4` is not a valid recipe in this version.

The timing column of the `SynthesisExploration` flow does not help here: it
reports -49.12 ns for every recipe, because nothing is buffered at that
point. Each recipe was instead placed on the real floorplan with the run's
settings, including the buffering after placement, and timed at the slow
corner with the calibrated wire capacitance and an ideal clock:

| Recipe | Cell area | Cells | Estimated wire | Slow-corner WNS / TNS |
|---|---|---|---|---|
| `AREA 0` | 311,333 um2 | 24,789 | 1.38 m | -9.18 / -4,546 ns |
| `AREA 1` | 311,072 um2 | 24,642 | 1.39 m | -9.47 / -4,739 ns |
| `AREA 2` | 307,945 um2 | 24,080 | 1.38 m | -8.76 / -4,116 ns |
| `AREA 3` | 335,486 um2 | 29,439 | 1.74 m | -6.03 / -2,160 ns |
| `DELAY 0` | 340,158 um2 | 25,444 | 1.77 m | -11.73 / -5,818 ns |
| `DELAY 1` | 334,183 um2 | 24,959 | 1.63 m | -10.77 / -4,739 ns |
| `DELAY 2` | 334,670 um2 | 24,928 | 1.63 m | -10.73 / -4,954 ns |
| `DELAY 3` | 338,315 um2 | 25,277 | 1.82 m | -10.89 / -5,548 ns |
| `DELAY 4` | 336,782 um2 | 24,965 | 1.77 m | -4.83 / -1,542 ns |

The slacks are before any timing repair, so only the differences mean
anything. The areas and wire lengths of `AREA 0` and `DELAY 4` match runs
2c and 4. `DELAY 0` to `3` are worse on both timing and wire. `AREA 3` is
faster but needs as much wire as `DELAY 4`, which did not route; its global
routing was not run to the end. `AREA 2` is slightly faster than `AREA 0`
with no extra wire, and its global routing gives an overflow of 37 (40 for
`AREA 0`), 2.51 m of wire (2.50 m) and 26 hold buffers after clock-tree
synthesis (33).

#### Run 6: `SYNTH_STRATEGY` `AREA 2` (set 26 Dec 2026)

On top of run 5's settings; the only difference from run 5.

Expected movement: a small slow-corner gain. The estimate is 0.42 ns better
before repair, against a remaining shortfall of 0.50 ns, but a difference
that small can be lost or exceeded in placement and routing. Area and
routing should be about the same. Hold at the fast corner (0.027 ns in run
5) is the check that could fail. If run 6 is not better, run 5 stays.

Result (27 Dec 2026): failed, with 4 routing violations and 2 LVS errors.
Run 5 stays in `local_build/`.

| Metric | Run 5 | Run 6 |
|---|---|---|
| Routing violations / LVS errors | 0 / 0 | 4 / 2 |
| Slow-corner setup, worst path | -0.50 ns | -1.13 ns |
| Slow-corner setup, total / failing paths | -18.3 ns / 104 | -11.1 ns / 41 |
| Fast-corner hold, worst path | +0.027 ns | +0.048 ns |
| Slew violations, slow / typical / fast | 115 / 22 / 13 | 91 / 25 / 19 |
| Capacitance violations, slow / typical / fast | 23 / 24 / 24 | 25 / 27 / 31 |
| Standard-cell area | 373,788 um2 | 372,427 um2 |
| Routed wire | 1.901 m | 1.913 m |

- All four violations are one short on Metal2 at x 442, y 259 um: the clock
  input wire, which crosses the chip to the first clock buffer, against the
  input pin of one gate (`_19149_`).
- Detailed routing took 14.3 hours, against 3.3 for the whole of run 5. The
  passes after 53 took 7.9 of those hours and removed no violation in either
  round that reached them.
- Fewer paths fail than in run 5, but the worst are further off. The three
  worst each end in a delay cell of about 0.63 ns.

The estimate that favoured `AREA 2` was made after placement; its 0.42 ns
did not survive to the finished layout.

#### Run 7: one-byte program writes and repair margin 0.6 (set 27 Dec 2026)

Two changes from run 5, made together at the owner's request. If the result
is worse, a second run is needed to tell which of them caused it.

1. Planned item 5, in `src/pe_regs.sv`, `src/project.sv` and
   `src/pe_engine.sv`. The host's program bytes are stored one at a time as
   they arrive, instead of four at once after a 24-bit buffer (`wbuf_q`,
   removed). Host and engines now both send each memory block 8 data bits and
   a 2-bit byte number; one switch per block picks between them, and a
   decoder after it drives the block's bit mask (`A_BM`).
2. `GRT_RESIZER_SETUP_SLACK_MARGIN` 0.6 instead of 0.025 (next section).

`SYNTH_STRATEGY` is back at `AREA 0`. `DRT_OPT_ITERS` stays at 64: a lower
limit would save hours on a run that is stuck, but could also stop one that
would still have finished.

Why a 2-bit byte number: the first version sent four select lines, already
decoded. Two bits need two switches per block instead of four, and one
decoder replaces the one in the engine.

| Local trial, `AREA 0` | Before | Four select lines | Two-bit number (used) |
|---|---|---|---|
| Cells after synthesis | 21,302 | 20,963 | 20,894 |
| Flip-flops | 1,681 | 1,657 | 1,657 |
| Standard cells after placement | 24,789 | - | 24,298 |
| Global-route overflow | 40 | - | 0 |
| Global-route wire | 2.500 m | - | 2.336 m |

Checks in RTL simulation:

- Old and new designs side by side on the same inputs, comparing every output
  pin and the memory signals of every running engine on every clock: no
  difference in 2.71 million clocks. This covers the 23 whole-chip tests and
  one that rewrites each engine's whole memory while the other three load,
  store and send bits without a pause (5,344 memory writes made while others
  ran). A fault planted in an earlier trial of this comparison was caught.
- All 23 whole-chip tests on the FPGA source set, and all 19 engine tests.
- Bytes written one at a time are stored alone, and are ignored while the
  engine runs. This test joins `test/test.py` together with run 7's netlist:
  the netlist now in `local_build/` (run 5) has the old behaviour and would
  fail it.

One behaviour changes: part of a word can now be written, where before
nothing was stored until its fourth byte. Instruction timing is unchanged.

Expected movement: slow-corner setup from -0.50 ns to around zero; fewer slew
violations on the memory blocks' data and mask inputs, which were 20 of run
5's 22 at the typical corner. Checks that could fail: hold at the fast corner
and routing. The placement is new, so run 5's clean routing does not carry
over. Until run 7 is in, `local_build/` is run 5, built from the source
before this change (`8785d7c`). If run 7 fails, either the source goes back
to that or another run is needed.

Result (27 Dec 2026): completed, clean in routing, antenna, DRC and LVS.

| Metric | Run 5 | Run 7 |
|---|---|---|
| Slow-corner setup, worst path | -0.505 ns | -0.348 ns |
| Slow-corner setup, total / failing paths | -18.3 ns / 104 | -0.35 ns / 1 |
| Highest clock at the slow corner | 58.2 MHz | 58.7 MHz |
| Fast-corner hold, worst path | +0.027 ns | +0.057 ns |
| Slew violations, slow / typical / fast | 115 / 22 / 13 | 161 / 70 / 21 |
| Capacitance violations, slow / typical / fast | 23 / 24 / 24 | 14 / 14 / 16 |
| Fanout violations | 150 | 140 |
| Standard-cell area | 373,788 um2 | 369,675 um2 |
| Routed wire | 1.901 m | 1.812 m |
| Power, tool estimate | 10.4 mW | 10.6 mW |
| Detailed routing | clean after pass 53 of its first round | clean after pass 41 of its first round; 2 h in all |

- The failing path starts and ends at `u_mem2` and ends at its enable input.
  One wire on it, `mem_ren[2]`, joins two points 201 um apart but was routed
  over 851 um. The gate driving it takes 2.0 ns; the estimate before detailed
  routing had 0.56 ns and more than 2 ns to spare on this path. Without the
  detour no path would fail.
- The expected drop in slew violations did not happen. Each data line now
  feeds four pins of a memory block and each mask line eight, often from a
  single gate of the smallest size, so one weak gate is counted at every pin.
  66 of the 70 at the typical corner are such pins. The repair after global
  routing saw them, but added a buffer only at the far end.

Decision: run 7 replaces run 5 in `local_build/`. Setup, hold, capacitance,
area and wire are better, and the source and the layout match again. The
slew count is the one figure that is worse; run 8 addresses it.
`test_single_byte_writes` is now in `test/test.py`; all 25 whole-chip tests
pass on run 7's netlist.

#### Run 8: `GRT_DESIGN_REPAIR_MAX_SLEW_PCT` 70 (set 27 Dec 2026)

One change: the slew and capacitance repair after global routing aims for
30% of the slew limit instead of 90%. Tried locally on run 7's database,
repeating that step and the timing repair after it. All figures use wire
estimated from the global routes:

| Measure after both repairs | 10% (run 7) | 70% |
|---|---|---|
| Slew violations, slow / typical | 109 / 97 | 3 / 0 |
| Worst slow-corner path from a memory block | 0.82 ns spare | 0.55 ns spare |
| Fast-corner hold, worst path (estimate) | -0.29 ns | -0.28 ns |
| Cells | 27,376 | 28,068 |
| Global-route wire | 2.334 m | 2.342 m |
| Global-route overflow | 0 | 0 |

At 50% there were 44 / 42 left after the first of the two steps.

Expected movement: most slew violations gone. The slow corner meets 60 MHz
only if no wire is routed as badly as `mem_ren[2]` was; the setting does not
prevent that. Checks that could fail: hold at the fast corner and routing.
If either does, run 7 stays.

Result (27 Dec 2026): 60 MHz is met at all three corners, for setup and
hold, with no slew violations. Clean in routing, antenna, DRC and LVS.

| Metric | Run 7 | Run 8 |
|---|---|---|
| Slow-corner setup, failing paths | 1 (-0.348 ns) | 0 |
| Smallest setup slack into a register, slow / typical / fast | -0.35 / 3.46 / 5.13 ns | 0.22 / 4.41 / 5.66 ns |
| Smallest hold slack, slow / typical / fast | 0.59 / 0.25 / 0.057 ns | 0.49 / 0.19 / 0.019 ns |
| Slew violations, slow / typical / fast | 161 / 70 / 21 | 0 / 0 / 0 |
| Capacitance violations, slow / typical / fast | 14 / 14 / 16 | 4 / 4 / 5 |
| Fanout violations | 140 | 132 |
| Standard cells | 27,409 | 28,187 |
| Standard-cell area | 369,675 um2 | 383,934 um2 |
| Routed wire | 1.812 m | 1.819 m |
| Power, tool estimate | 10.6 mW | 10.7 mW |
| Detailed routing | 2 h | 3 h 28 min; clean after pass 52 of its first round |

- The slack figures already include 0.25 ns of clock uncertainty and 5%
  derating of the delays. The 0.019 ns of hold is what is left after that.
- The report's worst setup slack reads 0.0000 at every corner. Those are the
  864 storage latches, which borrow time from the next phase by design; the
  table gives the worst path into a register instead.
- Four of the five capacitance violations are memory outputs (`u_mem0` bits
  2, 3 and 14, `u_mem3` bit 20), at most 0.022 pF over a limit of 0.064 pF.
  The fifth, at the fast corner only, is 0.002 pF over 0.300 pF.
- The wire that failed run 7, `mem_ren[2]`, is 19 um long in this layout.

Decision: run 8 replaces run 7 in `local_build/`. The slow-corner and slew
work ends here; the remaining warnings do not justify another run by
themselves. All 25 whole-chip tests pass on run 8's netlist.

#### Next steps checked on run 5's data (27 Dec 2026)

Planned item 4 (delay cells on setup-critical paths) is not worth a run any
more. In run 5 only 9 of the 104 failing slow-corner paths contain a delay
cell, and the worst of them is 0.21 ns short, against 0.50 ns for the worst
path. Six of the nine end at `u_mem3`. (Run 6, above, does have delay cells on
its three worst paths. The larger repair margin covers those as well.)

What holds the worst paths back is the repair after global routing. It aims
for 0.025 ns of spare time on its own estimate and stopped there, and the
finished layout then came out 0.50 ns short. The worst path still has three
of the smallest buffers in a row (0.88, 0.68 and 0.57 ns) and one small gate
driving a long wire (1.66 ns).

Tried locally on run 5's database, repeating only that step with
`GRT_RESIZER_SETUP_SLACK_MARGIN` at 0.6 instead of 0.025. Both results timed
the same way, on wire estimated from the global routes:

| Measure, slow corner | 0.025 (run 5) | 0.6 |
|---|---|---|
| Worst path starting at a memory block | 0.25 ns short | 0.47 ns spare |
| Failing paths | 6 | 0 |
| Cells made larger / buffers added | 249 / 180 | 566 / 240 |
| Total cells | 27,948 | 28,028 |
| Global-route wire length | 2,497,701 um | 2,508,271 um |
| Global-route overflow | 34 | 36 |

This setting is part of run 7. The result after detailed routing and
extraction is not known yet; hold at the fast corner is again the check to
watch.

Planned item 5 (one-byte program-memory writes) is described under run 7.

### Power-grid check

The 913,193 in the metrics is stale. LibreLane's own check runs inside
`OpenROAD.GeneratePDN`, before `Project.ExtendPowerStripes` has run the
stripes across the memory blocks, and it counts the blocks' supply pins as
unconnected. A new flow step, `Project.CheckPowerGridAfterStripes`
(`librelane_plugin_jsasic_pdn.py`, `check_power_grid.tcl`), repeats the same
OpenROAD check after the extension and overwrites the same metrics. Run on
the current design up to that step (6 Dec 2026): 913,193 before the
extension, the same figure as the baseline, and 0 after it ("All shapes on
net VPWR are connected", the same for VGND).

### Metal fill and density

Tiny Tapeout adds metal fill to the whole chip on its IHP SG13G2 shuttles:
`fill/Makefile` in TinyTapeout/tinytapeout-ihp-26b runs the PDK's KLayout
filler on the assembled chip and then checks density there. The precheck
on a tile (tt-support-tools, `precheck/precheck.py`) runs IHP's main KLayout
deck, which does not include the density rules; they are a separate runset
(`rule_decks/density.drc`). No chip-level repository for a CMOS5L shuttle
was found, so whether the same is done on the CMOS5L shuttle is unconfirmed;
the Tiny Tapeout organisers would know.

The tile against IHP's CMOS5L density runset (KLayout 0.28.16, the committed
GDS, 6 Dec 2026):

| Layer | Global density | Rule |
|---|---|---|
| Activ | 39.2% | 35-55%, passes |
| GatPoly | 27.2% | at least 15%, passes |
| Metal1 | 40.6% | 35-60%, passes |
| Metal2 | 16.0% | at least 35%, fails (M2.j) |
| Metal3 | 23.5% | at least 35%, fails (M3.j) |
| Metal4 | 25.3% | at least 35%, fails (M4.j) |
| TopMetal1 | 0% | at least 25%, fails (TM1.c); the tile does not use the layer |

No 800 x 800 um window rule was reported. The failures are what fill is for,
and the tile is not filled: fill adds capacitance to signal wires and is
done at chip level on the IHP shuttles that have been published.

### Supply locations for IR drop

Not found for CMOS5L. On the published SG13G2 shuttles each tile is powered
through its own power switch (tt-multiplexer `pg/ihp-sg13g2`) and tile power
pins are on TopMetal1, while the CMOS5L tile's supply pins are its Metal4
stripes (VPWR and VGND, full height), so the SG13G2 arrangement does not say
where the CMOS5L chip grid meets them. No `VSRC_LOC_FILES` file was written.
OpenROAD's IR-drop analysis is static; with the flow's default supply points
it reports 0.63 mV worst drop.

## FPGA bring-up (19 Nov 2026)

| Finding or decision | Reason or evidence |
|---|---|
| The Analog Discovery 3 is the host for the FPGA build (`firmware/ad3_host.py`), through the WaveForms SDK's SPI functions | Fewer cables than a separate MicroPython board, and the same instrument then watches the protocols |
| The AD3's SPI link runs at 4 MHz | A sweep of ID reads (20 at each rate) came back one bit late every time at 500 kHz and below, sometimes at 1 MHz, and never at 2 or 4 MHz. The chip changes its data bit up to 5 chip clocks after each rising clock edge (spec section 2.1); the AD3 evidently samples later in the bit at low rates |
| Each transfer is sent one bit per SPI word, with seven padding bits at the end | Reads of known registers returned the first 3 or 4 bits of the last byte of each call and zeros after them, at both 2 and 4 MHz, while values written arrived intact. The padding absorbs the loss, and the chip discards an unfinished byte, so it writes nothing and takes nothing from a FIFO |
| Test programs that send continuously leave an idle gap longer than a frame | A UART receiver started in the middle of a stream with 4-bit gaps locked onto a wrong start bit and decoded the same wrong bytes every time; with a 1 ms gap it decodes correctly |
| Checks that keep running with no host (`firmware/hw_checks.py`) | Only one program can hold the AD3 at a time, so the host script loads the checks and then releases the instrument to WaveForms |

## Open questions the probe build answered

All four were answered by the layout run of 12 November 2026: the flow accepts
the tile and the memory block, the SystemVerilog subset passes, the stripes
land on the block (worst voltage drop 0.14 mV), and the loop has 9.0 ns of
slack. The questions were:

1. Does the flow accept an 8x4 tile with a memory block?
2. Which SystemVerilog constructs pass both the synthesis parser and the
   simulator in the flow's tool versions?
3. Do the power stripes land on the memory block's supply columns?
4. How much slack is there in the memory-output-to-memory-address loop at
   60 MHz?
