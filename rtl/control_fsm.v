`timescale 1ns/1ps
// ============================================================================
// File: control_fsm.v
// Chức năng: "Bộ não" điều khiển nối cứng (Hardwired CU) của CPU.
//   Nhận mã lệnh (opcode, funct) và điều phối từng bước theo FSM 5 trạng thái:
//     IF -> ID -> EX -> MEM (chỉ LW/SW) -> WB (chỉ lệnh cần ghi thanh ghi)
//   Số chu kỳ clock mỗi lệnh (vì SRAM cần 1 nhịp trễ nên IF & MEM mất 2 nhịp):
//     - J, JR, BEQ, BNE, SYSCALL : 4 nhịp (IF[2] -> ID[1] -> EX[1])
//     - R-type, I-type, LUI, JAL : 5 nhịp (IF[2] -> ID[1] -> EX[1] -> WB[1])
//     - SW                       : 6 nhịp (IF[2] -> ID[1] -> EX[1] -> MEM[2])
//     - LW                       : 7 nhịp (IF[2] -> ID[1] -> EX[1] -> MEM[2] -> WB[1])
// ============================================================================

`include "mips32_defs.vh"

module control_fsm (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [5:0] opcode,
    input  wire [5:0] funct,
    input  wire       alu_flag_z,     // Cờ Zero tổ hợp từ ALU ở pha EX (BEQ/BNE)
    input  wire       mem_ready,      // Tín hiệu bộ nhớ đã sẵn sàng (qua BIU)

    // Trạng thái & báo dừng / lỗi
    output reg  [2:0] state,
    output reg        halted,
    output reg        illegal_insn,

    // Điều khiển PC & IR
    output reg        pc_en,
    output reg  [1:0] pc_src,
    output reg        ir_en,

    // Điều khiển thanh ghi đệm liên công đoạn
    output reg        ab_en,          // Chốt A (rs), B (rt) cuối pha ID
    output reg        alu_out_en,     // Chốt kết quả ALU, Flags và PC+4 cuối pha EX

    // Điều khiển đầu vào & phép toán ALU
    output reg        alu_src_b,      // 0: reg_b_q (rt), 1: hằng số Imm
    output reg        imm_zero_ext,   // 0: Sign-Extend, 1: Zero-Extend
    output reg        shift_var,      // 0: shamt[10:6], 1: reg_a_q[4:0] (SLLV/SRLV/SRAV)
    output reg  [3:0] alu_op,

    // Điều khiển BIU (reg_addr/reg_data) và Control Bus
    output reg        addr_sel,       // 0: PC (IF), 1: reg_addr (MEM)
    output reg        mar_en,         // Chốt địa chỉ (rs + off) vào reg_addr
    output reg        mbr_en,         // Chốt dữ liệu vào reg_data
    output reg        mbr_src_mem,    // 0: từ CPU (SW), 1: từ Bus (LW)
    output reg        mem_req,        // Yêu cầu truy cập SRAM
    output reg        mem_we,         // 0: đọc, 1: ghi

    // Điều khiển ghi về Register File (WB)
    output reg        rf_we,
    output reg  [1:0] reg_dst,
    output reg  [1:0] wb_src
);

    // ------------------------------------------------------------------------
    // 1. Nhìn opcode & funct để nhận diện lệnh hiện tại thuộc nhóm nào
    // ------------------------------------------------------------------------
    wire is_rtype = (opcode == `OP_RTYPE);

    wire is_rtype_alu = is_rtype && (
        (funct == `FUNCT_ADD)  || (funct == `FUNCT_ADDU) ||
        (funct == `FUNCT_SUB)  || (funct == `FUNCT_SUBU) ||
        (funct == `FUNCT_AND)  || (funct == `FUNCT_OR)   ||
        (funct == `FUNCT_XOR)  || (funct == `FUNCT_NOR)  ||
        (funct == `FUNCT_SLT)  || (funct == `FUNCT_SLTU)
    );

    wire is_rtype_shift_imm = is_rtype && (
        (funct == `FUNCT_SLL) || (funct == `FUNCT_SRL) || (funct == `FUNCT_SRA)
    );

    wire is_rtype_shift_var = is_rtype && (
        (funct == `FUNCT_SLLV) || (funct == `FUNCT_SRLV) || (funct == `FUNCT_SRAV)
    );

    wire is_jr      = is_rtype && (funct == `FUNCT_JR);
    wire is_syscall = is_rtype && (funct == `FUNCT_SYSCALL);

    wire is_itype_alu =
        (opcode == `OP_ADDI)  || (opcode == `OP_ADDIU) ||
        (opcode == `OP_SLTI)  || (opcode == `OP_SLTIU) ||
        (opcode == `OP_ANDI)  || (opcode == `OP_ORI)   ||
        (opcode == `OP_XORI);

    wire is_lui   = (opcode == `OP_LUI);
    wire is_load  = (opcode == `OP_LW);
    wire is_store = (opcode == `OP_SW);
    wire is_beq   = (opcode == `OP_BEQ);
    wire is_bne   = (opcode == `OP_BNE);
    wire is_j     = (opcode == `OP_J);
    wire is_jal   = (opcode == `OP_JAL);

    wire is_valid_insn =
        is_rtype_alu || is_rtype_shift_imm || is_rtype_shift_var ||
        is_jr || is_syscall || is_itype_alu || is_lui ||
        is_load || is_store || is_beq || is_bne || is_j || is_jal;

    // ------------------------------------------------------------------------
    // 2. Lưu trạng thái FSM hiện tại và cờ báo dừng / lệnh không hợp lệ
    // ------------------------------------------------------------------------
    reg [2:0] next_state;
    reg       set_halt;
    reg       set_illegal;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= `STATE_IF;
            halted       <= 1'b0;
            illegal_insn <= 1'b0;
        end else begin
            state <= next_state;
            if (set_halt)    halted       <= 1'b1;
            if (set_illegal) illegal_insn <= 1'b1;
        end
    end

    // ------------------------------------------------------------------------
    // 3. Quyết định bước tiếp theo và bật/tắt tín hiệu điều khiển ở mỗi bước
    //    (Khối cập nhật PC được tách xuống Mục 4 để tránh vòng nhạy cảm giả
    //     giữa alu_flag_z và alu_op trong trình mô phỏng Verilog.)
    // ------------------------------------------------------------------------
    always @(*) begin
        // Mặc định an toàn cho mọi ngõ ra (ngăn ngừa tạo latch ngoài ý muốn)
        next_state   = state;
        set_halt     = 1'b0;
        set_illegal  = 1'b0;

        ir_en        = 1'b0;

        ab_en        = 1'b0;
        alu_out_en   = 1'b0;

        alu_src_b    = 1'b0;
        imm_zero_ext = 1'b0;
        shift_var    = 1'b0;
        alu_op       = `ALU_ADD;

        addr_sel     = 1'b0;
        mar_en       = 1'b0;
        mbr_en       = 1'b0;
        mbr_src_mem  = 1'b0;
        mem_req      = 1'b0;
        mem_we       = 1'b0;

        rf_we        = 1'b0;
        reg_dst      = `REGDST_RT;
        wb_src       = `WB_ALU;

        if (halted || illegal_insn) begin
            next_state = state;
        end else begin
            case (state)
                // ------------------------------------------------------------
                // Pha 1: IF (Instruction Fetch) - Nạp lệnh từ SRAM vào IR
                // ------------------------------------------------------------
                `STATE_IF: begin
                    addr_sel = 1'b0; // Phát địa chỉ PC ra Address Bus
                    mem_req  = 1'b1;
                    mem_we   = 1'b0;
                    if (mem_ready) begin
                        ir_en      = 1'b1; // Chốt mã lệnh vào IR
                        next_state = `STATE_ID;
                    end
                end

                // ------------------------------------------------------------
                // Pha 2: ID (Instruction Decode) - Giải mã & đọc rs/rt vào A/B
                // ------------------------------------------------------------
                `STATE_ID: begin
                    ab_en = 1'b1;
                    if (!is_valid_insn) begin
                        set_illegal = 1'b1;
                        next_state  = `STATE_IF;
                    end else begin
                        next_state  = `STATE_EX;
                    end
                end

                // ------------------------------------------------------------
                // Pha 3: EX (Execute) - Tính toán ALU, so sánh hoặc nhảy
                // ------------------------------------------------------------
                `STATE_EX: begin
                    alu_out_en = 1'b1; // Lưu kết quả ALU, cờ Flags và PC+4

                    if (is_syscall) begin
                        set_halt   = 1'b1;
                        next_state = `STATE_IF;
                    end else if (is_j || is_jr) begin
                        next_state = `STATE_IF;
                    end else if (is_jal) begin
                        next_state = `STATE_WB; // Lưu PC+4 vào $ra
                    end else if (is_beq || is_bne) begin
                        alu_op     = `ALU_SUB;
                        alu_src_b  = 1'b0;
                        next_state = `STATE_IF;
                    end else if (is_load) begin
                        alu_op       = `ALU_ADD;
                        alu_src_b    = 1'b1;
                        imm_zero_ext = 1'b0; // Base + SignExt(offset)
                        mar_en       = 1'b1; // Chốt địa chỉ vào reg_addr (MAR)
                        next_state   = `STATE_MEM;
                    end else if (is_store) begin
                        alu_op       = `ALU_ADD;
                        alu_src_b    = 1'b1;
                        imm_zero_ext = 1'b0;
                        mar_en       = 1'b1; // Chốt địa chỉ vào reg_addr (MAR)
                        mbr_en       = 1'b1; // Chốt dữ liệu rt vào reg_data (MBR)
                        mbr_src_mem  = 1'b0;
                        next_state   = `STATE_MEM;
                    end else if (is_lui) begin
                        alu_op       = `ALU_LUI;
                        alu_src_b    = 1'b1;
                        imm_zero_ext = 1'b1;
                        next_state   = `STATE_WB;
                    end else if (is_itype_alu) begin
                        alu_src_b = 1'b1;
                        case (opcode)
                            `OP_ADDI:  begin alu_op = `ALU_ADD;  imm_zero_ext = 1'b0; end
                            `OP_ADDIU: begin alu_op = `ALU_ADD;  imm_zero_ext = 1'b0; end
                            `OP_SLTI:  begin alu_op = `ALU_SLT;  imm_zero_ext = 1'b0; end
                            `OP_SLTIU: begin alu_op = `ALU_SLTU; imm_zero_ext = 1'b0; end
                            `OP_ANDI:  begin alu_op = `ALU_AND;  imm_zero_ext = 1'b1; end
                            `OP_ORI:   begin alu_op = `ALU_OR;   imm_zero_ext = 1'b1; end
                            `OP_XORI:  begin alu_op = `ALU_XOR;  imm_zero_ext = 1'b1; end
                            default:   begin alu_op = `ALU_ADD;  imm_zero_ext = 1'b0; end
                        endcase
                        next_state = `STATE_WB;
                    end else begin
                        // R-type ALU & Shift
                        alu_src_b = 1'b0;
                        shift_var = is_rtype_shift_var;
                        case (funct)
                            `FUNCT_ADD,  `FUNCT_ADDU: alu_op = `ALU_ADD;
                            `FUNCT_SUB,  `FUNCT_SUBU: alu_op = `ALU_SUB;
                            `FUNCT_AND:               alu_op = `ALU_AND;
                            `FUNCT_OR:                alu_op = `ALU_OR;
                            `FUNCT_XOR:               alu_op = `ALU_XOR;
                            `FUNCT_NOR:               alu_op = `ALU_NOR;
                            `FUNCT_SLT:               alu_op = `ALU_SLT;
                            `FUNCT_SLTU:              alu_op = `ALU_SLTU;
                            `FUNCT_SLL,  `FUNCT_SLLV: alu_op = `ALU_SLL;
                            `FUNCT_SRL,  `FUNCT_SRLV: alu_op = `ALU_SRL;
                            `FUNCT_SRA,  `FUNCT_SRAV: alu_op = `ALU_SRA;
                            default:                  alu_op = `ALU_ADD;
                        endcase
                        next_state = `STATE_WB;
                    end
                end

                // ------------------------------------------------------------
                // Pha 4: MEM (Memory Access) - Đọc/ghi từ 32-bit qua MAR & MBR
                // ------------------------------------------------------------
                `STATE_MEM: begin
                    addr_sel = 1'b1; // Phát reg_addr (MAR) ra Address Bus
                    mem_req  = 1'b1;
                    mem_we   = is_store;
                    if (mem_ready) begin
                        if (is_load) begin
                            mbr_en      = 1'b1; // Chốt từ 32-bit đọc về vào reg_data (MBR)
                            mbr_src_mem = 1'b1;
                            next_state  = `STATE_WB;
                        end else begin
                            next_state  = `STATE_IF; // SW kết thúc ngay sau MEM
                        end
                    end
                end

                // ------------------------------------------------------------
                // Pha 5: WB (Write Back) - Ghi kết quả về tập thanh ghi RF
                // ------------------------------------------------------------
                `STATE_WB: begin
                    rf_we = 1'b1;
                    if (is_jal) begin
                        reg_dst = `REGDST_RA;
                        wb_src  = `WB_PC4;
                    end else if (is_load) begin
                        reg_dst = `REGDST_RT;
                        wb_src  = `WB_MEM;
                    end else if (is_rtype_alu || is_rtype_shift_imm || is_rtype_shift_var) begin
                        reg_dst = `REGDST_RD;
                        wb_src  = `WB_ALU;
                    end else begin
                        reg_dst = `REGDST_RT;
                        wb_src  = `WB_ALU;
                    end
                    next_state = `STATE_IF;
                end

                default: begin
                    next_state = `STATE_IF;
                end
            endcase
        end
    end

    // ------------------------------------------------------------------------
    // 4. Điều khiển cập nhật PC (tăng PC+4 ở cuối IF, hoặc nhảy/rẽ nhánh ở EX)
    // ------------------------------------------------------------------------
    always @(*) begin
        pc_en  = 1'b0;
        pc_src = `PCSRC_PLUS4;

        if (!(halted || illegal_insn)) begin
            if (state == `STATE_IF && mem_ready) begin
                pc_en  = 1'b1;
                pc_src = `PCSRC_PLUS4;
            end else if (state == `STATE_EX) begin
                if (is_j || is_jal) begin
                    pc_en  = 1'b1;
                    pc_src = `PCSRC_JUMP;
                end else if (is_jr) begin
                    pc_en  = 1'b1;
                    pc_src = `PCSRC_JR;
                end else if (is_beq && alu_flag_z) begin
                    pc_en  = 1'b1;
                    pc_src = `PCSRC_BRANCH;
                end else if (is_bne && !alu_flag_z) begin
                    pc_en  = 1'b1;
                    pc_src = `PCSRC_BRANCH;
                end
            end
        end
    end

endmodule
