// =============================================================================
// debounce.v  -  Light Link push-button cleaner
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Synchronizes an active-low push button, waits for it to be stable for
//   MS milliseconds, and outputs a one-clock pulse on each new press.
//
// HOW IT WORKS
//   A mechanical button bounces: one press looks like many fast presses, and
//   it changes at a random time relative to our clock. Two flip-flops in a row
//   (the synchronizer) give the signal time to settle so we never sample a
//   half-way voltage (metastability). Then a counter checks that the new value
//   stays the same for 10 ms before we believe it. On an accepted press we
//   output a pulse that is exactly one clock long, so one press = one byte.
//
// LOGIC TYPES
//   Sequential: 2-flip-flop synchronizer, stability counter, stable-state register.
// =============================================================================

module debounce #(
    parameter CLK_HZ = 50_000_000,
    parameter MS     = 10
) (
    input  wire clk,
    input  wire rst,
    input  wire key_n,     // raw button, 0 = pressed
    output wire pressed,   // debounced level, 1 = pressed
    output reg  press      // one-clock pulse when a press is accepted
);
    localparam integer N = (CLK_HZ / 1000) * MS;   // clock cycles of stability needed (500,000)

    reg s0, s1;            // synchronizer (guards against metastability)
    reg stable;            // the value we currently believe
    reg [31:0] cnt;        // how long the input has disagreed with "stable"

    assign pressed = stable;

    always @(posedge clk) begin
        s0    <= ~key_n;                      // invert: 1 = pressed from here on
        s1    <= s0;
        press <= 1'b0;                        // pulse is 0 unless set below
        if (rst) begin
            cnt    <= 0;
            stable <= 1'b0;
        end else if (s1 == stable) begin
            cnt <= 0;                         // no change: keep waiting
        end else if (cnt == N - 1) begin
            stable <= s1;                     // input held long enough: accept it
            cnt    <= 0;
            if (s1) press <= 1'b1;            // rising edge of "pressed"
        end else begin
            cnt <= cnt + 1;
        end
    end
endmodule
