`timescale 1ns/1ps
module sram_wrapper_1kb (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        mem_req,
    input  wire        mem_we,
    input  wire [31:0] mem_addr,    // Địa chỉ byte (dùng bit [9:2] chọn 1 trong 256 từ)
    input  wire [31:0] mem_wdata,
    output wire [31:0] mem_rdata,
    output reg         mem_ready    // Lên 1 đúng 1 chu kỳ sau khi phát yêu cầu
);

    wire [7:0] word_addr = mem_addr[9:2];
    wire       issue_req = rst_n & mem_req & ~mem_ready;

    // Đưa tín hiệu mem_ready lên 1 đúng 1 chu kỳ sau khi nhận yêu cầu từ CPU
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_ready <= 1'b0;
        end else begin
            mem_ready <= issue_req;
        end
    end

`ifdef USE_SRAM_MACRO
    wire [31:0] macro_rdata;
    wire [7:0]  unused_dout1_b0, unused_dout1_b1, unused_dout1_b2, unused_dout1_b3;
    wire rd_en = issue_req & ~mem_we;
    wire wr_en = issue_req &  mem_we;
    wire csb   = ~(rd_en | wr_en);
    wire web   = ~wr_en;

    // Bank 0: Byte [7:0]
    dpram_1rw_1r_256x8 u_bank0 (
        .clk0  (clk),
        .csb0  (csb),
        .web0  (web),
        .addr0 (word_addr),
        .din0  (mem_wdata[7:0]),
        .dout0 (macro_rdata[7:0]),
        .clk1  (clk),
        .csb1  (1'b1),
        .addr1 (8'd0),
        .dout1 (unused_dout1_b0)
    );

    // Bank 1: Byte [15:8]
    dpram_1rw_1r_256x8 u_bank1 (
        .clk0  (clk),
        .csb0  (csb),
        .web0  (web),
        .addr0 (word_addr),
        .din0  (mem_wdata[15:8]),
        .dout0 (macro_rdata[15:8]),
        .clk1  (clk),
        .csb1  (1'b1),
        .addr1 (8'd0),
        .dout1 (unused_dout1_b1)
    );

    // Bank 2: Byte [23:16]
    dpram_1rw_1r_256x8 u_bank2 (
        .clk0  (clk),
        .csb0  (csb),
        .web0  (web),
        .addr0 (word_addr),
        .din0  (mem_wdata[23:16]),
        .dout0 (macro_rdata[23:16]),
        .clk1  (clk),
        .csb1  (1'b1),
        .addr1 (8'd0),
        .dout1 (unused_dout1_b2)
    );

    // Bank 3: Byte [31:24]
    dpram_1rw_1r_256x8 u_bank3 (
        .clk0  (clk),
        .csb0  (csb),
        .web0  (web),
        .addr0 (word_addr),
        .din0  (mem_wdata[31:24]),
        .dout0 (macro_rdata[31:24]),
        .clk1  (clk),
        .csb1  (1'b1),
        .addr1 (8'd0),
        .dout1 (unused_dout1_b3)
    );

`ifdef SYNTHESIS
    assign mem_rdata = macro_rdata;
`else
    // Tránh race condition tại đúng cạnh lên clock khi OpenRAM xóa dout0 về 'x'
    assign #0.1 mem_rdata = macro_rdata;
`endif

`else
    // Chế độ Behavioral RAM (tương đương chính xác từng chu kỳ với Macro thật)
    reg [31:0] mem [0:255];
    reg [31:0] rdata_q;

    always @(posedge clk) begin
        if (issue_req) begin
            if (mem_we) begin
                mem[word_addr] <= mem_wdata;
            end else begin
                rdata_q <= mem[word_addr];
            end
        end
    end

    assign mem_rdata = rdata_q;
`endif

endmodule
