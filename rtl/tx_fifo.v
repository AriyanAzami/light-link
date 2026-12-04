// =============================================================================
// tx_fifo.v  -  Light Link transmit FIFO (16 entries)
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   16-entry first-in first-out buffer. Each entry is {inject_flag, byte}.
//   dout always shows the oldest entry ("show-ahead"); rd removes it.
//
// HOW IT WORKS
//   The controller can produce a byte every clock, but the transmitter needs
//   1.3 seconds per byte at 10 bps. The FIFO is a small memory used as a
//   queue: a write pointer says where the next byte goes, a read pointer says
//   which byte leaves next, and a counter tells us empty (0) or full (16).
//   The 4-bit pointers wrap from 15 back to 0 on their own, so the memory is
//   used as a ring.
//
// LOGIC TYPES
//   Sequential   : memory array, read/write pointers, count.
//   Combinational: empty/full flags, the output read multiplexer.
// =============================================================================

module tx_fifo #(
    parameter W = 9
) (
    input  wire         clk,
    input  wire         rst,
    input  wire         wr,       // write din this clock
    input  wire [W-1:0] din,
    input  wire         rd,       // remove the oldest entry this clock
    output wire [W-1:0] dout,     // oldest entry
    output wire         empty,
    output wire         full
);
    reg [W-1:0] mem [0:15];
    reg [3:0]   wp, rp;           // write pointer, read pointer
    reg [4:0]   count;            // 0..16 entries stored (5 bits so 16 fits)

    // writes to a full FIFO and reads from an empty FIFO are ignored
    wire do_wr = wr && !full;
    wire do_rd = rd && !empty;

    assign dout  = mem[rp];
    assign empty = (count == 5'd0);
    assign full  = (count == 5'd16);

    always @(posedge clk) begin
        if (do_wr) mem[wp] <= din;
        if (rst) begin
            wp <= 0; rp <= 0; count <= 0;
        end else begin
            if (do_wr) wp <= wp + 1'b1;     // 4-bit pointers wrap 15 -> 0 by themselves
            if (do_rd) rp <= rp + 1'b1;
            case ({do_wr, do_rd})
                2'b10:   count <= count + 1'b1;
                2'b01:   count <= count - 1'b1;
                default: count <= count;     // both or neither: no change
            endcase
        end
    end
endmodule
