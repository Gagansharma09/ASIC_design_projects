# Clock constraint for the standalone pattern_engine core.
# Derived from the 10 ns FCLK0 target in the Cora Z7 pattern_engine.xdc.
# Use with top pattern_engine (rtl/pattern_engine_all.sv) and ns time units.
# The FPGA wrapper cora_z7_top uses its original XDC instead. Its clock is internal.
#
# The core interface has no specified external timing environment. Set I/O
# delays, drive, load and uncertainty for the actual integration before STA.
# No false or multicycle paths are assumed here.
create_clock -name fclk0 -period 10.000 [get_ports {clk}]
