`timescale 1ns/1ps
// ============================================================================
// File: regfile.v
// Chức năng: Tập 32 thanh ghi dữ liệu 32-bit bên trong CPU ($0 đến $31).
//   - Thanh ghi $0 ($zero) luôn bằng 0 và không bao giờ ghi đè được.
//   - Đọc 2 thanh ghi cùng lúc ngay lập tức (tổ hợp, không cần chờ clock).
//   - Ghi 1 thanh ghi tại cạnh lên clock khi we = 1.
// Lưu ý: Tập thanh ghi chỉ chứa DỮ LIỆU tạm, không chứa mã lệnh chương trình.
// ============================================================================

module regfile (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        we,       // Cho phép ghi (từ CU ở pha WB)
    input  wire [4:0]  raddr1,   // Địa chỉ đọc cổng 1 (rs)
    input  wire [4:0]  raddr2,   // Địa chỉ đọc cổng 2 (rt)
    input  wire [4:0]  waddr,    // Địa chỉ ghi (rt / rd / $ra=31)
    input  wire [31:0] wdata,    // Dữ liệu ghi về
    output wire [31:0] rdata1,   // Dữ liệu đọc cổng 1
    output wire [31:0] rdata2    // Dữ liệu đọc cổng 2
);

    // Chỉ cần lưu 31 thanh ghi $1..$31 bằng Flip-Flop; $0 luôn trả về số 0
    reg [31:0] regs [1:31];
    integer i;

    // Ghi dữ liệu vào thanh ghi đích khi có cạnh lên clock (bỏ qua nếu waddr == 0)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 1; i <= 31; i = i + 1) begin
                regs[i] <= 32'h0000_0000;
            end
        end else if (we && (waddr != 5'd0)) begin
            regs[waddr] <= wdata;
        end
    end

    // Đọc đồng thời 2 thanh ghi nguồn (nếu chỉ số là 0 thì trả về 0 ngay)
    assign rdata1 = (raddr1 == 5'd0) ? 32'h0000_0000 : regs[raddr1];
    assign rdata2 = (raddr2 == 5'd0) ? 32'h0000_0000 : regs[raddr2];

endmodule
