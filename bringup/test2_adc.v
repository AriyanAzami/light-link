// test2_adc.v - Bring-up test 2: the photoresistor and the on-chip ADC.
// HEX2..HEX0 show the A0 reading in hex (000 = 0 V, FFF = 5 V).
// LEDR9..LEDR5 are a light-level bar.
// The LED on D8 is ON when SW0 = 1, OFF when SW0 = 0.
// SW1 = 1 makes the LED blink twice a second instead (watch the reading follow).
// Pass: covering the photoresistor lowers the number; shining the LED raises it.
// Note the readings with the LED on and off: they set the threshold's scale.

module test2_adc (
    input  wire        MAX10_CLK1_50,
    input  wire        ADC_CLK_10,
    input  wire [1:0]  KEY,
    input  wire [9:0]  SW,
    output wire [9:0]  LEDR,
    output wire [7:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5,
    inout  wire [15:0] ARDUINO_IO
);
    wire clk = MAX10_CLK1_50;

    reg [7:0] por = 0;
    always @(posedge clk) if (por != 8'hFF) por <= por + 1'b1;
    wire rst_n = (por == 8'hFF) & KEY[1];

    wire [11:0] sample;
    wire        sample_valid;
    adc_reader u_adc (.clk50(clk), .clk10_in(ADC_CLK_10), .rst_n(rst_n),
                      .sample(sample), .sample_valid(sample_valid));

    // Slow the display down a little so the digits are readable (about 10 updates/s).
    reg [22:0] dcnt = 0;
    reg [11:0] shown = 0;
    reg        got_one = 0;
    always @(posedge clk) begin
        dcnt <= dcnt + 1'b1;
        if (sample_valid) got_one <= 1'b1;
        if (dcnt == 0) shown <= sample;
    end

    reg [23:0] bcnt = 0;
    reg        blink = 0;
    always @(posedge clk) begin
        if (bcnt == 24'd12_499_999) begin bcnt <= 0; blink <= ~blink; end
        else bcnt <= bcnt + 1'b1;
    end
    wire led = SW[1] ? blink : SW[0];

    hex7seg h0 (.x(shown[3:0]),  .seg(HEX0));
    hex7seg h1 (.x(shown[7:4]),  .seg(HEX1));
    hex7seg h2 (.x(shown[11:8]), .seg(HEX2));
    assign HEX3 = 8'hFF;
    assign HEX4 = 8'hFF;
    assign HEX5 = 8'hFF;

    assign LEDR[0] = led;
    assign LEDR[1] = got_one;          // lights once the ADC has returned a sample
    assign LEDR[4:2] = 3'b000;
    assign LEDR[5] = (shown >= 12'd683);
    assign LEDR[6] = (shown >= 12'd1365);
    assign LEDR[7] = (shown >= 12'd2048);
    assign LEDR[8] = (shown >= 12'd2730);
    assign LEDR[9] = (shown >= 12'd3413);

    assign ARDUINO_IO[7:0]  = 8'bzzzzzzzz;
    assign ARDUINO_IO[8]    = led;
    assign ARDUINO_IO[15:9] = 7'bzzzzzzz;
endmodule
