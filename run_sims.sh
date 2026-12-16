#!/bin/sh
# WHAT IT DOES
#   Runs every Light Link testbench with Icarus Verilog.
# HOW IT WORKS
#   Keep the compiler and simulator output together. Check their exit status
#   before reading the log, so a successful filter can't hide a failed run.
# Usage: ./run_sims.sh   (from the light_link folder)
set -e
RTL="rtl/debounce.v rtl/tick_gen.v rtl/msg_rom.v rtl/prbs_next.v rtl/tx_fifo.v \
     rtl/tx_control.v rtl/uart_tx.v rtl/threshold.v rtl/uart_rx.v rtl/ber_check.v \
     rtl/bin2bcd.v rtl/hex7seg.v rtl/lcd_buffer.v rtl/lcd_driver.v"
mkdir -p sim_out
set -- tb_prbs tb_fifo tb_uart tb_resync tb_lcd tb_link tb_slow_sensor
passed=0
for tb in "$@"; do
    echo "== $tb =="
    exe="sim_out/$tb"
    log="$exe.log"
    failure=
    if iverilog -g2005 -s "$tb" -o "$exe" "tb/$tb.v" $RTL >"$log" 2>&1; then
        vvp -n "$exe" >>"$log" 2>&1 || failure="simulation exited with status $?"
    else
        failure="compilation exited with status $?"
    fi
    cat "$log"

    if [ -n "$failure" ]; then
        echo "$tb FAIL: $failure"
    elif grep -q 'FAIL' "$log"; then
        echo "$tb FAIL: failure reported in $log"
    elif ! grep -Eq "^$tb PASS(:|[[:space:]]|$)" "$log"; then
        echo "$tb FAIL: missing PASS line"
    else
        passed=$((passed + 1))
    fi
done

echo "$passed/$# passed"
[ "$passed" -eq "$#" ]
