create_clock -name MAX10_CLK1_50 -period 20.000  [get_ports MAX10_CLK1_50]
create_clock -name ADC_CLK_10    -period 100.000 [get_ports ADC_CLK_10]
derive_pll_clocks
derive_clock_uncertainty

# The board oscillators have no fixed phase relationship. Keep the ADC PLL
# output with its reference clock; derive_pll_clocks names it by the full
# hierarchy through adc_pll:u_pll. Paths within each group are still timed.
set_clock_groups -asynchronous \
    -group [get_clocks {MAX10_CLK1_50}] \
    -group [get_clocks {ADC_CLK_10 *u_pll*}]

# Buttons and switches are asynchronous. Cut only the paths from the pins;
# the paths between the two synchronizer stages still use the 50 MHz clock.
set_false_path -from [get_ports {KEY[*] SW[*]}]

# The LEDs and HEX displays have no capture clock. The LCD latches on E,
# with setup and hold provided by 50 us steps. D2..D7 drive the LCD and D8
# drives the transmit LED, which changes at most once per bit time.
set_false_path -to [get_ports {LEDR[*] HEX*}]
set_false_path -to [get_ports {ARDUINO_IO[2] ARDUINO_IO[3] ARDUINO_IO[4] ARDUINO_IO[5] ARDUINO_IO[6] ARDUINO_IO[7] ARDUINO_IO[8]}]
