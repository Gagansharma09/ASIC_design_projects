# cora_z7_openxc7.xdc - pins for the open-source build (cora_z7_top)
# Package pins from Digilent's Cora-Z7-07S-Master.xdc:
#   Y18 = ja_p[1] = JA1,  Y19 = ja_n[1] = JA2,  Y16 = ja_p[2] = JA3
set_property PACKAGE_PIN Y18 [get_ports ja1]
set_property IOSTANDARD LVCMOS33 [get_ports ja1]
set_property DRIVE 4 [get_ports ja1]
set_property SLEW SLOW [get_ports ja1]
set_property PACKAGE_PIN Y19 [get_ports ja2]
set_property IOSTANDARD LVCMOS33 [get_ports ja2]
set_property DRIVE 4 [get_ports ja2]
set_property SLEW SLOW [get_ports ja2]
set_property PACKAGE_PIN Y16 [get_ports ja3]
set_property IOSTANDARD LVCMOS33 [get_ports ja3]
set_property PULLTYPE PULLDOWN [get_ports ja3]
create_clock -name fclk0 -period 10.000 [get_nets clk]
