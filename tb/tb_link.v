// =============================================================================
// tb_link.v  -  the whole optical link in simulation
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Checks the message and zero bit errors at 20 bps. At 80 bps the light
//   sensor can't keep up, so we must still score bits and see errors.
//
// HOW IT WORKS
//   tx_control -> tx_fifo -> uart_tx -> photoresistor model -> threshold -> uart_rx -> ber_check
//   The ADC is replaced by a model of the photoresistor: a first-order lag
//   with a time constant of about 16 ms, sampled every 10 clocks.
//   CLK_HZ is 100 kHz here so seconds of link time simulate quickly.
// =============================================================================
`timescale 1ns/1ps
module tb_link;
    localparam CLK_HZ = 100_000;
    reg clk = 0, rst = 1;
    always #5000 clk = ~clk;             // 100 kHz

    reg  [1:0] mode = 2'b01;
    reg  [2:0] baud_sel = 3'd2;
    reg        send = 0;

    wire tick16, bit_tick, us50_tick, ms_tick;
    tick_gen #(.CLK_HZ(CLK_HZ)) u_t (.clk(clk), .rst(rst), .baud_sel(baud_sel),
        .tick16(tick16), .bit_tick(bit_tick), .us50_tick(us50_tick), .ms_tick(ms_tick));

    wire fwr, frd, fempty, ffull, ber_run;
    wire [8:0] fdin, fdout;
    tx_control u_c (.clk(clk), .rst(rst), .mode(mode), .sw_char(8'h41), .send(send),
        .fifo_full(ffull), .fifo_wr(fwr), .fifo_din(fdin), .ber_run(ber_run));
    tx_fifo u_f (.clk(clk), .rst(rst), .wr(fwr), .din(fdin), .rd(frd),
        .dout(fdout), .empty(fempty), .full(ffull));

    wire tx_line, busy, sent_valid;
    wire [7:0] sent_byte;
    uart_tx u_tx (.clk(clk), .rst(rst), .bit_tick(bit_tick), .fifo_empty(fempty),
        .fifo_dout(fdout), .fifo_rd(frd), .tx_line(tx_line), .busy(busy),
        .sent_valid(sent_valid), .sent_byte(sent_byte));

    // ---- photoresistor + ADC model ----
    // LED on -> 3000 counts, off -> 900 counts, plus a little ripple.
    // Moves 1/64 of the way to the target every 0.25 ms (tau of about 16 ms).
    integer level = 900;
    integer qcnt = 0, scnt = 0;
    reg  [11:0] sample = 12'd900;
    reg         sample_valid = 0;
    always @(posedge clk) begin
        qcnt <= (qcnt == 24) ? 0 : qcnt + 1;              // 25 clocks = 0.25 ms at 100 kHz
        if (qcnt == 24) level <= level + (((tx_line ? 3000 : 900) - level) / 64);
        scnt <= (scnt == 9) ? 0 : scnt + 1;
        sample_valid <= (scnt == 9);
        if (scnt == 9) sample <= level + ((scnt ^ qcnt) & 7);   // small ripple
    end

    wire rx_bit, link_ok, cal, decide, dbit;
    wire [11:0] hi, lo;
    threshold u_th (.clk(clk), .rst(rst), .ms_tick(ms_tick), .sample(sample),
        .sample_valid(sample_valid), .decide(decide), .decided_bit(dbit),
        .rx_bit(rx_bit), .link_ok(link_ok), .calibrating(cal), .hi(hi), .lo(lo));

    wire rx_valid, perr, ferr;
    wire [7:0] rx_byte;
    uart_rx u_rx (.clk(clk), .rst(rst | cal), .tick16(tick16), .rx_bit(rx_bit),
        .rx_valid(rx_valid), .rx_byte(rx_byte), .parity_err(perr), .frame_err(ferr),
        .decide(decide), .decided_bit(dbit));

    wire [19:0] bits, errs;
    ber_check u_b (.clk(clk), .rst(rst), .enable(mode == 2'b10), .rx_valid(rx_valid & ber_run),
        .rx_byte(rx_byte), .parity_err(perr), .frame_err(ferr), .bits(bits), .errs(errs));

    // ---- capture received text ----
    reg [8*32-1:0] text = 0;
    integer nrx = 0, nbad = 0;
    always @(posedge clk) if (rx_valid) begin
        nrx = nrx + 1;
        if (perr || ferr) nbad = nbad + 1;
        text = {text[8*31-1:0], rx_byte};
    end

    task press; begin @(posedge clk); send <= 1; @(posedge clk); send <= 0; end endtask
    task wait_ms(input integer ms); begin repeat (ms * (CLK_HZ / 1000)) @(posedge clk); end endtask

    integer fails = 0;
    integer b1, e1;
    initial begin
        repeat (5) @(posedge clk); rst <= 0;

        // preamble + calibration
        wait_ms(4000);
        $display("after calibration: hi=%0d lo=%0d link_ok=%b", hi, lo, link_ok);
        if (link_ok !== 1'b1) fails = fails + 1;

        // Test 1: message at 20 bps
        nrx = 0; nbad = 0; text = 0;
        press;
        wait_ms(14 * 13 * 50 + 1000);         // 13 bit times per character
        $display("message: received %0d bytes, %0d bad, text = \"%s\"", nrx, nbad, text[8*14-1:0]);
        if (nrx != 14 || nbad != 0 || text[8*14-1:0] !== "HELLO EECS3201") fails = fails + 1;

        // Test 2: BER at 20 bps
        mode = 2'b10; baud_sel = 3'd2;
        wait_ms(10);
        press;                                   // start the stream
        wait_ms(20000);
        $display("BER 20 bps: %0d bits scored, %0d bit errors", bits, errs);
        if ((bits >= 200) !== 1'b1 || errs !== 0) fails = fails + 1;   // about 13 data bits per second
        press;                                   // stop
        wait_ms(1500);

        // Test 3: BER at 80 bps (beyond the photoresistor's speed)
        mode = 2'b00; wait_ms(5); mode = 2'b10;  // leaving BER mode clears the counters
        baud_sel = 3'd7;
        wait_ms(10);
        press;
        wait_ms(10000);
        b1 = bits; e1 = errs;
        $display("BER 80 bps: %0d bits scored, %0d bit errors (errors expected here)", b1, e1);
        if ((b1 > 0 && e1 > 0) !== 1'b1) fails = fails + 1;

        if (fails != 0) begin $display("tb_link FAIL: %0d checks failed", fails); $finish; end
        $display("tb_link PASS");
        $finish;
    end
endmodule
