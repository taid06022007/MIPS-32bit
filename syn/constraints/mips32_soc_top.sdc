# Bản chất là xét các thời gian cần thiết cho 2 biểu thức sau
# 1. T(clk to mips32_soc_top) + T(propagation delay) + Tset + T(uncertainty,set) <= Tclock
# 2. T(clk to mips32_soc_top) + T(propagation delay) >= T(hold) + T(uncertainty,hold)

# Clock chinh (nhan tu run_genus.tcl / run_syn.sh, mac dinh 10.0 ns = 100 MHz)
if {![info exists CLK_PERIOD]} {
    set CLK_PERIOD 10.0
}

# Tao clock cho mips32_soc_top (lan truyen xuong u_core va clk0/clk1 cua 4 SRAM macro)
create_clock -name clk -period $CLK_PERIOD [get_ports clk]

# Tao khoang thoi gian uncertainty cho tset va thold
set_clock_uncertainty -setup [expr {$CLK_PERIOD * 0.05}] [get_clocks clk]
set_clock_uncertainty -hold  0.10                        [get_clocks clk]
set_clock_transition         0.10                        [get_clocks clk]

# Khong toi uu timing tren duong xuat phat tu reset bat dong bo rst_n
set_false_path -from [get_ports rst_n]

# T(clock to mips32_soc_top), max dung cho check setup violation, min dung cho check hold violation
# Kiem tra tap rong vi mips32_soc_top hien chi co 2 cong input la clk va rst_n
set non_clk_inputs [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
if {[sizeof_collection $non_clk_inputs] > 0} {
    set_input_delay  -clock clk -max [expr {$CLK_PERIOD * 0.25}] $non_clk_inputs
    set_input_delay  -clock clk -min 0.10                        $non_clk_inputs
    set_driving_cell -lib_cell INV_X2 -pin ZN $non_clk_inputs
}

# Do tre tin hieu sau khi di ra khoi chan cua mips32_soc_top (halted, illegal_insn) den Host
set_output_delay -clock clk -max [expr {$CLK_PERIOD * 0.25}] [all_outputs]
set_output_delay -clock clk -min 0.10                        [all_outputs]

# Dung tai dau ra (load, don vi fF theo stdcells.lib)
set_load 7.0 [all_outputs]

# So chan cong flip flop ma 1 ngo ra duy nhat phai keo cung luc
set_max_fanout 16 [current_design]
