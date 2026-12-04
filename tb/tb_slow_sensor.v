// tb_slow_sensor.v - BER test through a SLOW photoresistor model (fast rise, slow fall).
// Parameters: BAUD (baud_sel), KR/KF = rise/fall slowness (time constant = K x 0.25 ms).
// Example: iverilog -g2005 -P tb_speed.BAUD=1 -P tb_speed.KF=160 -o s tb/tb_slow_sensor.v rtl/*.v (minus adc/pll files)
`timescale 1ns/1ps
module tb_speed;
  localparam CLK_HZ=100_000;
  parameter [2:0] BAUD=3'd2; parameter integer KR=40, KF=160, SECS=40;
  reg clk=0,rst=1; always #5000 clk=~clk;
  reg send=0; reg [1:0] mode=2'b10;
  wire tick16,bit_tick,us50,ms;
  tick_gen #(.CLK_HZ(CLK_HZ)) t(.clk(clk),.rst(rst),.baud_sel(BAUD),.tick16(tick16),.bit_tick(bit_tick),.us50_tick(us50),.ms_tick(ms));
  wire fwr,frd,fe,ff,run; wire [8:0] fdin,fdout;
  tx_control c(.clk(clk),.rst(rst),.mode(mode),.sw_char(8'h41),.send(send),.fifo_full(ff),.fifo_wr(fwr),.fifo_din(fdin),.ber_run(run));
  tx_fifo f(.clk(clk),.rst(rst),.wr(fwr),.din(fdin),.rd(frd),.dout(fdout),.empty(fe),.full(ff));
  wire tx,busy,sv; wire [7:0] sb;
  uart_tx u(.clk(clk),.rst(rst),.bit_tick(bit_tick),.fifo_empty(fe),.fifo_dout(fdout),.fifo_rd(frd),.tx_line(tx),.busy(busy),.sent_valid(sv),.sent_byte(sb));
  integer level=600,q=0,s=0; reg [11:0] sample=600; reg sval=0;
  always @(posedge clk) begin
    q<=(q==24)?0:q+1;
    if(q==24) level<= tx ? level+((2800-level)/KR) : level+((600-level)/KF);
    s<=(s==9)?0:s+1; sval<=(s==9); if(s==9) sample<=level+((s^q)&15);
  end
  wire rxb,ok,cal,dec,db; wire [11:0] hi,lo;
  threshold th(.clk(clk),.rst(rst),.ms_tick(ms),.sample(sample),.sample_valid(sval),.decide(dec),.decided_bit(db),.rx_bit(rxb),.link_ok(ok),.calibrating(cal),.hi(hi),.lo(lo));
  wire rv,pe,fe2; wire [7:0] rb;
  uart_rx r(.clk(clk),.rst(rst|cal),.tick16(tick16),.rx_bit(rxb),.rx_valid(rv),.rx_byte(rb),.parity_err(pe),.frame_err(fe2),.decide(dec),.decided_bit(db));
  wire [19:0] bits,errs;
  ber_check b(.clk(clk),.rst(rst),.enable(1'b1),.rx_valid(rv),.rx_byte(rb),.parity_err(pe),.frame_err(fe2),.bits(bits),.errs(errs));
  integer nb=0,nbad=0; always @(posedge clk) if(rv) begin nb=nb+1; if(pe|fe2) nbad=nbad+1; end
  initial begin repeat(5)@(posedge clk); rst<=0; repeat(CLK_HZ*4)@(posedge clk);
    @(posedge clk) send<=1; @(posedge clk) send<=0;
    repeat(CLK_HZ*SECS)@(posedge clk);
    $display("baud_sel=%0d KR=%0d KF=%0d: bytes %0d, bad bytes %0d, bits %0d, bit errors %0d, hi=%0d lo=%0d",BAUD,KR,KF,nb,nbad,bits,errs,hi,lo); $finish; end
endmodule
