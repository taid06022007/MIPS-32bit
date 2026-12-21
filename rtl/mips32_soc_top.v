`timescale 1ns/1ps
// ============================================================================
// File: mips32_soc_top.v
// Chức năng: Module ngoài cùng nối lõi CPU (mips32_core) với bộ nhớ 1 KB
//   (sram_wrapper_1kb) qua 3 đường bus địa chỉ, dữ liệu và điều khiển.
// ============================================================================

module mips32_soc_top #(
    parameter [31:0] RESET_PC = 32'h0000_0000
)(
    input  wire        clk,
    input  wire        rst_n,
    output wire        halted,
    output wire        illegal_insn,
    output wire [2:0]  dbg_state,
    output wire [31:0] dbg_pc,
    output wire [31:0] dbg_ir,
    output wire [3:0]  dbg_flags
);

    wire        mem_req;
    wire        mem_we;
    wire [31:0] mem_addr;
    wire [31:0] mem_wdata;
    wire [31:0] mem_rdata;
    wire        mem_ready;

    mips32_core #(
        .RESET_PC(RESET_PC)
    ) u_core (
        .clk          (clk),
        .rst_n        (rst_n),
        .mem_req      (mem_req),
        .mem_we       (mem_we),
        .mem_addr     (mem_addr),
        .mem_wdata    (mem_wdata),
        .mem_rdata    (mem_rdata),
        .mem_ready    (mem_ready),
        .halted       (halted),
        .illegal_insn (illegal_insn),
        .dbg_state    (dbg_state),
        .dbg_pc       (dbg_pc),
        .dbg_ir       (dbg_ir),
        .dbg_flags    (dbg_flags)
    );

    sram_wrapper_1kb u_sram (
        .clk       (clk),
        .rst_n     (rst_n),
        .mem_req   (mem_req),
        .mem_we    (mem_we),
        .mem_addr  (mem_addr),
        .mem_wdata (mem_wdata),
        .mem_rdata (mem_rdata),
        .mem_ready (mem_ready)
    );

endmodule
