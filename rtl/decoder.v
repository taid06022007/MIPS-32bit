`timescale 1ns/1ps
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
    assign opcode   = ir_out[31:26];
    assign rs       = ir_out[25:21];
    assign rt       = ir_out[20:16];
    assign rd       = ir_out[15:11];
    assign shamt    = ir_out[10:6];
    assign funct    = ir_out[5:0];
    assign j_addr   = ir_out[25:0];
    assign imm_sext = {{16{ir_out[15]}}, ir_out[15:0]};
    assign imm_zext = {16'h0000, ir_out[15:0]};

endmodule
