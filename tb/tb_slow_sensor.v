// =============================================================================
// tb_slow_sensor.v  -  BER test through a slow photoresistor
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Checks that the receiver scores bits and, at the default speed and sensor
//   settings, scores no bit errors. The bad-byte count includes frames that
//   ber_check can't score because the previous byte wasn't clean.
//
// HOW IT WORKS
//   BAUD selects the bit rate. The light level rises faster than it falls:
//   the two time constants are KR and KF times 0.25 ms, respectively.
//   Example using a different speed:
//     iverilog -g2005 -s tb_slow_sensor -P tb_slow_sensor.BAUD=1 -o s tb/tb_slow_sensor.v \
//       rtl/tick_gen.v rtl/tx_control.v rtl/tx_fifo.v rtl/uart_tx.v rtl/msg_rom.v \
//       rtl/prbs_next.v rtl/threshold.v rtl/uart_rx.v rtl/ber_check.v
//     vvp -n s
// =============================================================================
`timescale 1ns/1ps
module tb_slow_sensor;
    localparam CLK_HZ = 100_000;
    parameter [2:0] BAUD = 3'd2;
    parameter integer KR = 40, KF = 160, SECS = 40;
    reg clk = 0, rst = 1, send = 0;
    always #5000 clk = ~clk;

    wire tick16, bit_tick, ms_tick;
    tick_gen #(.CLK_HZ(CLK_HZ)) u_t (.clk(clk), .rst(rst), .baud_sel(BAUD),
        .tick16(tick16), .bit_tick(bit_tick), .us50_tick(), .ms_tick(ms_tick));

    wire fwr, frd, fempty, ffull, tx_line;
    wire [8:0] fdin, fdout;
    wire ber_run;
    tx_control u_c (.clk(clk), .rst(rst), .mode(2'b10), .sw_char(8'h41), .send(send),
        .fifo_full(ffull), .fifo_wr(fwr), .fifo_din(fdin), .ber_run(ber_run));
    tx_fifo u_f (.clk(clk), .rst(rst), .wr(fwr), .din(fdin), .rd(frd),
        .dout(fdout), .empty(fempty), .full(ffull));
    uart_tx u_tx (.clk(clk), .rst(rst), .bit_tick(bit_tick), .fifo_empty(fempty),
        .fifo_dout(fdout), .fifo_rd(frd), .tx_line(tx_line), .busy(),
        .sent_valid(), .sent_byte());

    // Update the light level every 0.25 ms and sample it every 10 clocks.
    integer level = 600, q = 0, s = 0;
    reg [11:0] sample = 600;
    reg sample_valid = 0;
    always @(posedge clk) begin
        q <= (q == 24) ? 0 : q + 1;
        if (q == 24) level <= tx_line ? level + ((2800 - level) / KR)
                                     : level + ((600 - level) / KF);
        s <= (s == 9) ? 0 : s + 1;
        sample_valid <= (s == 9);
        if (s == 9) sample <= level + ((s ^ q) & 15);
    end

    wire rx_bit, cal, decide, dbit;
    wire [11:0] hi, lo;
    threshold u_th (.clk(clk), .rst(rst), .ms_tick(ms_tick), .sample(sample),
        .sample_valid(sample_valid), .decide(decide), .decided_bit(dbit),
        .rx_bit(rx_bit), .link_ok(), .calibrating(cal), .hi(hi), .lo(lo));

    wire rx_valid, perr, ferr;
    wire [7:0] rx_byte;
    uart_rx u_rx (.clk(clk), .rst(rst | cal), .tick16(tick16), .rx_bit(rx_bit),
        .rx_valid(rx_valid), .rx_byte(rx_byte), .parity_err(perr), .frame_err(ferr),
        .decide(decide), .decided_bit(dbit));
    wire [19:0] bits, errs;
    ber_check u_b (.clk(clk), .rst(rst), .enable(1'b1), .rx_valid(rx_valid & ber_run),
        .rx_byte(rx_byte), .parity_err(perr), .frame_err(ferr), .bits(bits), .errs(errs));

    integer nb = 0, nbad = 0;
    always @(posedge clk) if (rx_valid) begin
        nb = nb + 1;
        if (perr || ferr) nbad = nbad + 1;
    end

    initial begin
        repeat (5) @(posedge clk); rst <= 0;
        repeat (CLK_HZ * 4) @(posedge clk);   // preamble and calibration
        @(posedge clk) send <= 1;
        @(posedge clk) send <= 0;
        repeat (CLK_HZ * SECS) @(posedge clk);
        $display("baud_sel=%0d KR=%0d KF=%0d: bytes %0d, bad bytes %0d, bits %0d, bit errors %0d, hi=%0d lo=%0d",
                 BAUD, KR, KF, nb, nbad, bits, errs, hi, lo);
        if ((bits > 0) !== 1'b1)
            begin $display("tb_slow_sensor FAIL: no bits scored"); $finish; end
        if (BAUD == 3'd2 && KR == 40 && KF == 160 && errs !== 0)
            begin $display("tb_slow_sensor FAIL: expected zero bit errors"); $finish; end
        $display("tb_slow_sensor PASS");
        $finish;
    end
endmodule
