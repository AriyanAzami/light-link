// =============================================================================
// tb_resync.v  -  receiver joining a stream and recovering after a bad stop bit
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Release reset partway through the first 'H' and check every byte from 'E'
//   on. Damage the stop bit of 'C' and require clean reception again within
//   two frames, through the end of a second copy of the message.
//
// HOW IT WORKS
//   Drive 16 samples per bit directly, one per clock. Check rx_valid against
//   the frame on the wire, so a dropped byte can't shift the expected text.
//   A low stop bit leaves just two idle bits, shorter than the hunt threshold.
//   The receiver may miss the next 'S' while it waits for a full gap.
// =============================================================================
`timescale 1ns/1ps
module tb_resync;
    localparam [8*14-1:0] TEXT = "HELLO EECS3201";
    localparam BAD = 8;                 // 'C' in the first copy (counting from 0)
    reg clk = 0, rst = 1, rx_bit = 1;
    always #5 clk = ~clk;

    wire rx_valid, perr, ferr;
    wire [7:0] rx_byte;
    uart_rx u_rx (.clk(clk), .rst(rst), .tick16(1'b1), .rx_bit(rx_bit),
        .rx_valid(rx_valid), .rx_byte(rx_byte), .parity_err(perr), .frame_err(ferr),
        .decide(), .decided_bit());

    integer i, j, received;
    reg [7:0] expected;
    reg [12:0] frame;

    always @(posedge clk) if (rx_valid) begin
        received = received + 1;
        if (rx_byte !== expected || perr !== 1'b0 || ferr !== (i == BAD))
            begin $display("tb_resync FAIL: frame %0d expected %h, got %h perr=%b ferr=%b",
                   i, expected, rx_byte, perr, ferr); $finish; end
    end

    initial begin
        @(negedge clk);
        for (i = 0; i < 28; i = i + 1) begin
            received = 0;
            expected = TEXT[8*(13 - i%14) +: 8];
            frame = {2'b11, (i != BAD), ^expected, expected, 1'b0};
            for (j = 0; j < 13; j = j + 1) begin
                if (i == 0 && j == 4) rst = 0;   // join during the data bits
                rx_bit = frame[j];
                repeat (16) @(negedge clk);
            end

            // Count at the end of each frame, never wait for a missing byte.
            if (received > 1 || (i == 0 && received != 0) ||
                (i != 0 && i != BAD + 1 && received != 1))
                begin $display("tb_resync FAIL: frame %0d had %0d rx_valid pulses", i, received); $finish; end
        end
        $display("tb_resync PASS: joined mid-frame, detected bad stop, recovered within two frames");
        $finish;
    end
endmodule
