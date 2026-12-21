`timescale 1ns/1ps
// ============================================================================
// File: pc_reg.v
// Chức năng: Thanh ghi PC (Program Counter) — giữ địa chỉ của lệnh cần chạy.
//   - Khi reset (rst_n = 0): quay về địa chỉ bắt đầu RESET_PC (mặc định 0x0).
//   - Khi pc_en = 1        : cập nhật địa chỉ mới (PC+4, địa chỉ nhảy...).
//   - Khi pc_en = 0        : giữ nguyên giá trị cũ.
// ============================================================================

module pc_reg #(
    parameter [31:0] RESET_PC = 32'h0000_0000
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        pc_en,     // Cho phép cập nhật PC (từ Control Unit)
    input  wire [31:0] pc_next,   // Địa chỉ lệnh kế tiếp (PC+4 / Branch / Jump / JR)
    output reg  [31:0] pc_out     // Địa chỉ lệnh hiện tại
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc_out <= RESET_PC;
        end else if (pc_en) begin
            pc_out <= pc_next;
        end
    end

endmodule
