// =============================================================================
// tb_fifo.v  -  transmit FIFO
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Checks the empty and full flags, byte order and a simultaneous read/write.
//
// HOW IT WORKS
//   Fill all 16 entries, try one extra write, then drain and compare each word.
// =============================================================================
`timescale 1ns/1ps
module tb_fifo;
    reg clk = 0, rst = 1, wr = 0, rd = 0;
    reg  [8:0] din = 0;
    wire [8:0] dout;
    wire empty, full;
    integer i, errors = 0;

    tx_fifo dut (.clk(clk), .rst(rst), .wr(wr), .din(din), .rd(rd),
                 .dout(dout), .empty(empty), .full(full));
    always #5 clk = ~clk;

    initial begin
        @(posedge clk); @(posedge clk); rst <= 0;
        if (empty !== 1'b1) errors = errors + 1;

        // fill
        for (i = 0; i < 16; i = i + 1) begin
            @(posedge clk); wr <= 1; din <= i + 9'd100;
        end
        @(posedge clk); wr <= 1; din <= 9'h1FF;   // write while full: must be ignored
        @(posedge clk); wr <= 0;
        @(posedge clk);
        if (full !== 1'b1) begin errors = errors + 1; $display("not full after 16 writes"); end

        // drain and check order
        for (i = 0; i < 16; i = i + 1) begin
            if (dout !== i + 9'd100) begin errors = errors + 1; $display("read %0d got %0d", i, dout); end
            rd <= 1; @(posedge clk); rd <= 0; @(posedge clk);
        end
        if (empty !== 1'b1) begin errors = errors + 1; $display("not empty after drain"); end

        // simultaneous write and read
        wr <= 1; din <= 9'd7; @(posedge clk); wr <= 0; @(posedge clk);
        wr <= 1; rd <= 1; din <= 9'd8; @(posedge clk); wr <= 0; rd <= 0; @(posedge clk);
        if (dout !== 9'd8 || empty !== 1'b0) begin errors = errors + 1; $display("same-cycle rd/wr failed"); end

        if (errors != 0) begin $display("tb_fifo FAIL: %0d errors", errors); $finish; end
        $display("tb_fifo PASS");
        $finish;
    end
endmodule
