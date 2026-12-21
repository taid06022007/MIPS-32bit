`timescale 1ns/1ps
// ============================================================================
// File: decoder.v
// Chức năng: Giữ lệnh đang chạy trong 1 thanh ghi IR duy nhất (32-bit), rồi
//   cắt các bit của lệnh đó ra thành từng trường để các khối khác dùng.
// LƯU Ý QUAN TRỌNG CHO NGƯỜI MỚI:
//   - Cả file này CHỈ có 1 thanh ghi (Flip-Flop) là ir_out -> mỗi thời điểm
//     CPU chỉ xử lý đúng 1 lệnh (không chạy song song / không có vi lệnh).
//   - Tất cả opcode, rs, rt, rd, shamt, funct, j_addr, imm_* bên dưới đều là
//     dây dẫn nối thẳng (wire) cắt từ ir_out, không tốn thêm thanh ghi.
// ============================================================================

module decoder (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        ir_en,      // Cho phép chốt lệnh mới vào IR ở cuối pha IF
    input  wire [31:0] instr_in,   // Mã lệnh 32-bit đọc từ SRAM
    output reg  [31:0] ir_out,     // Giá trị thanh ghi lệnh IR hiện hành
    output wire [5:0]  opcode,     // [31:26] Mã thao tác chính
    output wire [4:0]  rs,         // [25:21] Thanh ghi nguồn 1
    output wire [4:0]  rt,         // [20:16] Thanh ghi nguồn 2 / đích (I-type)
    output wire [4:0]  rd,         // [15:11] Thanh ghi đích (R-type)
    output wire [4:0]  shamt,      // [10:6]  Số bit dịch hằng (SLL/SRL/SRA)
    output wire [5:0]  funct,      // [5:0]   Mã chức năng mở rộng (R-type)
    output wire [25:0] j_addr,     // [25:0]  Địa chỉ nhảy trực tiếp (J/JAL)
    output wire [31:0] imm_sext,   // Mở rộng dấu 16 -> 32 bit (ADDI/LW/SW/BEQ...)
    output wire [31:0] imm_zext    // Mở rộng 0   16 -> 32 bit (ANDI/ORI/XORI/LUI)
);

    // Thanh ghi lệnh IR — chỉ cập nhật khi khối điều khiển bật ir_en = 1
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ir_out <= 32'h0000_0000;
        end else if (ir_en) begin
            ir_out <= instr_in;
        end
    end

    // Cắt trực tiếp từng cụm bit từ ir_out (chỉ là dây nối, không phải thanh ghi)
    assign opcode   = ir_out[31:26];
    assign rs       = ir_out[25:21];
    assign rt       = ir_out[20:16];
    assign rd       = ir_out[15:11];
    assign shamt    = ir_out[10:6];
    assign funct    = ir_out[5:0];
    assign j_addr   = ir_out[25:0];

    // Mở rộng hằng số 16-bit lên 32-bit:
    //   - imm_sext: chép bit dấu [15] sang 16 bit cao (giữ nguyên số âm/dương)
    //   - imm_zext: điền toàn số 0 vào 16 bit cao (dùng cho ANDI/ORI/XORI/LUI)
    assign imm_sext = {{16{ir_out[15]}}, ir_out[15:0]};
    assign imm_zext = {16'h0000, ir_out[15:0]};

endmodule
