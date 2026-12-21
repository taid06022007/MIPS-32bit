`timescale 1ns/1ps
// ============================================================================
// File: tb_mips32_soc.v
// Chức năng: Chương trình kiểm tra tự động cho toàn bộ hệ thống CPU + SRAM.
//   Chạy được ở cả 2 chế độ:
//     - Mặc định        : dùng RAM giả lập (Behavioral).
//     - -DUSE_SRAM_MACRO: dùng 4 khối SRAM Macro OpenRAM thật.
//   Tự nạp chương trình mẫu vào bộ nhớ, cho CPU chạy đến SYSCALL rồi so khớp
//   tất cả 32 thanh ghi và các ô nhớ kết quả.
// ============================================================================

`include "mips32_defs.vh"

module tb_mips32_soc;

    reg         clk;
    reg         rst_n;
    wire        halted;
    wire        illegal_insn;
    wire [2:0]  dbg_state;
    wire [31:0] dbg_pc;
    wire [31:0] dbg_ir;
    wire [3:0]  dbg_flags;

    // Tạo xung clock chu kỳ 20 ns (đủ dư thời gian cho độ trễ 3 ns của OpenRAM)
    initial clk = 1'b0;
    always #10 clk = ~clk;

    mips32_soc_top dut (
        .clk          (clk),
        .rst_n        (rst_n),
        .halted       (halted),
        .illegal_insn (illegal_insn),
        .dbg_state    (dbg_state),
        .dbg_pc       (dbg_pc),
        .dbg_ir       (dbg_ir),
        .dbg_flags    (dbg_flags)
    );

    // ------------------------------------------------------------------------
    // Hàm mã hóa lệnh MIPS32 (R / I / J)
    // ------------------------------------------------------------------------
    function [31:0] enc_r;
        input [4:0] rs, rt, rd, shamt;
        input [5:0] funct;
        begin
            enc_r = {`OP_RTYPE, rs, rt, rd, shamt, funct};
        end
    endfunction

    function [31:0] enc_i;
        input [5:0]  op;
        input [4:0]  rs, rt;
        input [15:0] imm;
        begin
            enc_i = {op, rs, rt, imm};
        end
    endfunction

    function [31:0] enc_j;
        input [5:0]  op;
        input [31:0] target_byte_addr;
        begin
            enc_j = {op, target_byte_addr[27:2]};
        end
    endfunction

    // ------------------------------------------------------------------------
    // Tác vụ nạp / đọc 1 từ 32-bit trong SRAM (tương thích cả 2 chế độ)
    // ------------------------------------------------------------------------
    task write_sram_word;
        input integer idx;
        input [31:0]  data;
        begin
`ifdef USE_SRAM_MACRO
            dut.u_sram.u_bank0.mem[idx] = data[7:0];
            dut.u_sram.u_bank1.mem[idx] = data[15:8];
            dut.u_sram.u_bank2.mem[idx] = data[23:16];
            dut.u_sram.u_bank3.mem[idx] = data[31:24];
`else
            dut.u_sram.mem[idx] = data;
`endif
        end
    endtask

    function [31:0] read_sram_word;
        input integer idx;
        begin
`ifdef USE_SRAM_MACRO
            read_sram_word = {dut.u_sram.u_bank3.mem[idx],
                              dut.u_sram.u_bank2.mem[idx],
                              dut.u_sram.u_bank1.mem[idx],
                              dut.u_sram.u_bank0.mem[idx]};
`else
            read_sram_word = dut.u_sram.mem[idx];
`endif
        end
    endfunction

    integer errors;
    integer cycles;
    integer k;

    task check_reg;
        input integer reg_num;
        input [31:0]  expected;
        reg   [31:0]  actual;
        begin
            actual = (reg_num == 0) ? 32'd0 : dut.u_core.u_regfile.regs[reg_num];
            if (actual !== expected) begin
                $display("FAIL REG $%0d: got 0x%08h, expected 0x%08h", reg_num, actual, expected);
                errors = errors + 1;
            end
        end
    endtask

    task check_mem;
        input integer word_idx;
        input [31:0]  expected;
        reg   [31:0]  actual;
        begin
            actual = read_sram_word(word_idx);
            if (actual !== expected) begin
                $display("FAIL MEM[0x%03h]: got 0x%08h, expected 0x%08h", word_idx * 4, actual, expected);
                errors = errors + 1;
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Khởi tạo VCD (tùy chọn khi định nghĩa DUMP_VCD)
    // ------------------------------------------------------------------------
`ifdef DUMP_VCD
    initial begin
        $dumpfile(`DUMP_VCD);
        $dumpvars(0, tb_mips32_soc);
    end
`endif

    // ------------------------------------------------------------------------
    // Nạp chương trình kiểm tra và thực thi
    // ------------------------------------------------------------------------
    initial begin
        errors = 0;
        cycles = 0;
        rst_n  = 1'b0;

        // Xóa sạch toàn bộ 256 từ SRAM (1 KB)
        for (k = 0; k < 256; k = k + 1) begin
            write_sram_word(k, 32'h0000_0000);
        end

        // --- Nhóm 1: $zero bất biến, ALU & Logic ---
        write_sram_word(0,  enc_i(`OP_ADDI,  0,  0, 16'd123));            // addi  $0, $0, 123  ($0=0)
        write_sram_word(1,  enc_i(`OP_ADDI,  0,  1, 16'd15));             // addi  $1, $0, 15   ($1=15)
        write_sram_word(2,  enc_i(`OP_ADDI,  0,  2, -16'sd5));            // addi  $2, $0, -5   ($2=0xFFFFFFFB)
        write_sram_word(3,  enc_i(`OP_ADDIU, 0,  3, -16'sd1));            // addiu $3, $0, -1   ($3=0xFFFFFFFF)
        write_sram_word(4,  enc_r(1,  2,  4, 0, `FUNCT_ADD));             // add   $4, $1, $2   ($4=10)
        write_sram_word(5,  enc_r(4,  1,  5, 0, `FUNCT_ADDU));            // addu  $5, $4, $1   ($5=25)
        write_sram_word(6,  enc_r(1,  2,  6, 0, `FUNCT_SUB));             // sub   $6, $1, $2   ($6=20)
        write_sram_word(7,  enc_r(2,  1,  7, 0, `FUNCT_SUBU));            // subu  $7, $2, $1   ($7=-20=0xFFFFFFEC)
        write_sram_word(8,  enc_r(1,  3,  8, 0, `FUNCT_AND));             // and   $8, $1, $3   ($8=15)
        write_sram_word(9,  enc_r(1,  2,  9, 0, `FUNCT_OR));              // or    $9, $1, $2   ($9=0xFFFFFFFF)
        write_sram_word(10, enc_r(1,  3, 10, 0, `FUNCT_XOR));             // xor   $10,$1, $3   ($10=0xFFFFFFF0)
        write_sram_word(11, enc_r(1,  0, 11, 0, `FUNCT_NOR));             // nor   $11,$1, $0   ($11=0xFFFFFFF0)

        // --- Nhóm 2: Immediate logic (Zero-Extend) & LUI ---
        write_sram_word(12, enc_i(`OP_ANDI,  3, 12, 16'hF00F));           // andi  $12,$3, 0xF00F
        write_sram_word(13, enc_i(`OP_ORI,   0, 13, 16'hF00F));           // ori   $13,$0, 0xF00F
        write_sram_word(14, enc_i(`OP_XORI,  3, 14, 16'hF00F));           // xori  $14,$3, 0xF00F
        write_sram_word(15, enc_i(`OP_LUI,   0, 15, 16'h1234));           // lui   $15,0x1234
        write_sram_word(16, enc_i(`OP_ORI,  15, 15, 16'h5678));           // ori   $15,$15,0x5678

        // --- Nhóm 3: So sánh có dấu & không dấu ---
        write_sram_word(17, enc_r(2,  1, 16, 0, `FUNCT_SLT));             // slt   $16,$2, $1   (1)
        write_sram_word(18, enc_r(2,  1, 17, 0, `FUNCT_SLTU));            // sltu  $17,$2, $1   (0)
        write_sram_word(19, enc_i(`OP_SLTI,  2, 18, 16'd0));              // slti  $18,$2, 0    (1)
        write_sram_word(20, enc_i(`OP_SLTIU, 1, 19, -16'sd1));            // sltiu $19,$1, -1   (1)

        // --- Nhóm 4: Dịch bit cố định & biến (dịch toán hạng rt!) ---
        write_sram_word(21, enc_r(0,  1, 20, 4, `FUNCT_SLL));             // sll   $20,$1, 4    (0xF0)
        write_sram_word(22, enc_r(0,  3, 21, 28,`FUNCT_SRL));             // srl   $21,$3, 28   (0x0F)
        write_sram_word(23, enc_r(0,  7, 22, 2, `FUNCT_SRA));             // sra   $22,$7, 2    (-5)
        write_sram_word(24, enc_i(`OP_ADDI,  0, 23, 16'd4));              // addi  $23,$0, 4
        write_sram_word(25, enc_r(23, 1, 24, 0, `FUNCT_SLLV));            // sllv  $24,$1, $23  (0xF0)
        write_sram_word(26, enc_r(23, 3, 25, 0, `FUNCT_SRLV));            // srlv  $25,$3, $23  (0x0FFFFFFF)
        write_sram_word(27, enc_r(23, 2, 26, 0, `FUNCT_SRAV));            // srav  $26,$2, $23  (-1)

        // --- Nhóm 5: Vòng lặp tổng 1..10 = 55, ghi mảng tại 0x0200..0x0224 ---
        write_sram_word(28, enc_i(`OP_ADDI,  0, 28, 16'h0200));           // $28 = base 0x0200
        write_sram_word(29, enc_i(`OP_ADDI,  0, 27, 16'd0));              // $27 = sum = 0
        write_sram_word(30, enc_i(`OP_ADDI,  0, 30, 16'd1));              // $30 = i = 1
        write_sram_word(31, enc_i(`OP_SW,   28, 30, 16'd0));              // loop: sw $30, 0($28)
        write_sram_word(32, enc_r(27, 30, 27, 0, `FUNCT_ADD));            // sum += i
        write_sram_word(33, enc_i(`OP_ADDI, 28, 28, 16'd4));              // base += 4
        write_sram_word(34, enc_i(`OP_ADDI, 30, 30, 16'd1));              // i += 1
        write_sram_word(35, enc_i(`OP_SLTI, 30, 29, 16'd11));             // $29 = (i < 11)
        write_sram_word(36, enc_i(`OP_BNE,  29,  0, -16'sd6));            // bne $29, $0, loop(31)

        // Kiểm tra BEQ (không nhảy & có nhảy) + J
        write_sram_word(37, enc_i(`OP_BEQ,  30,  0, 16'd2));              // không nhảy ($30=11 != 0)
        write_sram_word(38, enc_i(`OP_BEQ,  29,  0, 16'd2));              // nhảy tới word 41 ($29=0)
        write_sram_word(39, enc_i(`OP_ADDI,  0, 27, 16'd999));            // bị bỏ qua
        write_sram_word(40, enc_i(`OP_ADDI,  0, 27, 16'd999));            // bị bỏ qua
        write_sram_word(41, enc_j(`OP_J,    44 * 4));                     // j word 44
        write_sram_word(42, enc_i(`OP_ADDI,  0, 27, 16'd888));            // bị bỏ qua
        write_sram_word(43, enc_i(`OP_ADDI,  0, 27, 16'd888));            // bị bỏ qua
        write_sram_word(44, enc_i(`OP_LW,    0, 30, 16'h0224));           // lw $30, 0x0224($0) (10)
        write_sram_word(45, enc_i(`OP_SW,    0, 27, 16'h0230));           // mem[0x0230] = 55
        write_sram_word(46, enc_i(`OP_SW,    0, 30, 16'h0234));           // mem[0x0234] = 10

        // --- Nhóm 6: Gọi hàm con & Ngăn xếp ($sp = 0x03FC, JAL, JR $ra) ---
        write_sram_word(47, enc_i(`OP_ADDI,  0, 29, 16'h03FC));           // $sp = 0x03FC
        write_sram_word(48, enc_i(`OP_ADDI,  0, 28, 16'd40));             // arg = 40
        write_sram_word(49, enc_j(`OP_JAL,  54 * 4));                     // jal func(54); $ra = 0x00C8
        write_sram_word(50, enc_i(`OP_SW,    0, 30, 16'h0300));           // mem[0x0300] = 95
        write_sram_word(51, enc_i(`OP_ADDI, 30, 30, 16'd100));            // $30 = 195
        write_sram_word(52, enc_r(0, 0, 0, 0, `FUNCT_SYSCALL));           // halt!
        write_sram_word(53, enc_i(`OP_ADDI,  0, 30, 16'd777));            // bị bỏ qua

        // Hàm con tại word 54: trả về $28 + $27 = 40 + 55 = 95 vào $30
        write_sram_word(54, enc_i(`OP_ADDI, 29, 29, -16'sd4));            // $sp -= 4
        write_sram_word(55, enc_i(`OP_SW,   29, 31, 16'd0));              // lưu $ra lên stack
        write_sram_word(56, enc_r(28, 27, 30, 0, `FUNCT_ADD));            // $30 = $28 + $27
        write_sram_word(57, enc_i(`OP_LW,   29, 31, 16'd0));              // khôi phục $ra
        write_sram_word(58, enc_i(`OP_ADDI, 29, 29, 16'd4));              // $sp += 4
        write_sram_word(59, enc_r(31, 0, 0, 0, `FUNCT_JR));               // jr $ra -> word 50

        // Giữ reset trong 3 chu kỳ
        repeat (3) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        // Chờ tới khi halted hoặc timeout
        while (!halted && !illegal_insn && (cycles < 2000)) begin
            @(posedge clk);
            cycles = cycles + 1;
        end

        if (illegal_insn) begin
            $display("FAIL: CPU raised illegal_insn at PC=0x%08h IR=0x%08h", dbg_pc, dbg_ir);
            errors = errors + 1;
        end
        if (!halted) begin
            $display("FAIL: Simulation timeout after %0d cycles (PC=0x%08h state=%0d)", cycles, dbg_pc, dbg_state);
            errors = errors + 1;
        end

        // Kiểm tra toàn bộ 32 thanh ghi
        check_reg(0,  32'h0000_0000);
        check_reg(1,  32'd15);
        check_reg(2,  32'hFFFF_FFFB);
        check_reg(3,  32'hFFFF_FFFF);
        check_reg(4,  32'd10);
        check_reg(5,  32'd25);
        check_reg(6,  32'd20);
        check_reg(7,  32'hFFFF_FFEC);
        check_reg(8,  32'd15);
        check_reg(9,  32'hFFFF_FFFF);
        check_reg(10, 32'hFFFF_FFF0);
        check_reg(11, 32'hFFFF_FFF0);
        check_reg(12, 32'h0000_F00F);
        check_reg(13, 32'h0000_F00F);
        check_reg(14, 32'hFFFF_0FF0);
        check_reg(15, 32'h1234_5678);
        check_reg(16, 32'd1);
        check_reg(17, 32'd0);
        check_reg(18, 32'd1);
        check_reg(19, 32'd1);
        check_reg(20, 32'h0000_00F0);
        check_reg(21, 32'h0000_000F);
        check_reg(22, 32'hFFFF_FFFB);
        check_reg(23, 32'd4);
        check_reg(24, 32'h0000_00F0);
        check_reg(25, 32'h0FFF_FFFF);
        check_reg(26, 32'hFFFF_FFFF);
        check_reg(27, 32'd55);
        check_reg(28, 32'd40);
        check_reg(29, 32'h0000_03FC);
        check_reg(30, 32'd195);
        check_reg(31, 32'h0000_00C8);

        // Kiểm tra mảng 1..10 trong SRAM
        for (k = 0; k < 10; k = k + 1) begin
            check_mem(128 + k, k + 1);
        end
        check_mem(140, 32'd55);          // 0x0230: sum 1..10
        check_mem(141, 32'd10);          // 0x0234: array[9]

        // Kiểm tra stack & kết quả hàm con
        check_mem(254, 32'h0000_00C8);   // 0x03F8 ($ra đã cất trên stack)
        check_mem(192, 32'd95);          // 0x0300 (kết quả 40 + 55)

        if (errors == 0) begin
`ifdef USE_SRAM_MACRO
            $display("ALL MIPS32 EDU TESTS PASSED (0 errors, mode=USE_SRAM_MACRO, cycles=%0d)", cycles);
`else
            $display("ALL MIPS32 EDU TESTS PASSED (0 errors, mode=BEHAVIORAL, cycles=%0d)", cycles);
`endif
        end else begin
            $display("MIPS32 EDU TESTS FAILED (%0d errors, cycles=%0d)", errors, cycles);
            $fatal(1, "Simulation failed");
        end

        $finish;
    end

endmodule
