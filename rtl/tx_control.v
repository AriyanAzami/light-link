// =============================================================================
// tx_control.v  -  Light Link transmit controller (FSM)
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Decides WHAT goes into the transmit FIFO.
//     After reset : six 0x55 preamble bytes, so the receiver can calibrate.
//     mode 00     : KEY0 sends the character on the switches (SW[6:0]).
//     mode 01     : KEY0 sends the message stored in msg_rom.
//     mode 10     : KEY0 starts/stops a continuous PRBS-7 stream (BER test).
//     mode 11     : like 00, but the byte is marked to have one bit corrupted.
//   FIFO entries are {inject, byte}. Pushes are spaced at least one clock apart
//   so the FIFO's full flag is always up to date when we check it.
//
// HOW IT WORKS
//   A three-state machine. PRE sends the six 'U' characters (0x55 = 01010101,
//   alternating light and dark) after reset, then goes to IDLE. In IDLE it
//   waits for KEY0 and acts on the mode switches. MSG walks an address through
//   the message ROM, pushing one character per clock until the last one, then
//   returns to IDLE. In BER mode it pushes PRBS-7 bytes whenever the FIFO has
//   room; each next byte comes from the combinational prbs_next block.
//
//   State diagram:   PRE --(6 bytes pushed)--> IDLE --(KEY0, mode 01)--> MSG
//                    MSG --(last character pushed)--> IDLE
//
// LOGIC TYPES
//   Sequential   : state register, preamble counter, ROM address, PRBS register.
//   Combinational: msg_rom lookup, prbs_next, the can_push condition.
// =============================================================================

module tx_control (
    input  wire       clk,
    input  wire       rst,
    input  wire [1:0] mode,          // SW[9:8]
    input  wire [7:0] sw_char,       // {0, SW[6:0]}
    input  wire       send,          // one-clock pulse from KEY0
    input  wire       fifo_full,
    output reg        fifo_wr,       // one-clock write strobe to the FIFO
    output reg  [8:0] fifo_din,      // {inject flag, byte}
    output reg        ber_run        // 1 while the BER stream is running
);
    localparam S_PRE  = 2'd0,        // sending the 0x55 preamble
               S_IDLE = 2'd1,        // waiting for KEY0
               S_MSG  = 2'd2;        // pushing the message, one character per clock

    localparam [7:0] PRBS_SEED = 8'hFF;   // any non-zero start value works

    reg [1:0] st;
    reg [2:0] pre_cnt;               // preamble bytes pushed so far (0..5)
    reg [3:0] addr;                  // message ROM address
    reg [7:0] prbs;                  // next PRBS-7 byte to send

    wire [7:0] rom_ch;
    wire [3:0] rom_len;
    wire [7:0] prbs_n;

    msg_rom   u_rom  (.addr(addr), .ch(rom_ch), .len(rom_len));   // combinational ROM
    prbs_next u_prbs (.b(prbs), .n(prbs_n));                     // combinational next-byte

    // room in the FIFO, and we did not push on the previous clock
    wire can_push = !fifo_full && !fifo_wr;

    always @(posedge clk) begin
        fifo_wr <= 1'b0;                          // write strobe is a one-clock pulse
        if (rst) begin
            st      <= S_PRE;
            pre_cnt <= 0;
            addr    <= 0;
            prbs    <= PRBS_SEED;
            ber_run <= 1'b0;
        end else begin
            if (mode != 2'b10) ber_run <= 1'b0;   // leaving BER mode stops the stream

            case (st)
            S_PRE: if (can_push) begin            // six 'U' (0x55) for calibration
                fifo_wr  <= 1'b1;
                fifo_din <= {1'b0, 8'h55};
                if (pre_cnt == 3'd5) st <= S_IDLE;
                pre_cnt  <= pre_cnt + 1'b1;
            end

            S_IDLE: begin
                case (mode)
                2'b00, 2'b11: if (send && !fifo_full && !fifo_wr) begin   // one character
                    fifo_wr  <= 1'b1;
                    fifo_din <= {mode == 2'b11, sw_char};   // inject flag set in mode 11
                end
                2'b01: if (send) begin                       // start the message
                    addr <= 0;
                    st   <= S_MSG;
                end
                2'b10: begin                                 // BER test stream
                    if (send) ber_run <= ~ber_run;           // KEY0 toggles run/stop
                    if (ber_run && can_push) begin
                        fifo_wr  <= 1'b1;
                        fifo_din <= {1'b0, prbs};
                        prbs     <= prbs_n;                  // step the PRBS sequence
                    end
                end
                endcase
            end

            S_MSG: if (can_push) begin                       // one ROM character per push
                fifo_wr  <= 1'b1;
                fifo_din <= {1'b0, rom_ch};
                if (addr == rom_len - 1'b1) st <= S_IDLE;    // last character
                addr     <= addr + 1'b1;
            end

            default: st <= S_IDLE;                           // unused state code: recover
            endcase
        end
    end
endmodule
