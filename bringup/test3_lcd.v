// test3_lcd.v - Bring-up test 3: the LCD1602.
// Line 1 shows "HELLO EECS3201", line 2 shows "LIGHT LINK  TEST".
// Pass: both lines readable after turning the contrast pot.
// If you see a row of solid blocks and nothing else, the LCD has power but
// is not receiving commands: check the RS, E and D4..D7 wires.

module test3_lcd (
    input  wire        MAX10_CLK1_50,
    input  wire [1:0]  KEY,
    input  wire [9:0]  SW,
    output wire [9:0]  LEDR,
    output wire [7:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5,
    inout  wire [15:0] ARDUINO_IO
);
    wire clk = MAX10_CLK1_50;

    reg [7:0] por = 0;
    always @(posedge clk) if (por != 8'hFF) por <= por + 1'b1;
    wire rst = (por != 8'hFF) | ~KEY[1];

    wire tick16, bit_tick, us50_tick, ms_tick;
    tick_gen u_t (.clk(clk), .rst(rst), .baud_sel(3'd2), .tick16(tick16),
                  .bit_tick(bit_tick), .us50_tick(us50_tick), .ms_tick(ms_tick));

    wire [4:0] idx;
    reg  [7:0] ch;
    always @* begin
        case (idx)
            5'd0: ch = "H";  5'd1: ch = "E";  5'd2: ch = "L";  5'd3: ch = "L";
            5'd4: ch = "O";  5'd5: ch = " ";  5'd6: ch = "E";  5'd7: ch = "E";
            5'd8: ch = "C";  5'd9: ch = "S";  5'd10: ch = "3"; 5'd11: ch = "2";
            5'd12: ch = "0"; 5'd13: ch = "1";
            5'd16: ch = "L"; 5'd17: ch = "I"; 5'd18: ch = "G"; 5'd19: ch = "H";
            5'd20: ch = "T"; 5'd21: ch = " "; 5'd22: ch = "L"; 5'd23: ch = "I";
            5'd24: ch = "N"; 5'd25: ch = "K"; 5'd28: ch = "T"; 5'd29: ch = "E";
            5'd30: ch = "S"; 5'd31: ch = "T";
            default: ch = " ";
        endcase
    end

    wire rs, e;
    wire [3:0] d;
    lcd_driver u_lcd (.clk(clk), .rst(rst), .us50_tick(us50_tick), .ch(ch), .idx(idx),
                      .lcd_rs(rs), .lcd_e(e), .lcd_d(d));

    assign LEDR = {8'd0, e, rs};
    assign {HEX5, HEX4, HEX3, HEX2, HEX1, HEX0} = {48{1'b1}};
    assign ARDUINO_IO[1:0]  = 2'bzz;
    assign ARDUINO_IO[2]    = rs;
    assign ARDUINO_IO[3]    = e;
    assign ARDUINO_IO[7:4]  = d;
    assign ARDUINO_IO[8]    = 1'b0;
    assign ARDUINO_IO[15:9] = 7'bzzzzzzz;
endmodule
