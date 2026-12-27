`timescale 1ns/1ps
`include "mips32_defs.vh"

module alu (
    input  wire [31:0] a,        // Toán hạng A (thường là giá trị thanh ghi rs)
    input  wire [31:0] b,        // Toán hạng B (rt hoặc hằng số Imm 32-bit)
    input  wire [4:0]  shamt,    // Số bit dịch (từ trường shamt hoặc rs[4:0])
    input  wire [3:0]  alu_op,   // Mã phép toán từ Control Unit
    output reg  [31:0] result,   // Kết quả 32-bit
    output wire        flag_z    // Cờ Zero: result == 0 (dùng cho BEQ/BNE)
);

    always @(*) begin
        // Đặt giá trị mặc định ban đầu để tránh sinh bộ nhớ ẩn (latch)
        result = 32'h0000_0000;

        case (alu_op)
            `ALU_ADD:  result = a + b;
            `ALU_SUB:  result = a - b;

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

endmodule
