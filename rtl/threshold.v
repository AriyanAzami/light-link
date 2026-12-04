// =============================================================================
// threshold.v  -  Light Link adaptive threshold (ADC reading -> clean bit)
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Turns 12-bit light samples into a clean 1/0 bit.
//     CALIBRATE (first CAL_MS ms after reset, while the 0x55 preamble runs):
//         hi = brightest sample seen, lo = darkest sample seen.
//     TRACK (afterwards): each time uart_rx decides a bit, move the matching
//         level 1/8 of the way toward the current sample. This follows slow
//         changes in room light.
//     DECIDE (every clock): threshold = (hi + lo) / 2 with hysteresis
//         H = (hi - lo) / 8, so a slow edge cannot make the bit chatter.
//     LINK OK = hi - lo > MIN_SWING. Without enough swing the output is held at 1
//         (idle) so noise cannot start a fake frame.
//
// HOW IT WORKS
//   Every room has different light, so a fixed cut-off would not work. After
//   reset we watch the preamble for 1.5 s and remember the brightest reading
//   (LED on) and the darkest (LED off). The cut-off is halfway between them.
//   To call a 1 the reading must be clearly above the cut-off (by 1/8 of the
//   gap), and to call a 0 clearly below it; in between we keep the old value.
//   That band is hysteresis, the same idea as a Schmitt trigger. Dividing by 2
//   and by 8 are just right shifts, so no divider hardware is needed.
//   Example: hi = 3000, lo = 1000 -> cut-off 2000, gap 2000, hysteresis 250:
//   above 2250 = 1, below 1750 = 0, in between = no change.
//
// LOGIC TYPES
//   Combinational: adder, subtractor, shifts, comparators (threshold, hysteresis,
//                  link OK, tracking step).
//   Sequential   : hi and lo registers, calibration timer, output bit register.
// =============================================================================

module threshold #(
    parameter CAL_MS    = 1500,
    parameter MIN_SWING = 200          // ADC counts, about 0.25 V at the pin
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        ms_tick,
    input  wire [11:0] sample,         // newest ADC reading
    input  wire        sample_valid,
    input  wire        decide,         // strobe from uart_rx
    input  wire        decided_bit,    // the bit uart_rx just decided
    output reg         rx_bit,         // clean bit, 1 = light
    output wire        link_ok,
    output wire        calibrating,
    output reg  [11:0] hi,             // learned "LED on" level
    output reg  [11:0] lo              // learned "LED off" level
);
    reg [15:0] cal_cnt;                // milliseconds since reset
    assign calibrating = (cal_cnt < CAL_MS);

    // ---- combinational: levels, threshold, hysteresis ----
    // 13 bits so hi + lo (up to 8190) cannot overflow
    wire [12:0] sum   = {1'b0, hi} + {1'b0, lo};
    wire [12:0] thr   = sum >> 1;                         // (hi + lo) / 2
    wire [12:0] gap   = {1'b0, hi} - {1'b0, lo};        // only used when hi > lo
    wire [12:0] hyst  = gap >> 3;                         // gap / 8
    wire [12:0] s13   = {1'b0, sample};

    assign link_ok = (hi > lo) && (gap > MIN_SWING);

    // tracking step: level + (sample - level) / 8, in signed arithmetic
    // (sample - level can be negative, so >>> keeps the sign)
    wire signed [13:0] dh   = $signed({2'b00, sample}) - $signed({2'b00, hi});
    wire signed [13:0] dl   = $signed({2'b00, sample}) - $signed({2'b00, lo});
    wire signed [13:0] hi_n = $signed({2'b00, hi}) + (dh >>> 3);
    wire signed [13:0] lo_n = $signed({2'b00, lo}) + (dl >>> 3);

    always @(posedge clk) begin
        if (rst) begin
            cal_cnt <= 0;
            hi      <= 12'd0;          // start "inside out" so the first samples
            lo      <= 12'd4095;       // immediately become the new max and min
            rx_bit  <= 1'b1;
        end else begin
            if (ms_tick && calibrating) cal_cnt <= cal_cnt + 1'b1;

            // levels
            if (calibrating) begin
                if (sample_valid) begin
                    if (sample > hi) hi <= sample;   // running maximum
                    if (sample < lo) lo <= sample;   // running minimum
                end
            end else if (decide) begin
                if (decided_bit) hi <= hi_n[11:0];   // a 1 was seen: nudge the bright level
                else             lo <= lo_n[11:0];   // a 0 was seen: nudge the dark level
            end

            // decision with hysteresis
            if (calibrating || !link_ok)   rx_bit <= 1'b1;
            else if (s13 > thr + hyst)     rx_bit <= 1'b1;
            else if (s13 + hyst < thr)     rx_bit <= 1'b0;   // sample < thr - hyst, without underflow
            // otherwise hold the previous value
        end
    end
endmodule
