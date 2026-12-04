create_clock -name MAX10_CLK1_50 -period 20.000  [get_ports MAX10_CLK1_50]
create_clock -name ADC_CLK_10    -period 100.000 [get_ports ADC_CLK_10]
derive_pll_clocks
derive_clock_uncertainty
