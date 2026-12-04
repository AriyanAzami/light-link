#!/bin/sh
# Runs every Light Link testbench with Icarus Verilog.
# Usage: ./run_sims.sh   (from the light_link folder)
set -e
RTL="rtl/debounce.v rtl/tick_gen.v rtl/msg_rom.v rtl/prbs_next.v rtl/tx_fifo.v \
     rtl/tx_control.v rtl/uart_tx.v rtl/threshold.v rtl/uart_rx.v rtl/ber_check.v \
     rtl/bin2bcd.v rtl/hex7seg.v rtl/lcd_buffer.v rtl/lcd_driver.v"
mkdir -p sim_out
for t in prbs fifo uart lcd link slow_sensor; do
    echo "== tb_$t =="
    iverilog -g2005 -o sim_out/tb_$t tb/tb_$t.v $RTL
    vvp -n sim_out/tb_$t | grep -v '\$finish'
done
