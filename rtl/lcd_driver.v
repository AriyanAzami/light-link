// =============================================================================
// lcd_driver.v  -  Light Link LCD1602 controller (FSM)
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   HD44780 (LCD1602) controller, 4-bit mode, write-only (RW tied to GND).
//   Everything advances on us50_tick, so one step = 50 us.
//   Each nibble takes three steps: put RS and data out, raise E, lower E.
//   A byte is the high nibble then the low nibble, followed by a wait.
//
//     1. Wait 50 ms after power-up.
//     2. Nibbles 0x3 (wait 5 ms), 0x3 (200 us), 0x3 (200 us), 0x2 (200 us): 4-bit mode.
//     3. Commands 0x28 (2 lines, 5x8), 0x0C (display on), 0x01 (clear, wait 2 ms), 0x06.
//     4. Forever: 0x80, 16 characters of line 1, 0xC0, 16 characters of line 2.
//
// HOW IT WORKS
//   The LCD has its own controller chip (HD44780) that we talk to over 4 data
//   wires. RS says command (0) or character (1); a pulse on E tells the LCD to
//   read the wires. Our FSM first runs the start-up sequence from the datasheet,
//   then loops forever: 'go to line 1', 16 characters, 'go to line 2', 16
//   characters. It asks lcd_buffer for each character by index, so the screen
//   always shows the latest contents (the whole screen refreshes about 65 times
//   a second).
//
//   FSM: PWR (50 ms) -> LOAD (pick next byte) -> SETUP (RS, data) -> EHI (E=1)
//        -> ELO (E=0; back to SETUP for the low nibble) -> WAIT -> LOAD ...
//
// LOGIC TYPES
//   Sequential   : FSM state, wait counter, init step, refresh step, current byte.
//   Combinational: refresh step -> character index, nibble select.
// =============================================================================

module lcd_driver (
    input  wire       clk,
    input  wire       rst,
    input  wire       us50_tick,
    input  wire [7:0] ch,          // character at idx, from lcd_buffer
    output wire [4:0] idx,
    output reg        lcd_rs,
    output reg        lcd_e,
    output reg  [3:0] lcd_d        // to LCD pins D7..D4 (lcd_d[0] = D4)
);
    localparam S_PWR   = 3'd0,
               S_LOAD  = 3'd1,
               S_SETUP = 3'd2,
               S_EHI   = 3'd3,
               S_ELO   = 3'd4,
               S_WAIT  = 3'd5;

    reg [2:0]  st;
    reg [10:0] wcnt;
    reg [3:0]  ii;          // init step 0..7
    reg        init_done;
    reg [5:0]  r;           // refresh step 0..33
    reg [7:0]  cur;         // byte (or nibble in cur[3:0]) being sent
    reg        cur_rs;
    reg        cur_nib;     // 1 = send only cur[3:0]
    reg [6:0]  cur_wait;    // steps to wait afterwards
    reg        low;         // 1 = now sending the low nibble

    // refresh step -> character index: r = 1..16 -> 0..15, r = 18..33 -> 16..31
    assign idx = (r <= 6'd16) ? (r[4:0] - 5'd1) : (r[4:0] - 5'd2);

    always @(posedge clk) begin
        if (rst) begin
            st <= S_PWR; wcnt <= 0; ii <= 0; init_done <= 1'b0; r <= 0;
            lcd_e <= 1'b0; lcd_rs <= 1'b0; lcd_d <= 4'h0; low <= 1'b0;
        end else if (us50_tick) begin
            case (st)
            S_PWR: if (wcnt == 11'd1000) begin wcnt <= 0; st <= S_LOAD; end
                   else wcnt <= wcnt + 1'b1;

            S_LOAD: begin
                if (!init_done) begin
                    cur_rs <= 1'b0;
                    case (ii)
                        4'd0: begin cur <= 8'h03; cur_nib <= 1'b1; cur_wait <= 7'd100; end
                        4'd1: begin cur <= 8'h03; cur_nib <= 1'b1; cur_wait <= 7'd4;   end
                        4'd2: begin cur <= 8'h03; cur_nib <= 1'b1; cur_wait <= 7'd4;   end
                        4'd3: begin cur <= 8'h02; cur_nib <= 1'b1; cur_wait <= 7'd4;   end
                        4'd4: begin cur <= 8'h28; cur_nib <= 1'b0; cur_wait <= 7'd1;   end
                        4'd5: begin cur <= 8'h0C; cur_nib <= 1'b0; cur_wait <= 7'd1;   end
                        4'd6: begin cur <= 8'h01; cur_nib <= 1'b0; cur_wait <= 7'd40;  end
                        default: begin cur <= 8'h06; cur_nib <= 1'b0; cur_wait <= 7'd1; end
                    endcase
                end else begin
                    cur_nib  <= 1'b0;
                    cur_wait <= 7'd1;
                    if (r == 6'd0)       begin cur <= 8'h80; cur_rs <= 1'b0; end  // line 1
                    else if (r == 6'd17) begin cur <= 8'hC0; cur_rs <= 1'b0; end  // line 2
                    else                 begin cur <= ch;    cur_rs <= 1'b1; end  // character
                end
                low <= 1'b0;
                st  <= S_SETUP;
            end

            S_SETUP: begin
                lcd_e  <= 1'b0;
                lcd_rs <= cur_rs;
                lcd_d  <= (cur_nib || low) ? cur[3:0] : cur[7:4];
                st     <= S_EHI;
            end

            S_EHI: begin lcd_e <= 1'b1; st <= S_ELO; end

            S_ELO: begin
                lcd_e <= 1'b0;
                if (!cur_nib && !low) begin low <= 1'b1; st <= S_SETUP; end
                else begin wcnt <= 0; st <= S_WAIT; end
            end

            S_WAIT: if (wcnt >= cur_wait) begin
                        if (!init_done) begin
                            if (ii == 4'd7) init_done <= 1'b1;
                            ii <= ii + 1'b1;
                        end else begin
                            r <= (r == 6'd33) ? 6'd0 : r + 1'b1;
                        end
                        st <= S_LOAD;
                    end else wcnt <= wcnt + 1'b1;

            default: st <= S_PWR;
            endcase
        end
    end
endmodule
