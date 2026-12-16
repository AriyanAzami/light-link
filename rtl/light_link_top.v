// =============================================================================
// light_link_top.v  -  Light Link: an optical serial link on the DE10-Lite
// EECS 3201 course project, Fall 2026
// Ariyan Azami & Arshia Azimlooyeshanejany, lab section 02
// -----------------------------------------------------------------------------
// WHAT THE PROJECT DOES
//   Text is sent through the air as light. The FPGA blinks an LED (Arduino D8)
//   one bit at a time; a photoresistor next to it is read by the MAX 10's
//   on-chip ADC (Arduino A0); our receiver turns the readings back into bytes,
//   checks them for errors and shows them on an LCD1602 and the HEX displays.
//   There is no microcontroller: every block below is our own Verilog, except
//   the ADC controller, which is Intel's Modular ADC IP.
//
// STRUCTURE
//   This is the top level. It only wires the blocks together, in the order a
//   byte travels:
//     tx_control -> tx_fifo -> uart_tx -> LED ~~light~~> photoresistor
//     -> adc_reader -> threshold -> uart_rx -> lcd_buffer/lcd_driver, HEX, LEDs
//   The few lines of logic here are the reset, the speed selection, the error
//   counter and the LED/HEX/LCD output mapping.
//
// ONE CLOCK
//   Everything runs on the 50 MHz board clock (MAX10_CLK1_50). Slower timing
//   (bit rate, LCD steps, milliseconds) comes from one-clock "enable" pulses
//   made by tick_gen, never from divided clocks. The only other clock is the
//   10 MHz PLL output that the ADC hardware needs.
//
// CONTROLS
//   SW[9:8] mode : 00 manual char, 01 message, 10 BER test, 11 manual + inject error
//   SW[6:0]      : character to send (manual modes, 7-bit ASCII)
//   SW7          : slow mode in non-BER modes (down = 10 bps, up = 5 bps)
//   SW[2:0]      : speed in BER mode (5,10,20,30,40,50,60,80 bps)
//   KEY0         : send / start-stop the BER stream
//   KEY1         : reset (counters clear, receiver recalibrates)
// DISPLAYS
//   LEDR0 TX bit, LEDR1 RX bit, LEDR2 link OK, LEDR3 parity error,
//   LEDR4 framing error, LEDR9..5 light-level bar
//   HEX5-4 last received byte (hex), HEX3-0 error count (decimal;
//   bit errors in BER mode)
//   LCD: "TX:" and "RX:" histories, or the BER statistics in mode 10
// ARDUINO HEADER
//   D2 = LCD RS, D3 = LCD E, D4..D7 = LCD D4..D7, D8 = LED, A0 = photoresistor
// =============================================================================

