# Example programs

Protocol programs for the engines, assembled with `tools/pasm.py`. Each is
tested in simulation against a model of the device at the other end of the
wire (`test/engine/test_protocols.py` and `test/test.py`). The comment block
at the top of each file gives its pins, settings and the data format it
exchanges with the host.

| File | Protocol | Engine | Notes |
|---|---|---|---|
| `uart_tx.s` | UART transmit | any | Every bit edge on the exact tick |
| `uart_rx.s` | UART receive | any | Tolerates a sender 2% fast or slow |
| `spi_controller.s` | SPI controller, mode 0 | any | Four ticks per bit |
| `i2c_controller.s` | I2C controller | any | Commands come from the host |
| `i2c_target.s` | I2C target | any | 16-byte register map; tested at 400 kHz |
| `usb_ls_device.s` | Low-speed USB device | 3 | Needs the CRC unit and the larger FIFOs |
| `eth_tx.s` | 10BASE-T transmit | 2 or 3 | Needs the CRC unit; frames up to 1,514 bytes on engine 2, 492 on engine 3 |
| `eth_tx_stream.s` | 10BASE-T transmit, data from the input pins | 2 or 3 | Needs the CRC unit; back-to-back frames, none stored |
| `eth_rx.s` | 10BASE-T receive | 3 or 2 | Needs the CRC unit; frames up to 636 bytes on engine 3, full size on engine 2 |

The programs range from 5 to 232 instructions. Each starts by setting the
pin directions and idle levels it needs, since pins come out of reset as
inputs.

`i2c_target.s` keeps its register map in the unused end of its own memory
block, reached with `ldm` and `stm`, so it runs on any engine, including
those with only 4 bytes of data memory.

## USB low speed

`usb_ls_device.s` is the device side of a 1.5 Mbit/s USB link. The engine
handles the line: it finds the sync pattern, recovers the bit clock from
the data transitions, undoes NRZI coding and bit stuffing, checks the CRC16
of data packets, and answers within the bus turnaround time (an ACK for
good data; the prepared packet or a NAK for an IN token). When sending it
adds sync, bit stuffing, NRZI coding, the CRC16 and the end-of-packet.

The host handles the protocol above packets, such as answering enumeration
requests. Received packets reach it through the receive FIFO, and it
prepares replies in the transmit FIFO; `USBDevice` in `firmware/pe_host.py`
does this. NAKed IN tokens are not reported, because a host computer
repeats them until the device is ready and they would fill the FIFO.

Not done by the engine: checking the CRC5 of tokens (the CRC unit holds one
polynomial at a time), comparing token addresses, and reporting bus resets;
the host can see all three. The pull-up on D- and the series resistors are
outside the chip.

## Ethernet

`eth_tx.s` is a 10BASE-T transmitter. The host writes a frame (up to 1,514
bytes) into engine 2's memory block and signals the engine, which computes
the frame check sequence in its CRC unit and sends the preamble, frame and
FCS in Manchester code, followed by the end-of-frame pulse. While idle it
sends link pulses. `Ethernet` in `firmware/pe_host.py` is the host side.

At 60 MHz each 10 Mbit/s bit is six clocks, so the bit loop is unrolled to
put every half-bit edge on its exact clock. 10BASE-T requires the clock to
be within 0.01% of 60 MHz, and the line needs a resistor network and an
isolating transformer outside the chip.

`eth_tx_stream.s` sends the same signal on the same pins but takes the data
from `in4` to `in7` while it sends, four bits at a time. `in3` marks valid
data and `out5` changes level each time the next four bits are wanted, once
every 400 ns. Nothing is stored, so frames follow each other with only the
9.6 us gap of the standard. In simulation a source modelled on the RP2350's
PIO at 150 MHz could answer 270 ns later than it does and still be read
correctly. The handshake is described at the top of the file, and
`firmware/eth_stream.py` is the RP2350's side. It uses `in6`, so `eth_rx.s`
has to be moved to another input to run beside it.

`eth_rx.s` is the receiver, on `in6`. It finds the preamble, takes each bit
just after the change in its middle, checks the frame check sequence as the
bits arrive and leaves the frame in the engine's memory block. It then
reports the length and a status byte and halts, so the host can read the
frame; frames that arrive before the host restarts it are missed. Fragments
under 64 bytes are dropped. `EthernetReceiver` in `firmware/pe_host.py` is
the host side. The transmitter and receiver run at the same time on engines
2 and 3, whichever way round suits the frame sizes.

In simulation it accepts jitter of up to 8 ns on every edge, less than the
13.5 ns the standard asks of a receiver, and clock errors far beyond the
0.01% allowed. The pin needs a logic level from a comparator behind a
transformer. It has not been tried on a real line.
