// =============================================================================
// Filelist chạy Gate-Level Simulation (GLS) với Netlist + FreePDK45 + OpenRAM
// Chạy từ thư mục GLS/ :  ./run_gls.sh [sdf|zerodelay|gui|view]
// =============================================================================

// 1. Include directory for Verilog-2001 header (mips32_defs.vh cho testbench)
+incdir+../rtl

// 2. Thư viện mô phỏng Standard Cell (FreePDK45 / Nangate45)
-v ../freepdk-45nm/stdcells.v

// 3. Mô hình mô phỏng OpenRAM SRAM Macro (4x 256x8)
../sram_macros/dpram_1rw_1r_256x8.v

// 4. Gate-Level Netlist sau khi tổng hợp từ Cadence Genus
mips32_soc_top_netlist.v

// 5. Self-checking Testbench (dùng chung với sim/, bật cờ -define GLS)
../sim/tb_mips32_soc.v
