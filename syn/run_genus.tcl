# TCL - Logic Synthesis cho mips32_soc_top (Cadence Genus, FreePDK45 + OpenRAM)
set top_module   "mips32_soc_top"
set CLK_PERIOD   [expr {[info exists env(CLK_PERIOD)] ? $env(CLK_PERIOD) : 10.0}]

# Duong dan dong (run_genus.tcl nam truc tiep trong syn/)
set syn_dir      [file dirname [file normalize [info script]]]
set project_dir  [file dirname $syn_dir]
set rtl_dir      "$project_dir/rtl"
set macro_dir    "$project_dir/sram_macros"
set output_dir   "$syn_dir/outputs"
set report_dir   "$syn_dir/reports"
set gls_dir      "$project_dir/GLS"
file mkdir $output_dir $report_dir $gls_dir

# Cau hinh CPU
set_db max_cpus_per_server 8

# Nap thu vien .lib cho Standard Cell (FreePDK45) va SRAM Macro (256x8)
set local_std_lib  "$project_dir/freepdk-45nm/stdcells.lib"
set server_std_lib "$project_dir/pdk/NangateOpenCellLibrary_typical.lib"
if {[file exists $local_std_lib]} {
    set standard_lib $local_std_lib
} elseif {[file exists $server_std_lib]} {
    set standard_lib $server_std_lib
} else {
    puts "ERROR: Standard cell library not found!"
    puts "       Checked: $local_std_lib"
    puts "       Checked: $server_std_lib"
    exit 1
}
set sram256_lib "$macro_dir/dpram_1rw_1r_256x8_TT_1p0V_25C.lib"
read_libs [list $standard_lib $sram256_lib]

# Doc RTL Verilog-2001 va Elaborate
set_db init_hdl_search_path [list "$rtl_dir"]
set rtl_files [list \
    "$rtl_dir/pc_reg.v" \
    "$rtl_dir/decoder.v" \
    "$rtl_dir/regfile.v" \
    "$rtl_dir/alu.v" \
    "$rtl_dir/control_fsm.v" \
    "$rtl_dir/biu.v" \
    "$rtl_dir/mips32_core.v" \
    "$rtl_dir/sram_wrapper_1kb.v" \
    "$rtl_dir/mips32_soc_top.v" \
]
read_hdl -v2001 -define USE_SRAM_MACRO $rtl_files
elaborate $top_module

# Kiem tra thieu module va blackbox
check_design -unresolved > "$output_dir/check_design.rpt"

# Doc rang buoc thoi gian (.sdc) va kiem tra timing
read_sdc "$syn_dir/constraints/${top_module}.sdc"
check_timing_intent -verbose > "$output_dir/check_timing.rpt"

# Tong hop logic 3 giai doan (giu hierarchy de bao toan ten u_sram/u_bank0..3 cho GLS)
set_db auto_ungroup none
set_db syn_generic_effort medium
set_db syn_map_effort     medium
set_db syn_opt_effort     medium
syn_generic
syn_map
syn_opt

# Bao cao PPA
report_qor                                 > "$report_dir/qor.rpt"
report_timing -max_paths 10 -nworst 1      > "$report_dir/timing_setup.rpt"
report_timing -path_type full -max_paths 3 > "$report_dir/timing_critical_full.rpt"
report_area                                > "$report_dir/area.rpt"
report_gates                               > "$report_dir/gates.rpt"
report_power                               > "$report_dir/power.rpt"

# Xuat Gate-Level Netlist, Post-syn SDC va SDF cho giai doan sau
write_hdl  > "$output_dir/${top_module}_netlist.v"
write_sdc  > "$output_dir/${top_module}_post_syn.sdc"
write_sdf -timescale ns -nonegchecks -recrem split -edges check_edge \
           > "$output_dir/${top_module}.sdf"

# Chep san netlist.v va .sdf sang thu muc GLS/ de phuc vu buoc GLS
file copy -force "$output_dir/${top_module}_netlist.v" "$gls_dir/${top_module}_netlist.v"
file copy -force "$output_dir/${top_module}.sdf"       "$gls_dir/${top_module}.sdf"

puts "=== DONE: $top_module (CLK_PERIOD = ${CLK_PERIOD} ns) ==="
gui_show
