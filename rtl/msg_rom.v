// =============================================================================
// msg_rom.v  -  Light Link message ROM
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Combinational ROM holding the demo message "HELLO EECS3201".
//   To change the message: edit the characters below and set len.
//   len is 4 bits, so the message can be at most 15 characters.
//
// HOW IT WORKS
//   A read-only memory as a case statement: the address picks a character.
//   tx_control steps the address from 0 to len-1 and pushes each character.
//
// LOGIC TYPES
//   Combinational only (a lookup table).
// =============================================================================

module msg_rom (
    input  wire [3:0] addr,
    output reg  [7:0] ch,
    output wire [3:0] len
);
    assign len = 4'd14;          // "HELLO EECS3201" is 14 characters

    always @* begin
        case (addr)
            4'd0:  ch = "H";
            4'd1:  ch = "E";
            4'd2:  ch = "L";
            4'd3:  ch = "L";
            4'd4:  ch = "O";
            4'd5:  ch = " ";
            4'd6:  ch = "E";
            4'd7:  ch = "E";
            4'd8:  ch = "C";
            4'd9:  ch = "S";
            4'd10: ch = "3";
            4'd11: ch = "2";
            4'd12: ch = "0";
            4'd13: ch = "1";
            default: ch = " ";
        endcase
    end
endmodule
