// =============================================================================
// uart_tx.v  -  Light Link transmitter (frame builder + shift register)
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Sends one frame per FIFO entry, one bit per bit_tick, least significant bit first:
//     start (0) | D0 .. D7 | even parity | stop (1) | 2 idle bits (1)
//   = 13 bit times per byte. The line idles at 1 (LED on).
//   Inject: parity is computed from the true byte, then bit 3 is flipped, so the
//   receiver must see a parity error.
//
// HOW IT WORKS
//   When the FIFO has a byte, we load an 11-bit shift register with the whole
//   frame at once: {stop, parity, data, start}. Bit 0 of the register drives
//   the LED. On every bit_tick we shift right by one, so the next bit moves
//   onto the LED, and a 1 comes in from the left. After the stop bit the 1s
//   that shifted in keep the LED on for 2 more bit times, then we are free for
//   the next byte. Parity is the XOR of all 8 data bits, so the number of 1s
//   in data + parity is always even.
//
// LOGIC TYPES
//   Combinational: parity XOR tree, error-injection XOR, output multiplexer.
//   Sequential   : 11-bit shift register, bit counter, busy flag.
// =============================================================================

module uart_tx (
    input  wire       clk,
    input  wire       rst,
    input  wire       bit_tick,
    input  wire       fifo_empty,
    input  wire [8:0] fifo_dout,     // {inject, byte}
    output reg        fifo_rd,       // one-clock pulse: entry taken
    output wire       tx_line,       // 1 = LED on
    output reg        busy,
    output reg        sent_valid,    // one-clock pulse when a frame starts
    output reg  [7:0] sent_byte      // the true byte (for the LCD TX line)
);
    wire [7:0] d      = fifo_dout[7:0];
    wire       inject = fifo_dout[8];
    wire       p      = ^d;                          // even parity (XOR of all 8 bits)
    wire [7:0] dtx    = inject ? (d ^ 8'h08) : d;    // corrupt bit 3 on purpose

    reg [10:0] sh;                   // the frame being sent; sh[0] is on the LED
    reg [3:0]  n;                    // bits shifted so far

    assign tx_line = busy ? sh[0] : 1'b1;            // idle = 1 = LED on

    always @(posedge clk) begin
        fifo_rd    <= 1'b0;
        sent_valid <= 1'b0;
        if (rst) begin
            busy <= 1'b0;
            sh   <= 11'h7FF;
            n    <= 0;
        end else if (bit_tick) begin
            if (!busy) begin
                if (!fifo_empty) begin                     // load a new frame
                    sh         <= {1'b1, p, dtx, 1'b0};   // stop, parity, data, start
                    n          <= 0;
                    busy       <= 1'b1;
                    fifo_rd    <= 1'b1;                    // take the byte out of the FIFO
                    sent_valid <= 1'b1;                    // tell the LCD what we sent
                    sent_byte  <= d;
                end
            end else begin
                sh <= {1'b1, sh[10:1]};                  // next bit onto sh[0]
                if (n == 4'd11) busy <= 1'b0;            // stop bit + 1 extra idle bit sent
                else            n    <= n + 1'b1;
            end
        end
    end
    // Between frames the line stays at 1 for 2 bit times after the stop bit
    // (13 bit times per frame in all). That 3-bit run of 1s is the gap the
    // receiver uses to get back in step after an error.
endmodule
