// =============================================================================
// ber_check.v  -  Light Link bit-error-rate checker
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Bit-error-rate checker for the PRBS-7 stream (mode 10).
//     bits (B on the LCD) = bits checked so far
//     errs (E on the LCD) = bits that arrived wrong;  error rate = E / B
//
// HOW IT WORKS
//   In BER mode the transmitter sends a pseudo-random sequence. Each byte of
//   that sequence can be computed from the byte before it. So when a byte
//   arrives we already know what it should be: prbs_next of the previous
//   byte. We XOR the two; every 1 in the result is a wrong bit, and an adder
//   tree counts them (a popcount). Because the prediction comes from what we
//   received, the checker never needs to know where the transmitter started
//   and it gets back in step by itself after an error.
//   A byte is only scored if the byte before it arrived clean, because a bad
//   byte also spoils the next prediction. A framing error counts as 8 bit errors.
//
// LOGIC TYPES
//   Combinational: prediction (prbs_next), XOR with the received byte,
//                  popcount (adder tree).
//   Sequential   : previous-byte register, "previous OK" flag, error and bit counters.
// =============================================================================

module ber_check (
    input  wire        clk,
    input  wire        rst,
    input  wire        enable,        // 1 in BER mode; counters clear when 0
    input  wire        rx_valid,
    input  wire [7:0]  rx_byte,
    input  wire        parity_err,
    input  wire        frame_err,
    output reg  [19:0] bits,          // bits scored
    output reg  [19:0] errs           // bit errors found
);
    reg [7:0] prev;                   // last byte received
    reg       prev_ok;                // 1 = prev is trustworthy for a prediction

    wire [7:0] expected;
    prbs_next u_pred (.b(prev), .n(expected));

    wire [7:0] diff = rx_byte ^ expected;            // 1 wherever a bit is wrong
    wire [3:0] pc   = diff[0] + diff[1] + diff[2] + diff[3]
                    + diff[4] + diff[5] + diff[6] + diff[7];   // how many are wrong

    always @(posedge clk) begin
        if (rst || !enable) begin
            prev_ok <= 1'b0;
            bits    <= 0;
            errs    <= 0;
            prev    <= 8'h00;
        end else if (rx_valid) begin
            if (frame_err) begin                                  // whole byte lost
                if (prev_ok) begin bits <= bits + 20'd8; errs <= errs + 20'd8; end
                prev_ok <= 1'b0;
            end else begin
                if (prev_ok) begin bits <= bits + 20'd8; errs <= errs + pc; end
                prev    <= rx_byte;
                prev_ok <= ~parity_err;                           // only a clean byte predicts well
            end
        end
    end
endmodule
