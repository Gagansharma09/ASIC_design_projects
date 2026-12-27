# led_test.xdc - pins from Digilent's Cora-Z7-07S-Master.xdc
# LED0 green
set_property PACKAGE_PIN G17 [get_ports led0_g]
set_property IOSTANDARD LVCMOS33 [get_ports led0_g]
set_property DRIVE 4 [get_ports led0_g]
set_property SLEW SLOW [get_ports led0_g]
# JA1, chip input A, held low
set_property PACKAGE_PIN Y18 [get_ports ja1]
set_property IOSTANDARD LVCMOS33 [get_ports ja1]
set_property DRIVE 4 [get_ports ja1]
set_property SLEW SLOW [get_ports ja1]
# JA2, chip input B, held low
set_property PACKAGE_PIN Y19 [get_ports ja2]
set_property IOSTANDARD LVCMOS33 [get_ports ja2]
set_property DRIVE 4 [get_ports ja2]
set_property SLEW SLOW [get_ports ja2]
create_clock -name fclk0 -period 10.000 [get_nets clk]
