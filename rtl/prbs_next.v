// =============================================================================
// prbs_next.v  -  Light Link PRBS-7 next-byte logic
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Combinational. PRBS-7 (x^7 + x^6 + 1): every bit is the XOR of the bits
//   6 and 7 places before it. A byte holds 8 consecutive bits, b[0] earliest
//   (the order UART sends them), so the next byte depends only on this one.
//   The byte sequence repeats every 127 bytes. Never feed it a byte whose
//   bits [7:1] are all zero (the sequence would get stuck at zero).
//
// HOW IT WORKS
//   This is a linear-feedback shift register (LFSR) with polynomial
//   x^7 + x^6 + 1, but stepped 8 bits at a time instead of 1, so we get a whole
//   new byte per clock. The 8 XOR equations come from applying the one-bit rule
//   8 times. The transmitter uses it to make test data, and the BER checker
//   uses the same block to predict what the next byte should be.
//
// LOGIC TYPES
//   Combinational only (XOR gates).
// =============================================================================

module prbs_next (
    input  wire [7:0] b,
    output wire [7:0] n
);
    assign n = { b[3] ^ b[1],          // n[7]
                 b[7] ^ b[2] ^ b[1],   // n[6]
                 b[7] ^ b[6],          // n[5]
                 b[6] ^ b[5],          // n[4]
                 b[5] ^ b[4],          // n[3]
                 b[4] ^ b[3],          // n[2]
                 b[3] ^ b[2],          // n[1]
                 b[2] ^ b[1] };        // n[0]
endmodule
