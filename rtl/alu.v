`timescale 1ns/1ps
// ============================================================================
// File: alu.v
// Chức năng: Bộ tính toán chính của CPU (cộng, trừ, logic, so sánh, dịch bit)
//   và tạo 4 cờ báo trạng thái:
//     - flag_z (Zero)     : kết quả bằng 0 (dùng để kiểm tra BEQ / BNE)
//     - flag_n (Negative) : kết quả âm (bit dấu cao nhất = 1)
//     - flag_c (Carry)    : có nhớ ra ngoài 32 bit (cộng/trừ không dấu)
//     - flag_v (Overflow) : tràn số có dấu bù 2
// Lưu ý MIPS32: Các lệnh dịch bit sẽ dịch đầu vào b (rt), không phải a (rs).
// ============================================================================

`include "mips32_defs.vh"

module alu (
    input  wire [31:0] a,        // Toán hạng A (thường là giá trị thanh ghi rs)
    input  wire [31:0] b,        // Toán hạng B (rt hoặc hằng số Imm 32-bit)
    input  wire [4:0]  shamt,    // Số bit dịch (từ trường shamt hoặc rs[4:0])
    input  wire [3:0]  alu_op,   // Mã phép toán từ Control Unit
    output reg  [31:0] result,   // Kết quả 32-bit
    output wire        flag_z,   // Cờ Zero: result == 0 (dùng cho BEQ/BNE)
    output wire        flag_n,   // Cờ Negative (Sign): result[31]
    output reg         flag_c,   // Cờ Carry (cộng/trừ không dấu)
    output reg         flag_v    // Cờ Overflow (tràn số bù 2 có dấu)
);

    reg [32:0] sum33;
    reg [32:0] diff33;

    always @(*) begin
        // Đặt giá trị mặc định ban đầu để tránh sinh bộ nhớ ẩn (latch)
        result = 32'h0000_0000;
        flag_c = 1'b0;
        flag_v = 1'b0;
        sum33  = 33'd0;
        diff33 = 33'd0;

        case (alu_op)
            `ALU_ADD: begin
                // Mở rộng lên 33 bit để bit [32] bắt được cờ nhớ (Carry)
                sum33  = {1'b0, a} + {1'b0, b};
                result = sum33[31:0];
                flag_c = sum33[32];
                // Hai số cùng dấu cộng lại ra khác dấu -> tràn số có dấu
                flag_v = (a[31] == b[31]) && (result[31] != a[31]);
            end

            `ALU_SUB: begin
                // Phép trừ làm bằng cộng bù 2: a - b = a + (~b) + 1
                diff33 = {1'b0, a} + {1'b0, ~b} + 33'd1;
                result = diff33[31:0];
                flag_c = diff33[32]; // C=1 nghĩa là a >= b (không phải mượn)
                flag_v = (a[31] != b[31]) && (result[31] != a[31]);
            end

            `ALU_AND:  result = a & b;
            `ALU_OR:   result = a | b;
            `ALU_XOR:  result = a ^ b;
            `ALU_NOR:  result = ~(a | b);

            // So sánh trả về 1 nếu đúng, 0 nếu sai (SLT có dấu, SLTU không dấu)
            `ALU_SLT:  result = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;
            `ALU_SLTU: result = (a < b) ? 32'd1 : 32'd0;

            // Dịch bit 1 lần duy nhất (Barrel Shifter), dịch đầu vào b (rt)
            `ALU_SLL:  result = b << shamt;
            `ALU_SRL:  result = b >> shamt;
            `ALU_SRA:  result = $signed(b) >>> shamt;

            // Đưa 16 bit thấp của hằng số lên 16 bit cao (lệnh LUI)
            `ALU_LUI:  result = {b[15:0], 16'h0000};

            default:   result = 32'h0000_0000;
        endcase
    end

    assign flag_z = (result == 32'h0000_0000);
    assign flag_n = result[31];

endmodule
