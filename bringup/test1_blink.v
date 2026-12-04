// test1_blink.v - Bring-up test 1: the LED on D8.
// D8 (and LEDR0) blink once per second. SW[9:0] are copied onto LEDR[9:1]
// as a sanity check that the pin assignments are right.
// Pass: the breadboard LED and LEDR0 blink together.

module test1_blink (
    input  wire        MAX10_CLK1_50,
    input  wire [1:0]  KEY,
    input  wire [9:0]  SW,
    output wire [9:0]  LEDR,
    output wire [7:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5,
    inout  wire [15:0] ARDUINO_IO
);
    reg [25:0] cnt = 0;
    reg        led = 0;
    always @(posedge MAX10_CLK1_50) begin
        if (cnt == 26'd24_999_999) begin cnt <= 0; led <= ~led; end   // toggle every 0.5 s
        else cnt <= cnt + 1'b1;
    end

    assign LEDR[0]   = led;
    assign LEDR[9:1] = SW[9:1];
    assign {HEX5, HEX4, HEX3, HEX2, HEX1, HEX0} = {48{1'b1}};      // all segments off
    assign ARDUINO_IO[7:0]  = 8'bzzzzzzzz;
    assign ARDUINO_IO[8]    = led;
    assign ARDUINO_IO[15:9] = 7'bzzzzzzz;
endmodule
