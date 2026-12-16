# Light Link

[![simulation](https://github.com/AriyanAzami/light-link/actions/workflows/sim.yml/badge.svg)](https://github.com/AriyanAzami/light-link/actions/workflows/sim.yml)
![Verilog](https://img.shields.io/badge/HDL-Verilog--2005-blue)
![FPGA](https://img.shields.io/badge/FPGA-Intel%20MAX%2010%20(DE10--Lite)-0071c5)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

An optical serial link built entirely in FPGA logic. Text is sent through the air by blinking an LED, picked up by a photoresistor and the MAX 10's on-chip ADC, decoded, checked for errors, and shown on an LCD1602 and the 7-segment displays. Everything is Verilog on a Terasic DE10-Lite: there is no microcontroller or soft CPU.

![The working link on the DE10-Lite: LED and photoresistor on the breadboard, LCD showing TX and RX, HEX showing 55 0000](docs/hardware_setup.jpg)

*The link running on the board after calibration: the LCD shows the transmitted and received preamble, HEX5–4 show the last received byte (`55`) and HEX3–0 the error count (`0000`).*

Course project for EECS 3201 (Digital Logic Design), York University, Fall 2026, by Ariyan Azami and Arshia Azimlooyeshanejany.

## Highlights

- **Adaptive receiver front end.** The threshold learns the light and dark levels from a preamble, slices with hysteresis (a digital Schmitt trigger), and keeps tracking room-light drift afterwards.
- **16x oversampled UART receiver** with a 3-sample majority vote, even parity, stop-bit checking and automatic resynchronization after a damaged frame.
- **Built-in bit-error-rate tester.** A PRBS-7 stream is checked by a self-synchronizing predictor, so BER can be measured on the board at 8 speeds from 5 to 80 bps.
- **One 50 MHz clock domain for all user logic.** All timing comes from one-clock enable pulses; asynchronous inputs (keys, switches) are synchronized at the boundary. Only the ADC IP runs on its own 10 MHz PLL clock.
- **Self-checking verification.** Seven Icarus Verilog testbenches, including the full link through a modelled photoresistor, run in GitHub Actions on every push.

## How it works

![System diagram](docs/system_diagram.png)

1. **tx_control** (FSM) decides what to send: a 6-byte `0x55` preamble after reset, the character on the switches, a stored message, or a PRBS-7 test stream.
2. **tx_fifo** queues the bytes; **uart_tx** frames each one (start, 8 data bits LSB first, even parity, stop, 2 idle bits) and shifts it out to the LED, one bit per bit time.
3. **adc_reader** samples the photoresistor divider on A0 with the MAX 10 ADC (12-bit).
4. **threshold** learns the light and dark levels during the preamble, sets the cut-off halfway, and applies hysteresis to produce a clean bit.
5. **uart_rx** (FSM) oversamples 16 times per bit, takes a majority vote of the 3 centre samples, rebuilds the byte, and checks parity and the stop bit. After a damaged frame it waits for an idle gap before resynchronizing.
6. **lcd_buffer / lcd_driver**, **bin2bcd / hex7seg** and the LEDs display the result; **ber_check** measures the bit error rate in test mode.

All user logic runs on one 50 MHz clock (the ADC IP has its own 10 MHz PLL clock); **tick_gen** provides one-clock enable pulses for the bit rate (5–80 bps), the LCD (50 µs) and timers (1 ms).

### In simulation

![Simulated waveform: LED drive, ADC sample with learned levels and threshold band, and decoded bits with received characters](docs/sim_waveform.png)

*From `tb_link` running the real RTL: the LED drives a first-order photoresistor model; after 1.5 s of calibration the threshold sits halfway between the learned levels and the receiver starts decoding the preamble (`U`) and then the message.*

## Results

Simulation (Icarus Verilog, as reported by `./run_sims.sh`; the testbenches enforce the pass/fail conditions, such as zero bad bytes and zero bit errors at 20 bps):

| Test | Result |
| --- | --- |
| Message mode, 20 bps | 14/14 bytes received, 0 damaged (`HELLO EECS3201`) |
| BER test, 20 bps | 232 bits scored, 0 bit errors |
| BER test, 80 bps | 264 bits scored, 58 bit errors (22%): faster than the photoresistor can follow |
| Slow-sensor model (fall time 4x rise), 20 bps | 464 bits scored, 0 bit errors |
| UART loopback | all 256 byte values, injected parity error detected |

Synthesis (Quartus Prime Lite 25.1, 10M50DAF484C7G):

| Resource | Used |
| --- | --- |
| Logic elements | 2,044 of 49,760 (4%) |
| Registers | 829 |
| ADC blocks / PLLs | 1 of 2 / 1 of 4 |
| Timing at 50 MHz (slow 85 °C corner) | met: setup slack +1.18 ns (Fmax 53.1 MHz), hold slack +0.34 ns; no unconstrained paths |

The link was built and demonstrated on the board (photos above and below); bench BER numbers were not recorded before the setup was taken apart. The speed is limited by the photoresistor's response time (tens of milliseconds); a photodiode would allow much higher rates with the same logic.

## Design decisions

- **Why a learned threshold?** Room light changes the photoresistor's readings far more than the LED does, so any fixed cut-off fails somewhere. Learning both levels from a known `0x55` preamble makes the link work in any room, and the 1/8 tracking step follows slow drift without reacting to single bits.
- **Why hysteresis?** The photoresistor's edges are slow (see the waveform). Without a dead band around the threshold, noise near the crossing would make the bit chatter and fake start bits.
- **Why 16x oversampling and a vote?** There is no clock wire, so the receiver times each bit from the falling edge of the start bit and samples the middle, where the light has settled. Voting on three samples rejects a single noisy reading.
- **Why parity and a separate BER mode?** Parity catches single-bit errors cheaply in normal use; the PRBS-7 mode counts every bit error, which is what is needed to find the link's speed limit.

## Hardware

| Part | Connection (DE10-Lite Arduino header) |
| --- | --- |
| LED | D8 → 220 Ω → LED anode; cathode → GND |
| Light sensor | 5V → photoresistor → A0; A0 → 10 kΩ → GND |
| LCD1602 (4-bit mode) | RS → D2, E → D3, D4–D7 → D4–D7, RW → GND, contrast pot → pin 3, backlight via 220 Ω |

Point the LED at the photoresistor from about 1 cm and shield them from room light.

## Build and run

1. Open `light_link_top.qpf` in Quartus Prime Lite (tested with 25.1), device `10M50DAF484C7G`.
2. Processing → Start Compilation. (Or download the pre-built `light_link_top.sof` from the [Releases](https://github.com/AriyanAzami/light-link/releases) page.)
3. Tools → Programmer → select `output_files/light_link_top.sof` → Start.
4. All switches down, press KEY1. The first 1.5 s are calibration; the receiver is held in reset meanwhile, so it misses the first preamble bytes. After that the LCD shows `TX:UUUUUU` and `RX:UUUU`, and the HEX displays show `55 0000`.

## Controls

| Control | Function |
| --- | --- |
| SW9–SW8 | Mode: `00` send character, `01` send message, `10` bit-error-rate test, `11` send character with an injected bit error |
| SW6–SW0 | Character to send (7-bit ASCII) |
| SW7 | Slow mode (5 bps instead of 10) outside the BER test |
| SW2–SW0 | Speed in the BER test: 5, 10, 20, 30, 40, 50, 60, 80 bps |
| KEY0 | Send / start-stop the BER test |
| KEY1 | Reset and recalibrate |

Displays: LCD shows sent and received history (`?` = damaged byte) or the BER counts (B = bits checked, E = bit errors). HEX5–4 show the last received byte, HEX3–0 the error count. LEDR0/1 = TX/RX bit, LEDR2 = link OK, LEDR3 = parity error, LEDR4 = framing error, LEDR5–9 = light level.

## Simulation

With [Icarus Verilog](https://steveicarus.github.io/iverilog/) installed:

```sh
./run_sims.sh
```

The script runs every testbench, stops with a non-zero exit code if any check fails, and prints a summary. The testbenches cover the PRBS generator, FIFO, UART loopback with error injection, receiver resynchronization after joining mid-stream, the LCD start-up sequence, the full link with a modelled light sensor, and a slow-sensor case. The same script runs in GitHub Actions on every push.

## Known limitations

- **Speed.** The photoresistor limits the link: in simulation it is error-free at 20 bps and errors appear at 80 bps.
- **Resynchronization.** After a damaged frame the receiver waits for an idle gap of 2.25 bits. Normal text and the PRBS stream recover within a few frames, but a payload with long runs of 1 bits (such as `0xFF`) can look like an idle gap. A framing preamble or a DC-balanced line code (e.g. Manchester) would remove this.
- **BER counting.** A framing error is counted as 8 bit errors, and a frame that is missed entirely is not counted, so the BER figure is an estimate rather than an exact end-to-end count.
- **Shared clock.** Transmitter and receiver run from the same board clock, so tolerance to a clock mismatch between two separate boards has not been tested.

## Repository layout

| Path | Contents |
| --- | --- |
| `rtl/` | Design sources (`light_link_top.v` is the top level) |
| `tb/` | Self-checking Icarus Verilog testbenches |
| `bringup/` | Small designs used during hardware bring-up (LED, ADC, LCD); not part of the main build |
| `quartus/` | Pin assignment script and timing constraints |
| `adc_ctrl/`, `adc_ctrl.qsys` | Intel Modular ADC IP generated by Platform Designer |
| `docs/` | Diagram, simulation figure and photos |
| `.github/workflows/` | Continuous integration (simulation) |

## Bring-up

![LCD bring-up test showing HELLO EECS3201 / LIGHT LINK TEST](docs/lcd_bringup.jpg)

*The LCD was brought up on its own first with `bringup/test3_lcd.v` before the link was connected. The LED, ADC and LCD each got a small test design like this.*

![Debugging the link: LCD shows damaged bytes as ? and HEX shows an error count of 2](docs/hardware_closeup.jpg)

*A run during testing: damaged bytes are shown as `?` on the LCD and the error counter (HEX3–0) reads 2.*

## Authors and AI use

- Ariyan Azami ([@AriyanAzami](https://github.com/AriyanAzami))
- Arshia Azimlooyeshanejany ([@Arshiaa85](https://github.com/Arshiaa85))

Both authors built, tested and demonstrated the project together (lab section 02). Claude (Anthropic) was used for brainstorming, drafting code and testbenches, debugging and documentation; the hardware build, testing and integration were done by the authors.

## License

MIT for the authors' own files (see [LICENSE](LICENSE)). The generated Intel IP in `adc_ctrl/` stays under Intel's terms.
