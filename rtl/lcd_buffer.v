// =============================================================================
// lcd_buffer.v  -  Light Link LCD screen contents
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   The LCD's 32 characters (2 lines x 16). lcd_driver reads one character at a
//   time through idx/ch; the rest of the design never waits on the LCD.
//   Normal modes:  line 1 = "TX:" + last 13 bytes sent
//                  line 2 = "RX:" + last 13 bytes received ('?' = bad byte)
//   BER mode:      line 1 = "BER 20bps RUN"  /  line 2 = "B:00000 E:00000"
//
// HOW IT WORKS
//   Two 13-character shift registers keep the history: when a byte is sent or
//   received, every character moves one place left and the new one enters on
//   the right, so the text scrolls. The output is a big multiplexer: given a
//   screen position (idx) it picks the right character - a fixed label like
//   "TX:", a history character, or a BCD digit turned into ASCII by adding '0'.
//   A byte that failed parity or framing is shown as '?', and a byte that is
//   not a printable character is shown as '.'.
//
// LOGIC TYPES
//   Sequential   : two 13-character scrolling histories.
//   Combinational: the read multiplexer that builds each character, the baud
//                  label lookup, printable/digit conversion.
// =============================================================================

module lcd_buffer (
    input  wire        clk,
    input  wire        rst,
    input  wire        tx_valid,
    input  wire [7:0]  tx_byte,
    input  wire        rx_valid,
    input  wire [7:0]  rx_byte,
    input  wire        rx_bad,
    input  wire        ber_mode,
    input  wire        ber_run,
    input  wire [2:0]  baud_sel,
    input  wire [19:0] bits_bcd,     // 5 BCD digits
    input  wire [19:0] errs_bcd,     // 5 BCD digits
    input  wire [4:0]  idx,          // 0..15 line 1, 16..31 line 2
    output reg  [7:0]  ch
);
    reg [7:0] txh [0:12];            // [0] = oldest (left), [12] = newest (right)
    reg [7:0] rxh [0:12];
    integer k;

    // printable ASCII is 0x20 (space) .. 0x7E (~); anything else shows as "."
    function [7:0] printable(input [7:0] c);
        printable = (c >= 8'h20 && c <= 8'h7E) ? c : ".";
    endfunction

    // BCD digit 0..9 -> ASCII '0'..'9'
    function [7:0] digit(input [3:0] v);
        digit = 8'h30 + v;           // '0' + v
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            for (k = 0; k < 13; k = k + 1) begin
                txh[k] <= " ";
                rxh[k] <= " ";
            end
        end else begin
            if (tx_valid) begin
                for (k = 0; k < 12; k = k + 1) txh[k] <= txh[k+1];
                txh[12] <= printable(tx_byte);
            end
            if (rx_valid) begin
                for (k = 0; k < 12; k = k + 1) rxh[k] <= rxh[k+1];
                rxh[12] <= rx_bad ? "?" : printable(rx_byte);
            end
        end
    end

    // baud as two ASCII characters
    reg [7:0] b1, b0;
    always @* begin
        case (baud_sel)
            3'd0: begin b1 = " "; b0 = "5"; end
            3'd1: begin b1 = "1"; b0 = "0"; end
            3'd2: begin b1 = "2"; b0 = "0"; end
            3'd3: begin b1 = "3"; b0 = "0"; end
            3'd4: begin b1 = "4"; b0 = "0"; end
            3'd5: begin b1 = "5"; b0 = "0"; end
            3'd6: begin b1 = "6"; b0 = "0"; end
            default: begin b1 = "8"; b0 = "0"; end
        endcase
    end

    wire       line = idx[4];
    wire [3:0] pos  = idx[3:0];

    always @* begin
        ch = " ";
        if (!ber_mode) begin
            case (pos)
                4'd0: ch = line ? "R" : "T";
                4'd1: ch = "X";
                4'd2: ch = ":";
                default: ch = line ? rxh[pos - 4'd3] : txh[pos - 4'd3];
            endcase
        end else if (!line) begin
            case (pos)                       // "BER 20bps RUN  "
                4'd0: ch = "B";  4'd1: ch = "E";  4'd2: ch = "R";
                4'd4: ch = b1;   4'd5: ch = b0;
                4'd6: ch = "b";  4'd7: ch = "p";  4'd8: ch = "s";
                4'd10: ch = ber_run ? "R" : "S";
                4'd11: ch = ber_run ? "U" : "T";
                4'd12: ch = ber_run ? "N" : "O";
                4'd13: ch = ber_run ? " " : "P";
                default: ch = " ";
            endcase
        end else begin
            case (pos)                       // "B:00000 E:00000 "
                4'd0: ch = "B";  4'd1: ch = ":";
                4'd2: ch = digit(bits_bcd[19:16]);
                4'd3: ch = digit(bits_bcd[15:12]);
                4'd4: ch = digit(bits_bcd[11:8]);
                4'd5: ch = digit(bits_bcd[7:4]);
                4'd6: ch = digit(bits_bcd[3:0]);
                4'd8: ch = "E";  4'd9: ch = ":";
                4'd10: ch = digit(errs_bcd[19:16]);
                4'd11: ch = digit(errs_bcd[15:12]);
                4'd12: ch = digit(errs_bcd[11:8]);
                4'd13: ch = digit(errs_bcd[7:4]);
                4'd14: ch = digit(errs_bcd[3:0]);
                default: ch = " ";
            endcase
        end
    end
endmodule
