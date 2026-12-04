// =============================================================================
// bin2bcd.v  -  Light Link binary to BCD converter
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Combinational binary to BCD converter (double dabble / shift-and-add-3).
//   For each input bit, MSB first: add 3 to every BCD digit that is 5 or more,
//   then shift everything left by one and bring in the next bit.
//
// HOW IT WORKS
//   To show a count in decimal we need one 4-bit digit per decimal place. When
//   we shift left we multiply by 2; a digit of 5 or more would become 10 or
//   more and not fit in BCD, so we add 3 first: (5 + 3) x 2 = 16, which carries
//   exactly one into the next digit. The for-loops are unrolled by the compiler
//   into a fixed network of small adders and comparators, so this is purely
//   combinational - no clock.
//   Example: 13 (1101) -> digits 1 and 3.
//
// LOGIC TYPES
//   Combinational only (comparators, add-3 adders, shifts = wiring).
// =============================================================================

module bin2bcd #(
    parameter W = 14,     // input width
    parameter D = 4       // number of decimal digits out
) (
    input  wire [W-1:0]   bin,
    output reg  [4*D-1:0] bcd
);
    integer i, j;
    always @* begin
        bcd = 0;
        for (i = W - 1; i >= 0; i = i - 1) begin
            for (j = 0; j < D; j = j + 1)
                if (bcd[4*j +: 4] >= 4'd5)
                    bcd[4*j +: 4] = bcd[4*j +: 4] + 4'd3;
            bcd = {bcd[4*D-2:0], bin[i]};
        end
    end
endmodule
