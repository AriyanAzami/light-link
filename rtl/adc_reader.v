// =============================================================================
// adc_reader.v  -  Light Link ADC interface
// EECS 3201 course project - Ariyan Azami & Arshia Azimlooyeshanejany
// -----------------------------------------------------------------------------
// WHAT IT DOES
//   Glue between the MAX 10 on-chip ADC and the rest of the design.
//   Requests channel 1 (= Arduino A0 on the DE10-Lite) continuously and keeps
//   the newest 12-bit result (0..4095 for 0..5 V at the A0 pin).
//
// HOW IT WORKS
//   The MAX 10 has a 12-bit ADC built into the chip. We control it with
//   Intel's Modular ADC IP (generated in Platform Designer as adc_ctrl), which
//   needs a 10 MHz clock from a PLL (adc_pll). We keep asking for channel 1
//   forever; each time a result comes back we store it in a register and give
//   a one-clock sample_valid pulse. The photoresistor and a 10 kOhm resistor
//   form a voltage divider on A0, so more light = higher voltage = bigger number.
//
//   IP used in this file:
//     adc_pll : ALTPLL, inclk0 = 10 MHz, c0 = 10 MHz, "locked" output enabled,
//               no "areset" input (see adc_pll.v).
//     adc_ctrl: Modular ADC core, "ADC control core only", ADC clock 10 MHz,
//               channel 1 enabled (generated files are in adc_ctrl/).
//
// LOGIC TYPES
//   Sequential: the sample register and the sample_valid pulse.
// =============================================================================

module adc_reader (
    input  wire        clk50,         // MAX10_CLK1_50 (ADC core clock must be >= 25 MHz)
    input  wire        clk10_in,      // ADC_CLK_10 board oscillator, feeds the PLL
    input  wire        rst_n,
    output reg  [11:0] sample,
    output reg         sample_valid   // one-clock pulse per new sample
);
    wire c0, locked;

    adc_pll u_pll (
        .inclk0 (clk10_in),
        .c0     (c0),
        .locked (locked)
    );

    wire        cmd_ready;
    wire        rsp_valid;
    wire [4:0]  rsp_channel;
    wire [11:0] rsp_data;
    wire        rsp_sop, rsp_eop;

    adc_ctrl u_adc (
        .clock_clk              (clk50),
        .reset_sink_reset_n     (rst_n),
        .adc_pll_clock_clk      (c0),
        .adc_pll_locked_export  (locked),
        .command_valid          (1'b1),     // always asking for a sample
        .command_channel        (5'd1),     // channel 1 = Arduino A0
        .command_startofpacket  (1'b1),
        .command_endofpacket    (1'b1),
        .command_ready          (cmd_ready),
        .response_valid         (rsp_valid),
        .response_channel       (rsp_channel),
        .response_data          (rsp_data),
        .response_startofpacket (rsp_sop),
        .response_endofpacket   (rsp_eop)
    );

    // Keep the newest result for channel 1. Synchronous reset takes priority
    // over a response arriving on the same clock edge.
    always @(posedge clk50) begin
        if (!rst_n) begin
            sample       <= 12'd0;
            sample_valid <= 1'b0;
        end else if (rsp_valid && rsp_channel == 5'd1) begin
            sample       <= rsp_data;
            sample_valid <= 1'b1;
        end else sample_valid <= 1'b0;
    end
endmodule
