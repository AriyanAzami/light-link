// =============================================================================
// tick_gen.v  -  Light Link timing: one-clock enable pulses
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   All timing comes from the single 50 MHz clock. This module makes one-clock
//   "enable" pulses; nothing in the design is clocked by a divided clock.
//     tick16    : 16 times per bit (receiver oversampling)
//     bit_tick  : once per bit (every 16th tick16)
//     us50_tick : every 50 microseconds (LCD driver)
//     ms_tick   : every millisecond (calibration timer)
//   baud_sel: 0..7 = 5, 10, 20, 30, 40, 50, 60, 80 bps
//
// HOW IT WORKS
//   A set of counters. Each one counts clock cycles and, when it reaches
//   its limit, outputs a 1 for exactly one clock and starts again. Other blocks
//   do something only on a clock where their tick is 1. Using enables instead
//   of divided clocks keeps the design in ONE clock domain, so there is no
//   clock skew and Quartus can check all the timing.
//   Example at 10 bps: div = 50,000,000 / (16 x 10) = 312,500 clocks per tick16.
//
// LOGIC TYPES
//   Combinational: the baud lookup table (case statement -> divisor).
//   Sequential   : three counters and a 4-bit sub-counter.
// =============================================================================

module tick_gen #(
    parameter CLK_HZ = 50_000_000
) (
    input  wire       clk,
    input  wire       rst,
    input  wire [2:0] baud_sel,
    output reg        tick16,
    output reg        bit_tick,
    output reg        us50_tick,
    output reg        ms_tick
);
    // Combinational: baud lookup -> divisor = CLK_HZ / (16 * baud)
    // (the divisions are done by the compiler, so this is just a table of constants)
    reg [31:0] div;
    always @* begin
        case (baud_sel)
            3'd0: div = CLK_HZ / (16 * 5);
            3'd1: div = CLK_HZ / (16 * 10);
            3'd2: div = CLK_HZ / (16 * 20);
            3'd3: div = CLK_HZ / (16 * 30);
            3'd4: div = CLK_HZ / (16 * 40);
            3'd5: div = CLK_HZ / (16 * 50);
            3'd6: div = CLK_HZ / (16 * 60);
            default: div = CLK_HZ / (16 * 80);
        endcase
    end

    localparam integer US50_DIV = CLK_HZ / 20_000;   // 2,500 clocks = 50 us
    localparam integer MS_DIV   = CLK_HZ / 1_000;    // 50,000 clocks = 1 ms

    reg [31:0] c16, cus, cms;   // clock-cycle counters
    reg [3:0]  sub;             // counts tick16 pulses 0..15 inside one bit

    always @(posedge clk) begin
        // default: every tick is 0, so each one is high for a single clock only
        tick16    <= 1'b0;
        bit_tick  <= 1'b0;
        us50_tick <= 1'b0;
        ms_tick   <= 1'b0;
        if (rst) begin
            c16 <= 0; sub <= 0; cus <= 0; cms <= 0;
        end else begin
            // baud ticks
            // ">=" instead of "==" so that switching to a faster speed (smaller
            // div) while the counter is already past the new limit cannot stall it
            if (c16 >= div - 1) begin
                c16    <= 0;
                tick16 <= 1'b1;
                sub    <= sub + 1'b1;
                if (sub == 4'd15) bit_tick <= 1'b1;   // every 16th tick16
            end else begin
                c16 <= c16 + 1;
            end
            // 50 us ticks
            if (cus == US50_DIV - 1) begin cus <= 0; us50_tick <= 1'b1; end
            else cus <= cus + 1;
            // 1 ms ticks
            if (cms == MS_DIV - 1) begin cms <= 0; ms_tick <= 1'b1; end
            else cms <= cms + 1;
        end
    end
endmodule
