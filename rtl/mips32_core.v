`timescale 1ns/1ps
`include "mips32_defs.vh"
module mips32_core #(
    parameter [31:0] RESET_PC = 32'h0000_0000
)(
    input  wire        clk,
    input  wire        rst_n,

    // Bus add / control / data
    output wire        mem_req,
    output wire        mem_we,
    output wire [31:0] mem_addr,
    output wire [31:0] mem_wdata,
    input  wire [31:0] mem_rdata,
    input  wire        mem_ready,

    // Tín hiệu báo dừng / lệnh không hợp lệ
    output wire        halted,
    output wire        illegal_insn
);
    // Dây nội bộ trong core
    // PCreg , Control
    wire        pc_en; 
    wire [1:0]  pc_src; // gửi đến MUX PC
    wire [31:0] pc_out; 
    reg  [31:0] pc_next;
    // Control , Decoder
    wire        ir_en;
    wire [31:0] ir_out;
    wire [5:0]  opcode;
    wire [4:0]  rs, rt, rd, shamt;
    wire [5:0]  funct;
    wire [25:0] j_addr;
    wire [31:0] imm_sext, imm_zext;
    
    wire        ab_en; // chốt thanh ghi đệm reg a , reg b
    wire        alu_out_en;
    wire        alu_src_b; // Control đầu vào  MUX_srcb
    wire        imm_zero_ext; // mở rộng 16 bit im
    wire        shift_var; // Control của Mux shift var
    wire [3:0]  alu_op;
    wire        addr_sel;
    wire        mar_en;
    wire        mbr_en;
    wire        mbr_src_mem;
    wire        ctrl_mem_req;
    wire        ctrl_mem_we;
    wire        biu_ready;
    wire [31:0] mbr_rdata;

    wire        rf_we;
    wire [1:0]  reg_dst;
    wire [1:0]  wb_src;
    wire [31:0] rf_rdata1, rf_rdata2;
    reg  [4:0]  rf_waddr;
    reg  [31:0] rf_wdata;

    // Các thanh ghi đệm DFF , của các Buffer giữa các Phase
    reg  [31:0] reg_a_q;   
    reg  [31:0] reg_b_q;    
    reg  [31:0] alu_out_q; 
    reg  [31:0] pc_link_q;  
    wire [31:0] alu_a     = reg_a_q;
    // Mux source B
    wire [31:0] alu_b     = alu_src_b ? (imm_zero_ext ? imm_zext : imm_sext) : reg_b_q;
    // MUX shift var
    wire [4:0]  alu_shamt = shift_var ? reg_a_q[4:0] : shamt;
    wire [31:0] alu_result;
    wire        alu_flag_z;
    // Tính trước các khả năng PC có thể nhảy tới , và sẽ được chọn qua MUX
    wire [31:0] pc_plus4      = pc_out + 32'd4;
    wire [31:0] branch_target = pc_out + {imm_sext[29:0], 2'b00}; // PC-relative
    wire [31:0] jump_target   = {pc_out[31:28], j_addr, 2'b00};   // Pseudodirect
    always @(*) begin
        // MUX PC_src , giai đoạn sau WB
        case (pc_src)
            `PCSRC_PLUS4:  pc_next = pc_plus4;
            `PCSRC_BRANCH: pc_next = branch_target;
            `PCSRC_JUMP:   pc_next = jump_target;
            `PCSRC_JR:     pc_next = reg_a_q;
            default:       pc_next = pc_plus4;
        endcase
    end
    always @(*) begin
        // MUX chọn address cho data ở phase WB
        case (reg_dst)
            `REGDST_RT: rf_waddr = rt;
            `REGDST_RD: rf_waddr = rd;
            `REGDST_RA: rf_waddr = 5'd31; // $ra
            default:    rf_waddr = rt;
        endcase
        // MUX chọn data ở phase WB 
        case (wb_src)
            `WB_ALU: rf_wdata = alu_out_q;
            `WB_MEM: rf_wdata = mbr_rdata;
            `WB_PC4: rf_wdata = pc_link_q;
            default: rf_wdata = alu_out_q;
        endcase
    end

    // Cập nhật các thanh ghi đệm giữa các phase
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            reg_a_q   <= 32'h0000_0000;
            reg_b_q   <= 32'h0000_0000;
            alu_out_q <= 32'h0000_0000;
            pc_link_q <= 32'h0000_0000;
        end else begin
            if (ab_en) begin
                reg_a_q <= rf_rdata1;
                reg_b_q <= rf_rdata2;
            end
            if (alu_out_en) begin
                alu_out_q <= alu_result;
                pc_link_q <= pc_out;
            end
        end
    end
    // Tạo khối 6 module chính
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
        .flag_n (),
        .flag_c (),
        .flag_v ()
    );

    control_fsm u_ctrl (
        .clk          (clk),
        .rst_n        (rst_n),
        .opcode       (opcode),
        .funct        (funct),
        .alu_flag_z   (alu_flag_z),
        .mem_ready    (biu_ready),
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
        .bus_ready_out (biu_ready),
        .bus_addr      (mem_addr),
        .bus_wdata     (mem_wdata),
        .bus_rdata     (mem_rdata),
        .bus_req       (mem_req),
        .bus_we        (mem_we),
        .bus_ready     (mem_ready)
    );

endmodule
