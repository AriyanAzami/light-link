// =============================================================================
// uart_rx.v  -  Light Link receiver (16x oversampling FSM)
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Receives frames from the thresholded light signal, 16 samples per bit.
//   Outputs a one-clock rx_valid pulse with the byte and two error flags:
//     parity_err = data + parity bit had an odd number of 1s (a bit flipped)
//     frame_err  = the stop bit was 0 (lost timing, or the beam was blocked)
//
// HOW IT WORKS
//   There is no clock wire between transmitter and receiver, so the receiver
//   finds the timing itself. It looks at the line 16 times per bit. When the
//   line falls from 1 to 0, that is the start of the start bit, and a counter c
//   restarts so that c = 0..15 spans exactly one bit. We sample at c = 7, 8, 9,
//   the middle of the bit where the light has settled, and take the majority
//   of the three, so one noisy sample can't flip the bit. The FSM walks
//   START -> 8 x DATA -> PARITY -> STOP, then checks parity and the stop bit.
//
//   Frame sync ("hunt" mode): after reset or a damaged frame, look for a
//   1 -> 0 edge after a long run of 1s (HUNT_TICKS = 2.25 bit times). The
//   stop bit plus 2 idle bits normally give us 3 bits of 1. With typical text
//   or PRBS traffic this usually gets us back in step within a few frames.
//   The gap isn't unique: 0xFF has eight 1s in the data alone, so a receiver
//   joining mid-frame can mistake the next falling edge for a start bit.
//   Reliable framing would need a distinct framing preamble or line coding.
//
//   State diagram:
//     IDLE --(1->0 edge, armed)--> START --(vote = 0)--> DATA x8 --> PAR --> STOP --> IDLE
//     START --(vote = 1: just a glitch)--> IDLE
//
//   decide/decided_bit go to the threshold module so it can track light levels;
//   while idle, a decide strobe is also sent every 16 ticks.
//
// LOGIC TYPES
//   Combinational: majority vote, parity check (XOR tree).
//   Sequential   : FSM state, tick counter c, bit counter nb, data shift register,
//                  hunt/armed flags, idle counter.
// =============================================================================

module uart_rx #(
    parameter HUNT_TICKS = 36       // 2.25 bit times of continuous 1
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick16,        // 16 pulses per bit
    input  wire       rx_bit,        // clean light bit from threshold (1 = light)
    output reg        rx_valid,      // one-clock pulse: a frame just ended
    output reg  [7:0] rx_byte,
    output reg        parity_err,
    output reg        frame_err,
    output reg        decide,        // strobe: a bit value was just decided
    output reg        decided_bit
);
    localparam S_IDLE  = 3'd0,       // waiting for a start bit
               S_START = 3'd1,       // checking the start bit really is 0
               S_DATA  = 3'd2,       // 8 data bits, LSB first
               S_PAR   = 3'd3,       // parity bit
               S_STOP  = 3'd4;       // stop bit, then report the byte

    reg [2:0] st;
    reg [3:0] c;          // position inside the current bit, 0..15
    reg [2:0] nb;         // data bit number, 0..7
    reg       a, b;       // samples taken at c = 7 and c = 8
    reg [7:0] d;          // data shift register
    reg       p;          // received parity bit
    reg       armed;      // line has been seen at 1 since the last frame
    reg       hunt;       // 1 = not in step yet: wait for a long idle gap
    reg [5:0] idle_cnt;   // ticks the line has been 1 (saturates)

    // third sample is rx_bit itself at c = 9
    wire vote = (a & b) | (a & rx_bit) | (b & rx_bit);   // majority of 3

    always @(posedge clk) begin
        rx_valid <= 1'b0;
        decide   <= 1'b0;
        if (rst) begin
            st <= S_IDLE; c <= 0; nb <= 0; armed <= 1'b0; hunt <= 1'b1; idle_cnt <= 0;
            parity_err <= 1'b0; frame_err <= 1'b0;
        end else if (tick16) begin
            if (st == S_IDLE) begin
                c <= c + 1'b1;
                if (c == 4'd15) begin                 // idle strobe for level tracking
                    decide      <= 1'b1;
                    decided_bit <= rx_bit;
                end
                if (rx_bit) begin                     // line is idle (1)
                    if (idle_cnt != 6'h3F) idle_cnt <= idle_cnt + 1'b1;
                    if (!hunt || idle_cnt >= HUNT_TICKS) armed <= 1'b1;
                end else if (armed) begin             // real 1 -> 0 edge: start bit begins
                    hunt  <= 1'b0;
                    idle_cnt <= 0;
                    st    <= S_START;
                    c     <= 4'd1;                    // this tick counts as sample 0
                    armed <= 1'b0;
                end else idle_cnt <= 0;               // a 0 that is not a start bit
            end else begin
                c <= c + 1'b1;                        // wraps 15 -> 0 = next bit
                if (c == 4'd7) a <= rx_bit;
                if (c == 4'd8) b <= rx_bit;
                if (c == 4'd9) begin                  // decide this bit
                    decide      <= 1'b1;
                    decided_bit <= vote;
                    case (st)
                    S_START: if (vote) st <= S_IDLE;  // it was a glitch, not a start bit
                             else begin st <= S_DATA; nb <= 0; end
                    S_DATA: begin
                        d  <= {vote, d[7:1]};         // LSB arrives first
                        nb <= nb + 1'b1;
                        if (nb == 3'd7) st <= S_PAR;
                    end
                    S_PAR: begin
                        p  <= vote;
                        st <= S_STOP;
                    end
                    S_STOP: begin
                        rx_byte    <= d;
                        parity_err <= ^{d, p};        // even parity: total ones must be even
                        frame_err  <= ~vote;          // stop bit must be 1
                        if (~vote | ^{d, p}) hunt <= 1'b1;  // damaged: resync on the next gap
                        idle_cnt   <= 0;
                        rx_valid   <= 1'b1;
                        st         <= S_IDLE;         // back early, ready for the next start bit
                    end
                    default: st <= S_IDLE;
                    endcase
                end
            end
        end
    end
endmodule
