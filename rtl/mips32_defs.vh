// ============================================================================
// File: mips32_defs.vh
// Chức năng: Chứa toàn bộ các hằng số dùng chung của CPU MIPS 32-bit.
//   - Tên 5 bước của máy trạng thái (IF -> ID -> EX -> MEM -> WB)
//   - Mã nhận diện lệnh (opcode và funct)
//   - Mã phép toán cho ALU
//   - Mã chọn đường cho các bộ MUX (dữ liệu ghi về, thanh ghi đích, PC mới)
// Lưu ý: Phiên bản này chỉ đọc/ghi bộ nhớ theo từ 32-bit (LW và SW).
// ============================================================================

`ifndef MIPS32_DEFS_VH
`define MIPS32_DEFS_VH

// ----------------------------------------------------------------------------
// 1. Năm trạng thái lần lượt xử lý 1 lệnh (tại 1 lúc chỉ chạy 1 lệnh)
// ----------------------------------------------------------------------------
`define STATE_IF    3'd0   // Instruction Fetch: nạp lệnh từ SRAM vào IR, PC <= PC + 4
`define STATE_ID    3'd1   // Instruction Decode: giải mã lệnh, đọc rs/rt vào A/B
`define STATE_EX    3'd2   // Execute: tính ALU, tính địa chỉ hoặc rẽ nhánh/nhảy
`define STATE_MEM   3'd3   // Memory Access: đọc/ghi từ 32-bit SRAM qua reg_addr/reg_data
`define STATE_WB    3'd4   // Write Back: ghi kết quả về thanh ghi đích trong RF

// ----------------------------------------------------------------------------
// 2. Mã Opcode 6-bit [31:26] để biết lệnh thuộc loại nào
// ----------------------------------------------------------------------------
`define OP_RTYPE    6'h00  // Nhóm lệnh R-type (phân biệt chi tiết bằng trường funct)
`define OP_J        6'h02  // j target       (J-type)
`define OP_JAL      6'h03  // jal target     (J-type, lưu PC+4 vào $ra = $31)
`define OP_BEQ      6'h04  // beq rs, rt, off
`define OP_BNE      6'h05  // bne rs, rt, off

`define OP_ADDI     6'h08  // addi  rt, rs, imm (mở rộng dấu)
`define OP_ADDIU    6'h09  // addiu rt, rs, imm (mở rộng dấu, không báo tràn)
`define OP_SLTI     6'h0A  // slti  rt, rs, imm (so sánh có dấu)
`define OP_SLTIU    6'h0B  // sltiu rt, rs, imm (mở rộng dấu rồi so sánh không dấu)
`define OP_ANDI     6'h0C  // andi  rt, rs, imm (mở rộng 0)
`define OP_ORI      6'h0D  // ori   rt, rs, imm (mở rộng 0)
`define OP_XORI     6'h0E  // xori  rt, rs, imm (mở rộng 0)
`define OP_LUI      6'h0F  // lui   rt, imm     (nạp 16 bit cao)

`define OP_LW       6'h23  // lw  rt, off(rs)   (đọc 1 từ 32-bit)
`define OP_SW       6'h2B  // sw  rt, off(rs)   (ghi 1 từ 32-bit)

// ----------------------------------------------------------------------------
// 3. Mã Funct 6-bit [5:0] cho lệnh R-type (opcode = 0x00)
// ----------------------------------------------------------------------------
`define FUNCT_SLL     6'h00  // sll  rd, rt, shamt
`define FUNCT_SRL     6'h02  // srl  rd, rt, shamt
`define FUNCT_SRA     6'h03  // sra  rd, rt, shamt
`define FUNCT_SLLV    6'h04  // sllv rd, rt, rs
`define FUNCT_SRLV    6'h06  // srlv rd, rt, rs
`define FUNCT_SRAV    6'h07  // srav rd, rt, rs
`define FUNCT_JR      6'h08  // jr   rs
`define FUNCT_SYSCALL 6'h0C  // syscall (trong lõi học thuật: dùng để dừng chương trình)

`define FUNCT_ADD     6'h20  // add  rd, rs, rt
`define FUNCT_ADDU    6'h21  // addu rd, rs, rt
`define FUNCT_SUB     6'h22  // sub  rd, rs, rt
`define FUNCT_SUBU    6'h23  // subu rd, rs, rt
`define FUNCT_AND     6'h24  // and  rd, rs, rt
`define FUNCT_OR      6'h25  // or   rd, rs, rt
`define FUNCT_XOR     6'h26  // xor  rd, rs, rt
`define FUNCT_NOR     6'h27  // nor  rd, rs, rt
`define FUNCT_SLT     6'h2A  // slt  rd, rs, rt
`define FUNCT_SLTU    6'h2B  // sltu rd, rs, rt

// ----------------------------------------------------------------------------
// 4. Mã phép toán gửi vào khối ALU (4 bit -> tối đa 16 phép)
// ----------------------------------------------------------------------------
`define ALU_ADD     4'd0
`define ALU_SUB     4'd1
`define ALU_AND     4'd2
`define ALU_OR      4'd3
`define ALU_XOR     4'd4
`define ALU_NOR     4'd5
`define ALU_SLT     4'd6
`define ALU_SLTU    4'd7
`define ALU_SLL     4'd8
`define ALU_SRL     4'd9
`define ALU_SRA     4'd10
`define ALU_LUI     4'd11

// ----------------------------------------------------------------------------
// 5. Tín hiệu chọn MUX cho Datapath
// ----------------------------------------------------------------------------
// Chọn thanh ghi đích ghi về Register File (waddr)
`define REGDST_RT   2'd0   // I-type ALU, LUI, LW -> ghi vào rt [20:16]
`define REGDST_RD   2'd1   // R-type ALU/Shift    -> ghi vào rd [15:11]
`define REGDST_RA   2'd2   // JAL                 -> ghi vào $ra ($31)

// Chọn nguồn dữ liệu ghi về Register File (wdata)
`define WB_ALU      2'd0   // Kết quả từ thanh ghi alu_out_q
`define WB_MEM      2'd1   // Dữ liệu đọc từ SRAM qua reg_data (MBR)
`define WB_PC4      2'd2   // Địa chỉ trả về PC+4 (lệnh JAL)

// Chọn nguồn địa chỉ lệnh kế tiếp (pc_next)
`define PCSRC_PLUS4   2'd0 // PC + 4 (mặc định tuần tự)
`define PCSRC_BRANCH  2'd1 // (PC + 4) + (SignExt(imm16) << 2)
`define PCSRC_JUMP    2'd2 // {(PC + 4)[31:28], j_addr, 2'b00}
`define PCSRC_JR      2'd3 // Giá trị thanh ghi rs (từ reg_a_q)

`endif // MIPS32_DEFS_VH
