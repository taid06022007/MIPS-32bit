`timescale 1ns/1ps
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
    reg [31:0] regs [1:31];
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 1; i <= 31; i = i + 1) begin
                regs[i] <= 32'h0000_0000;
            end
        end else if (we && (waddr != 5'd0)) begin
            regs[waddr] <= wdata;
        end
    end
    assign rdata1 = (raddr1 == 5'd0) ? 32'h0000_0000 : regs[raddr1];
    assign rdata2 = (raddr2 == 5'd0) ? 32'h0000_0000 : regs[raddr2];

endmodule
