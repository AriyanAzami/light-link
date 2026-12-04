// =============================================================================
// hex7seg.v  -  Light Link 7-segment decoder
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Combinational 4-bit to 7-segment decoder for the DE10-Lite (active-low).
//   seg[6:0] = g f e d c b a, seg[7] = decimal point (kept off).
//
// HOW IT WORKS
//   A truth table written as a case statement: each 4-bit value 0..F turns on
//   the segments that draw that symbol. The DE10-Lite segments are active-low,
//   so 0 = segment on.
//
// LOGIC TYPES
//   Combinational only.
// =============================================================================

module hex7seg (
    input  wire [3:0] x,
    output reg  [7:0] seg
);
    always @* begin
        case (x)
            4'h0: seg[6:0] = 7'b1000000;
            4'h1: seg[6:0] = 7'b1111001;
            4'h2: seg[6:0] = 7'b0100100;
            4'h3: seg[6:0] = 7'b0110000;
            4'h4: seg[6:0] = 7'b0011001;
            4'h5: seg[6:0] = 7'b0010010;
            4'h6: seg[6:0] = 7'b0000010;
            4'h7: seg[6:0] = 7'b1111000;
            4'h8: seg[6:0] = 7'b0000000;
            4'h9: seg[6:0] = 7'b0010000;
            4'hA: seg[6:0] = 7'b0001000;
            4'hB: seg[6:0] = 7'b0000011;
            4'hC: seg[6:0] = 7'b1000110;
            4'hD: seg[6:0] = 7'b0100001;
            4'hE: seg[6:0] = 7'b0000110;
            default: seg[6:0] = 7'b0001110;   // F
        endcase
        seg[7] = 1'b1;                        // decimal point off
    end
endmodule
