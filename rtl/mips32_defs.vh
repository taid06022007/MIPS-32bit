// Tách kiến trúc tập lệnh
`ifndef MIPS32_DEFS_VH
`define MIPS32_DEFS_VH
// State diagramm
`define STATE_IF    3'd0   // Instruction Fetch
`define STATE_ID    3'd1   // Instruction Decode
`define STATE_EX    3'd2   // Execute
`define STATE_MEM   3'd3   // Memory Access
`define STATE_WB    3'd4   // Write Back
// Mã opcode [31:26]
`define OP_RTYPE    6'h00  // R type
`define OP_J        6'h02  // j addr
`define OP_JAL      6'h03  // jal addr
`define OP_BEQ      6'h04  // beq rs, rt, off
`define OP_BNE      6'h05  // bne rs, rt, off
`define OP_ADDI     6'h08  // addi  rt, rs, imm 
`define OP_ADDIU    6'h09  // addiu rt, rs, imm 
`define OP_SLTI     6'h0A  // slti  rt, rs, imm (so sánh có dấu)
`define OP_SLTIU    6'h0B  // sltiu rt, rs, imm (mở rộng dấu rồi so sánh không dấu)
`define OP_ANDI     6'h0C  // andi  rt, rs, imm (mở rộng 0)
`define OP_ORI      6'h0D  // ori   rt, rs, imm (mở rộng 0)
`define OP_XORI     6'h0E  // xori  rt, rs, imm (mở rộng 0)
`define OP_LUI      6'h0F  // lui   rt, imm     (nạp 16 bit cao)
`define OP_LW       6'h23  // lw  rt, off(rs)   (đọc 1 từ 32-bit)
`define OP_SW       6'h2B  // sw  rt, off(rs)   (ghi 1 từ 32-bit)
// Với R-Type opcode sẽ giống nhau , khác nhau chỉ ở Function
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
// Mã phép toán gửi vào khối ALU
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
//MUX Address 3to1 phase WB
`define REGDST_RT   2'd0   
`define REGDST_RD   2'd1   
`define REGDST_RA   2'd2   
// MUX Data 3to1 phase WB
`define WB_ALU      2'd0  
`define WB_MEM      2'd1   
`define WB_PC4      2'd2   
// MUX PC phase WB trước IF
`define PCSRC_PLUS4   2'd0 // PC + 4 (mặc định tuần tự)
`define PCSRC_BRANCH  2'd1 // (PC + 4) + (SignExt(imm16) << 2)
`define PCSRC_JUMP    2'd2 // {(PC + 4)[31:28], j_addr, 2'b00}
`define PCSRC_JR      2'd3 // Giá trị thanh ghi rs (từ reg_a_q)
`endif // MIPS32_DEFS_VH
