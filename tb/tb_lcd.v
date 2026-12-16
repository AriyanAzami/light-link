// =============================================================================
// tb_lcd.v  -  LCD start-up sequence and first refresh
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Checks for nibbles 3,3,3,2; commands 28, 0C, 01, 06; then 80 and "TX:".
//
// HOW IT WORKS
//   Decode the nibbles on the falling edge of E, when the HD44780 latches them.
// =============================================================================
`timescale 1ns/1ps
module tb_lcd;
    localparam CLK_HZ = 1_000_000;
    reg clk = 0, rst = 1;
    always #500 clk = ~clk;

    wire tick16, bit_tick, us50_tick, ms_tick;
    tick_gen #(.CLK_HZ(CLK_HZ)) u_t (.clk(clk), .rst(rst), .baud_sel(3'd2),
        .tick16(tick16), .bit_tick(bit_tick), .us50_tick(us50_tick), .ms_tick(ms_tick));

    wire [4:0] idx;
    wire [7:0] ch;
    lcd_buffer u_b (.clk(clk), .rst(rst), .tx_valid(1'b0), .tx_byte(8'h0), .rx_valid(1'b0),
        .rx_byte(8'h0), .rx_bad(1'b0), .ber_mode(1'b0), .ber_run(1'b0), .baud_sel(3'd2),
        .bits_bcd(20'h0), .errs_bcd(20'h0), .idx(idx), .ch(ch));

    wire rs, e;
    wire [3:0] d;
    lcd_driver u_d (.clk(clk), .rst(rst), .us50_tick(us50_tick), .ch(ch), .idx(idx),
        .lcd_rs(rs), .lcd_e(e), .lcd_d(d));

    // record nibbles at the falling edge of E
    reg [4:0] log [0:63];   // {rs, nibble}
    integer n = 0;
    reg e_q = 0;
    time e_rise;
    integer short_e = 0;
    always @(posedge clk) begin
        e_q <= e;
        if (e && !e_q) e_rise = $time;
        if (!e && e_q) begin
            if ($time - e_rise < 450) short_e = short_e + 1;   // E must be high >= 450 ns
            if (n < 64) log[n] = {rs, d};
            n = n + 1;
        end
    end

    integer errors = 0;
    task expect_nib(input integer i, input [4:0] v);
        if (log[i] !== v) begin errors = errors + 1; $display("nibble %0d: got %h want %h", i, log[i], v); end
    endtask

    // The first characters normally arrive just after the 50 ms power-up
    // delay and initialization. Stop if the driver quits pulsing E.
    initial begin
        repeat (CLK_HZ / 10) @(posedge clk);   // 100 ms
        begin $display("tb_lcd FAIL: timeout after %0d of 20 nibbles", n); $finish; end
    end

    initial begin
        repeat (5) @(posedge clk); rst <= 0;
        wait (n >= 4 + 8 + 2 + 6);
        // 4 init nibbles
        expect_nib(0, 5'h03); expect_nib(1, 5'h03); expect_nib(2, 5'h03); expect_nib(3, 5'h02);
        // commands 28 0C 01 06
        expect_nib(4, 5'h02); expect_nib(5, 5'h08);
        expect_nib(6, 5'h00); expect_nib(7, 5'h0C);
        expect_nib(8, 5'h00); expect_nib(9, 5'h01);
        expect_nib(10, 5'h00); expect_nib(11, 5'h06);
        // set address 0x80, then 'T' (0x54) 'X' (0x58) ':' (0x3A) with RS = 1
        expect_nib(12, 5'h08); expect_nib(13, 5'h00);
        expect_nib(14, 5'h15); expect_nib(15, 5'h14);
        expect_nib(16, 5'h15); expect_nib(17, 5'h18);
        expect_nib(18, 5'h13); expect_nib(19, 5'h1A);
        if (short_e) errors = errors + 1;
        if (errors != 0) begin $display("tb_lcd FAIL: %0d errors", errors); $finish; end
        $display("tb_lcd PASS: init sequence and first characters correct");
        $finish;
    end
endmodule
