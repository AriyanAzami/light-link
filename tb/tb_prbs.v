// =============================================================================
// tb_prbs.v  -  PRBS-7 generator
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Checks the predicted bytes and the 127-byte period.
//
// HOW IT WORKS
//   Compare prbs_next with a bit-by-bit LFSR, then count bytes until a repeat.
// =============================================================================
`timescale 1ns/1ps
module tb_prbs;
    reg  [7:0] b;
    wire [7:0] n;
    prbs_next dut (.b(b), .n(n));

    reg [0:2047] s;          // bit sequence
    integer i, k, errors, period;
    reg [7:0] first, x;

    initial begin
        errors = 0;
        for (i = 0; i < 7; i = i + 1) s[i] = 1'b1;
        for (i = 7; i < 2048; i = i + 1) s[i] = s[i-6] ^ s[i-7];

        // every byte window predicts the next one
        for (k = 0; k < 250; k = k + 1) begin
            for (i = 0; i < 8; i = i + 1) b[i] = s[8*k + i];
            #1;
            for (i = 0; i < 8; i = i + 1)
                if (n[i] !== s[8*k + 8 + i]) errors = errors + 1;
        end

        // period of the byte sequence (start after the seed byte)
        b = 8'hFF; #1; first = n; x = n; period = 0;
        for (k = 1; k <= 200 && period == 0; k = k + 1) begin
            b = x; #1; x = n;
            if (x == first) period = k;
        end

        if (errors != 0 || period != 127)
            begin $display("tb_prbs FAIL: %0d mismatches, period %0d", errors, period); $finish; end
        $display("tb_prbs PASS: prediction matches LFSR, period %0d", period);
        $finish;
    end
endmodule
