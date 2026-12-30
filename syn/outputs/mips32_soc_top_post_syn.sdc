# ####################################################################

#  Created by Genus(TM) Synthesis Solution 25.10-p002_1 on Wed Dec 30 12:10:42 EST 2026

# ####################################################################

set sdc_version 2.0

set_units -capacitance 1fF
set_units -time 1000ps

# Set the current design
current_design mips32_soc_top

create_clock -name "clk" -period 10.0 -waveform {0.0 5.0} [get_ports clk]
set_clock_transition 0.1 [get_clocks clk]
set_load -pin_load 7.0 [get_ports halted]
set_load -pin_load 7.0 [get_ports illegal_insn]
set_false_path -from [get_ports rst_n]
set_clock_gating_check -setup 0.0 
set_output_delay -clock [get_clocks clk] -add_delay -max 2.5 [get_ports halted]
set_output_delay -clock [get_clocks clk] -add_delay -max 2.5 [get_ports illegal_insn]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.1 [get_ports halted]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.1 [get_ports illegal_insn]
set_max_fanout 16.000 [current_design]
set_wire_load_mode "enclosed"
set_clock_uncertainty -setup 0.5 [get_clocks clk]
set_clock_uncertainty -hold 0.1 [get_clocks clk]
