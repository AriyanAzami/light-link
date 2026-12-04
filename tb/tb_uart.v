// tb_uart.v - uart_tx wired straight into uart_rx (no light, no threshold).
// Sends all 256 byte values, then one injected byte, and checks the results.
// CLK_HZ is lowered to 100 kHz and the fastest baud (80 bps) is used so the
// simulation runs quickly; the logic is identical.
`timescale 1ns/1ps
module tb_uart;
    localparam CLK_HZ = 100_000;
    reg clk = 0, rst = 1;
    always #5000 clk = ~clk;             // 100 kHz

    wire tick16, bit_tick, us50_tick, ms_tick;
    tick_gen #(.CLK_HZ(CLK_HZ)) u_t (.clk(clk), .rst(rst), .baud_sel(3'd7),
        .tick16(tick16), .bit_tick(bit_tick), .us50_tick(us50_tick), .ms_tick(ms_tick));

    reg        wr = 0;
    reg  [8:0] din = 0;
    wire [8:0] dout;
    wire empty, full, rd;
    tx_fifo u_f (.clk(clk), .rst(rst), .wr(wr), .din(din), .rd(rd),
                 .dout(dout), .empty(empty), .full(full));

    wire tx_line, busy, sent_valid;
    wire [7:0] sent_byte;
    uart_tx u_tx (.clk(clk), .rst(rst), .bit_tick(bit_tick), .fifo_empty(empty),
        .fifo_dout(dout), .fifo_rd(rd), .tx_line(tx_line), .busy(busy),
        .sent_valid(sent_valid), .sent_byte(sent_byte));

    wire rx_valid, perr, ferr, decide, dbit;
    wire [7:0] rx_byte;
    uart_rx u_rx (.clk(clk), .rst(rst), .tick16(tick16), .rx_bit(tx_line),
        .rx_valid(rx_valid), .rx_byte(rx_byte), .parity_err(perr), .frame_err(ferr),
        .decide(decide), .decided_bit(dbit));

    integer expect_next = 0, got = 0, errors = 0, injected_seen = 0;
    always @(posedge clk) if (rx_valid) begin
        if (got < 256) begin
            if (rx_byte !== expect_next[7:0] || perr || ferr) begin
                errors = errors + 1;
                $display("byte %0d: got %h perr=%b ferr=%b", expect_next, rx_byte, perr, ferr);
            end
            expect_next = expect_next + 1;
        end else begin
            if (perr && !ferr) injected_seen = 1;
        end
        got = got + 1;
    end

    task push(input [8:0] v);
        begin
            @(posedge clk); while (full) @(posedge clk);
            wr <= 1; din <= v; @(posedge clk); wr <= 0;
        end
    endtask

    integer i;
    initial begin
        repeat (5) @(posedge clk); rst <= 0;
        repeat (6000) @(posedge clk);       // idle line first: the receiver syncs on a long gap
        for (i = 0; i < 256; i = i + 1) push({1'b0, i[7:0]});
        push({1'b1, 8'h41});                 // injected 'A'
        wait (got == 257);
        repeat (100) @(posedge clk);
        if (errors == 0 && injected_seen) $display("tb_uart PASS: 256 bytes clean, injected error caught");
        else $display("tb_uart FAIL: %0d errors, injected_seen=%0d", errors, injected_seen);
        $finish;
    end
endmodule
