`timescale 1ns/1ps
// ============================================================================
// File: mips32_core.v
// Chức năng: Lõi CPU MIPS 32-bit chạy tuần tự nhiều chu kỳ (Multi-Cycle).
//   Ghép nối 6 khối con đơn giản và các thanh ghi đệm giữa các bước:
//     - pc_reg      : giữ địa chỉ lệnh hiện tại (PC)
//     - decoder     : giữ lệnh đang chạy (IR) và cắt thành các trường bit
//     - regfile     : 32 thanh ghi dữ liệu 32-bit ($0 luôn bằng 0)
//     - alu         : cộng, trừ, logic, so sánh, dịch bit và sinh cờ
//     - control_fsm : điều khiển lần lượt IF -> ID -> EX -> MEM -> WB
//     - biu         : giữ địa chỉ/dữ liệu tạm (reg_addr, reg_data) ra 3 Bus
// ============================================================================

`include "mips32_defs.vh"

module mips32_core #(
    parameter [31:0] RESET_PC = 32'h0000_0000
)(
    input  wire        clk,
    input  wire        rst_n,

    // 3 Bus bộ nhớ nối tới SRAM Wrapper (Address / Data / Control)
    output wire        mem_req,
    output wire        mem_we,
    output wire [31:0] mem_addr,
    output wire [31:0] mem_wdata,
    input  wire [31:0] mem_rdata,
    input  wire        mem_ready,

    // Tín hiệu trạng thái / quan sát (debug trong testbench & GTKWave)
    output wire        halted,
    output wire        illegal_insn,
    output wire [2:0]  dbg_state,
    output wire [31:0] dbg_pc,
    output wire [31:0] dbg_ir,
    output wire [3:0]  dbg_flags    // {V, C, N, Z}
);

    // ------------------------------------------------------------------------
    // Dây kết nối nội bộ giữa Datapath và Control Unit
    // ------------------------------------------------------------------------
    wire        pc_en;
    wire [1:0]  pc_src;
    wire [31:0] pc_out;
    reg  [31:0] pc_next;

    wire        ir_en;
    wire [31:0] ir_out;
    wire [5:0]  opcode;
    wire [4:0]  rs, rt, rd, shamt;
    wire [5:0]  funct;
    wire [25:0] j_addr;
    wire [31:0] imm_sext, imm_zext;

    wire        ab_en;
    wire        alu_out_en;
    wire        alu_src_b;
    wire        imm_zero_ext;
    wire        shift_var;
    wire [3:0]  alu_op;

    wire        addr_sel;
    wire        mar_en;
    wire        mbr_en;
    wire        mbr_src_mem;
    wire        ctrl_mem_req;
    wire        ctrl_mem_we;
    wire        biu_ready;
    wire [31:0] mbr_rdata;
    wire [31:0] mar_out;

    wire        rf_we;
    wire [1:0]  reg_dst;
    wire [1:0]  wb_src;
    wire [31:0] rf_rdata1, rf_rdata2;
    reg  [4:0]  rf_waddr;
    reg  [31:0] rf_wdata;

    // Các thanh ghi đệm lưu tạm giá trị khi chuyển từ bước này sang bước sau
    reg  [31:0] reg_a_q;     // Lưu giá trị thanh ghi rs sau bước ID
    reg  [31:0] reg_b_q;     // Lưu giá trị thanh ghi rt sau bước ID
    reg  [31:0] alu_out_q;   // Lưu kết quả tính toán của ALU sau bước EX
    reg  [31:0] pc_link_q;   // Lưu địa chỉ quay về PC+4 cho lệnh gọi hàm JAL
    reg  [3:0]  flags_q;     // Lưu 4 cờ {V, C, N, Z} sau bước EX

    wire [31:0] alu_a     = reg_a_q;
    wire [31:0] alu_b     = alu_src_b ? (imm_zero_ext ? imm_zext : imm_sext) : reg_b_q;
    wire [4:0]  alu_shamt = shift_var ? reg_a_q[4:0] : shamt;
    wire [31:0] alu_result;
    wire        alu_flag_z, alu_flag_n, alu_flag_c, alu_flag_v;

    // ------------------------------------------------------------------------
    // Tính các địa chỉ PC có thể nhảy tới ở bước tiếp theo.
    // Lưu ý: Ở bước EX, pc_out đã cộng sẵn 4 từ cuối bước IF nên nhánh chỉ
    // cần cộng thêm (imm_sext << 2) mà không cộng 4 lần nữa.
    // ------------------------------------------------------------------------
    wire [31:0] pc_plus4      = pc_out + 32'd4;
    wire [31:0] branch_target = pc_out + {imm_sext[29:0], 2'b00}; // PC-relative
    wire [31:0] jump_target   = {pc_out[31:28], j_addr, 2'b00};   // Pseudodirect

    always @(*) begin
        case (pc_src)
            `PCSRC_PLUS4:  pc_next = pc_plus4;
            `PCSRC_BRANCH: pc_next = branch_target;
            `PCSRC_JUMP:   pc_next = jump_target;
            `PCSRC_JR:     pc_next = reg_a_q;
            default:       pc_next = pc_plus4;
        endcase
    end

    // MUX chọn thanh ghi đích và dữ liệu ghi về (pha WB)
    always @(*) begin
        case (reg_dst)
            `REGDST_RT: rf_waddr = rt;
            `REGDST_RD: rf_waddr = rd;
            `REGDST_RA: rf_waddr = 5'd31; // $ra
            default:    rf_waddr = rt;
        endcase

        case (wb_src)
            `WB_ALU: rf_wdata = alu_out_q;
            `WB_MEM: rf_wdata = mbr_rdata;
            `WB_PC4: rf_wdata = pc_link_q;
            default: rf_wdata = alu_out_q;
        endcase
    end

    // Cập nhật các thanh ghi đệm liên công đoạn
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            reg_a_q   <= 32'h0000_0000;
            reg_b_q   <= 32'h0000_0000;
            alu_out_q <= 32'h0000_0000;
            pc_link_q <= 32'h0000_0000;
            flags_q   <= 4'b0000;
        end else begin
            if (ab_en) begin
                reg_a_q <= rf_rdata1;
                reg_b_q <= rf_rdata2;
            end
            if (alu_out_en) begin
                alu_out_q <= alu_result;
                pc_link_q <= pc_out;
                flags_q   <= {alu_flag_v, alu_flag_c, alu_flag_n, alu_flag_z};
            end
        end
    end

    // ------------------------------------------------------------------------
    // Khởi tạo và nối dây 6 khối chức năng chính của CPU
    // ------------------------------------------------------------------------
    pc_reg #(
        .RESET_PC(RESET_PC)
    ) u_pc (
        .clk     (clk),
        .rst_n   (rst_n),
        .pc_en   (pc_en),
        .pc_next (pc_next),
        .pc_out  (pc_out)
    );

    decoder u_decoder (
        .clk      (clk),
        .rst_n    (rst_n),
        .ir_en    (ir_en),
        .instr_in (mem_rdata),
        .ir_out   (ir_out),
        .opcode   (opcode),
        .rs       (rs),
        .rt       (rt),
        .rd       (rd),
        .shamt    (shamt),
        .funct    (funct),
        .j_addr   (j_addr),
        .imm_sext (imm_sext),
        .imm_zext (imm_zext)
    );

    regfile u_regfile (
        .clk    (clk),
        .rst_n  (rst_n),
        .we     (rf_we),
        .raddr1 (rs),
        .raddr2 (rt),
        .waddr  (rf_waddr),
        .wdata  (rf_wdata),
        .rdata1 (rf_rdata1),
        .rdata2 (rf_rdata2)
    );

    alu u_alu (
        .a      (alu_a),
        .b      (alu_b),
        .shamt  (alu_shamt),
        .alu_op (alu_op),
        .result (alu_result),
        .flag_z (alu_flag_z),
        .flag_n (alu_flag_n),
        .flag_c (alu_flag_c),
        .flag_v (alu_flag_v)
    );

    control_fsm u_ctrl (
        .clk          (clk),
        .rst_n        (rst_n),
        .opcode       (opcode),
        .funct        (funct),
        .alu_flag_z   (alu_flag_z),
        .mem_ready    (biu_ready),
        .state        (dbg_state),
        .halted       (halted),
        .illegal_insn (illegal_insn),
        .pc_en        (pc_en),
        .pc_src       (pc_src),
        .ir_en        (ir_en),
        .ab_en        (ab_en),
        .alu_out_en   (alu_out_en),
        .alu_src_b    (alu_src_b),
        .imm_zero_ext (imm_zero_ext),
        .shift_var    (shift_var),
        .alu_op       (alu_op),
        .addr_sel     (addr_sel),
        .mar_en       (mar_en),
        .mbr_en       (mbr_en),
        .mbr_src_mem  (mbr_src_mem),
        .mem_req      (ctrl_mem_req),
        .mem_we       (ctrl_mem_we),
        .rf_we        (rf_we),
        .reg_dst      (reg_dst),
        .wb_src       (wb_src)
    );

    biu u_biu (
        .clk           (clk),
        .rst_n         (rst_n),
        .addr_sel      (addr_sel),
        .mar_en        (mar_en),
        .mbr_en        (mbr_en),
        .mbr_src_mem   (mbr_src_mem),
        .ctrl_req      (ctrl_mem_req),
        .ctrl_we       (ctrl_mem_we),
        .pc_in         (pc_out),
        .alu_addr_in   (alu_result),
        .cpu_wdata_in  (reg_b_q),
        .cpu_rdata_out (mbr_rdata),
        .mar_out       (mar_out),
        .bus_ready_out (biu_ready),
        .bus_addr      (mem_addr),
        .bus_wdata     (mem_wdata),
        .bus_rdata     (mem_rdata),
        .bus_req       (mem_req),
        .bus_we        (mem_we),
        .bus_ready     (mem_ready)
    );

    assign dbg_pc    = pc_out;
    assign dbg_ir    = ir_out;
    assign dbg_flags = flags_q;

endmodule