module light_link_top (
    input  wire        MAX10_CLK1_50,   // 50 MHz board clock: clocks the whole design
    input  wire        ADC_CLK_10,      // 10 MHz board clock: only feeds the ADC's PLL
    input  wire [1:0]  KEY,             // push buttons, active low (0 = pressed)
    input  wire [9:0]  SW,              // slide switches (1 = up)
    output wire [9:0]  LEDR,            // red LEDs (1 = on)
    output wire [7:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5,   // 7-segment, active low
    inout  wire [15:0] ARDUINO_IO       // Arduino header: LCD and LED
);
    parameter CLK_HZ = 50_000_000;

    wire clk = MAX10_CLK1_50;

    // ---------------- reset: power-on + KEY1 ----------------
    // por counts up 255 clocks after the FPGA is configured, holding the design
    // in reset until then. KEY1 passes through two flip-flops (a synchronizer
    // to reduce the risk of metastability reaching the logic) and is ORed in.
    // The reset itself is registered, so it reaches every block (and the ADC
    // IP's asynchronous reset input) glitch-free.
    reg [7:0] por = 8'd0;
    reg       k1a = 1'b0, k1b = 1'b0;
    reg       rst = 1'b1;              // synchronous, active-high reset for every block
    always @(posedge clk) begin
        k1a <= ~KEY[1];
        k1b <= k1a;
        if (por != 8'hFF) por <= por + 1'b1;
        rst <= (por != 8'hFF) | k1b;
    end

    // ---------------- slide switches ----------------
    // Like KEY1, the switches can change between clock edges. Give each bit
    // two flip-flops and use only the second stage for mode, speed and text.
    reg [9:0] sw_meta = 10'd0, sw_sync = 10'd0;
    always @(posedge clk) begin
        sw_meta <= SW;
        sw_sync <= sw_meta;
    end

    // ---------------- mode and timing ----------------
    wire [1:0] mode     = sw_sync[9:8];
    wire       ber_mode = (mode == 2'b10);
    // Speed: BER mode picks it with SW[2:0]. Other modes run at 10 bps, or at
    // 5 bps with SW7 up ("slow mode", for a slow or badly aimed sensor).
    // SW7 is free in those modes because characters only use SW[6:0] (ASCII).
    // (A 2-to-1 multiplexer: combinational.)
    wire [2:0] baud_sel = ber_mode ? sw_sync[2:0] : (sw_sync[7] ? 3'd0 : 3'd1);

    // tick16 = 16x the bit rate, bit_tick = once per bit,
    // us50_tick = every 50 us (LCD), ms_tick = every 1 ms (calibration timer)
    wire tick16, bit_tick, us50_tick, ms_tick;
    tick_gen #(.CLK_HZ(CLK_HZ)) u_ticks (
        .clk(clk), .rst(rst), .baud_sel(baud_sel),
        .tick16(tick16), .bit_tick(bit_tick), .us50_tick(us50_tick), .ms_tick(ms_tick));

    // KEY0 -> clean one-clock "send" pulse per press
    wire send;
    debounce #(.CLK_HZ(CLK_HZ)) u_key0 (
        .clk(clk), .rst(rst), .key_n(KEY[0]), .pressed(), .press(send));

    // ---------------- transmit chain ----------------
    // FIFO entries are 9 bits: {inject-error flag, byte}
    wire       fifo_wr, fifo_rd, fifo_empty, fifo_full;
    wire [8:0] fifo_din, fifo_dout;
    wire       ber_run;

    // decides WHAT to send (preamble, switch character, message, PRBS stream)
    tx_control u_txc (
        .clk(clk), .rst(rst), .mode(mode), .sw_char({1'b0, sw_sync[6:0]}), .send(send),
        .fifo_full(fifo_full), .fifo_wr(fifo_wr), .fifo_din(fifo_din), .ber_run(ber_run));

    // holds bytes until the (slow) transmitter is free
    tx_fifo u_fifo (
        .clk(clk), .rst(rst), .wr(fifo_wr), .din(fifo_din), .rd(fifo_rd),
        .dout(fifo_dout), .empty(fifo_empty), .full(fifo_full));

    // turns each byte into a frame and shifts it out to the LED, one bit per bit_tick
    wire       tx_line, tx_busy, sent_valid;
    wire [7:0] sent_byte;
    uart_tx u_tx (
        .clk(clk), .rst(rst), .bit_tick(bit_tick),
        .fifo_empty(fifo_empty), .fifo_dout(fifo_dout), .fifo_rd(fifo_rd),
        .tx_line(tx_line), .busy(tx_busy), .sent_valid(sent_valid), .sent_byte(sent_byte));

    // ---------------- receive chain ----------------
    // 12-bit light reading from A0 (0 = dark, 4095 = bright)
    wire [11:0] sample;
    wire        sample_valid;
    adc_reader u_adc (
        .clk50(clk), .clk10_in(ADC_CLK_10), .rst_n(~rst),
        .sample(sample), .sample_valid(sample_valid));

    // reading -> clean 1/0 (rx_bit); learns the bright and dark levels itself
    wire        rx_bit, link_ok, calibrating;
    wire        decide, decided_bit;
    wire [11:0] hi, lo;
    threshold u_thr (
        .clk(clk), .rst(rst), .ms_tick(ms_tick),
        .sample(sample), .sample_valid(sample_valid),
        .decide(decide), .decided_bit(decided_bit),
        .rx_bit(rx_bit), .link_ok(link_ok), .calibrating(calibrating), .hi(hi), .lo(lo));

    wire       rx_valid, parity_err, frame_err;
    wire [7:0] rx_byte;
    // The receiver is held in reset while the threshold calibrates. During
    // calibration rx_bit is forced to 1, and that forced 1 must not count as an
    // idle gap, or the receiver would start on a data bit and report one bad byte.
    uart_rx u_rx (
        .clk(clk), .rst(rst | calibrating), .tick16(tick16), .rx_bit(rx_bit),
        .rx_valid(rx_valid), .rx_byte(rx_byte), .parity_err(parity_err), .frame_err(frame_err),
        .decide(decide), .decided_bit(decided_bit));

    // ---------------- error counting ----------------
    // Counts bad bytes (parity or framing error) outside BER mode.
    // Saturates at FFFF instead of wrapping back to 0.
    reg [15:0] err_count;
    always @(posedge clk) begin
        if (rst) err_count <= 0;
        else if (rx_valid && !ber_mode && (parity_err || frame_err) && err_count != 16'hFFFF)
            err_count <= err_count + 1'b1;
    end

    // BER mode: counts bits checked (B) and bit errors (E) on the PRBS-7 stream.
    // Bytes are scored only while the stream runs, so the 0x55 preamble (sent
    // after a reset in BER mode) is never compared against the PRBS prediction.
    wire [19:0] ber_bits, ber_errs;
    ber_check u_ber (
        .clk(clk), .rst(rst), .enable(ber_mode),
        .rx_valid(rx_valid & ber_run), .rx_byte(rx_byte), .parity_err(parity_err), .frame_err(frame_err),
        .bits(ber_bits), .errs(ber_errs));

    // ---------------- 7-segment displays ----------------
    // HEX3-0: error count in decimal, capped at 9999 so it fits 4 digits.
    // binary -> BCD -> 7-segment, all combinational.
    wire [19:0] shown_raw = ber_mode ? ber_errs : {4'd0, err_count};
    wire [13:0] shown     = (shown_raw > 20'd9999) ? 14'd9999 : shown_raw[13:0];
    wire [15:0] shown_bcd;
    bin2bcd #(.W(14), .D(4)) u_bcd_hex (.bin(shown), .bcd(shown_bcd));

    hex7seg h0 (.x(shown_bcd[3:0]),   .seg(HEX0));
    hex7seg h1 (.x(shown_bcd[7:4]),   .seg(HEX1));
    hex7seg h2 (.x(shown_bcd[11:8]),  .seg(HEX2));
    hex7seg h3 (.x(shown_bcd[15:12]), .seg(HEX3));
    // HEX5-4: last received byte in hexadecimal (e.g. 41 for 'A')
    hex7seg h4 (.x(rx_byte[3:0]),     .seg(HEX4));
    hex7seg h5 (.x(rx_byte[7:4]),     .seg(HEX5));

    // ---------------- LEDs ----------------
    assign LEDR[0] = tx_line;      // what we transmit right now (same as the LED)
    assign LEDR[1] = rx_bit;       // what the receiver thinks it sees
    assign LEDR[2] = link_ok;      // enough difference between light and dark
    assign LEDR[3] = parity_err;   // last byte failed the parity check
    assign LEDR[4] = frame_err;    // last byte's stop bit was 0
    assign LEDR[5] = (sample >= 12'd683);    // light-level bar graph: 5 comparators,
    assign LEDR[6] = (sample >= 12'd1365);   // each step is 1/6 of the ADC range
    assign LEDR[7] = (sample >= 12'd2048);
    assign LEDR[8] = (sample >= 12'd2730);
    assign LEDR[9] = (sample >= 12'd3413);

    // ---------------- LCD ----------------
    // BER counters shown as 5 decimal digits, capped at 99999.
    wire [16:0] bits_sat = (ber_bits > 20'd99999) ? 17'd99999 : ber_bits[16:0];
    wire [16:0] errs_sat = (ber_errs > 20'd99999) ? 17'd99999 : ber_errs[16:0];
    wire [19:0] bits_bcd, errs_bcd;
    bin2bcd #(.W(17), .D(5)) u_bcd_bits (.bin(bits_sat), .bcd(bits_bcd));
    bin2bcd #(.W(17), .D(5)) u_bcd_errs (.bin(errs_sat), .bcd(errs_bcd));

    // lcd_buffer holds the 32 characters; lcd_driver asks for them one at a
    // time (idx) and sends them to the LCD with the HD44780 protocol.
    wire [4:0] lcd_idx;
    wire [7:0] lcd_ch;
    lcd_buffer u_lbuf (
        .clk(clk), .rst(rst),
        .tx_valid(sent_valid), .tx_byte(sent_byte),
        .rx_valid(rx_valid), .rx_byte(rx_byte), .rx_bad(parity_err | frame_err),
        .ber_mode(ber_mode), .ber_run(ber_run), .baud_sel(baud_sel),
        .bits_bcd(bits_bcd), .errs_bcd(errs_bcd),
        .idx(lcd_idx), .ch(lcd_ch));

    wire       lcd_rs, lcd_e;
    wire [3:0] lcd_d;
    lcd_driver u_ldrv (
        .clk(clk), .rst(rst), .us50_tick(us50_tick), .ch(lcd_ch), .idx(lcd_idx),
        .lcd_rs(lcd_rs), .lcd_e(lcd_e), .lcd_d(lcd_d));

    // ---------------- Arduino header ----------------
    // Unused pins are left floating (z) so they never fight anything plugged in.
    assign ARDUINO_IO[1:0]  = 2'bzz;
    assign ARDUINO_IO[2]    = lcd_rs;
    assign ARDUINO_IO[3]    = lcd_e;
    assign ARDUINO_IO[7:4]  = lcd_d;          // D4..D7
    assign ARDUINO_IO[8]    = tx_line;        // LED: 1 = on
    assign ARDUINO_IO[15:9] = 7'bzzzzzzz;
endmodule
