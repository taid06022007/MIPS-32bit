`timescale 1ns/1ps
module biu (
    input  wire        clk,
    input  wire        rst_n,
    // Tín hiệu điều khiển từ CU
    input  wire        addr_sel,       // 0: xuất PC (IF), 1: xuất reg_addr (MEM)
    input  wire        mar_en,         // Cho phép nạp địa chỉ mới vào reg_addr
    input  wire        mbr_en,         // Cho phép nạp dữ liệu mới vào reg_data
    input  wire        mbr_src_mem,    // 0: lấy từ CPU (SW), 1: lấy từ Bus (LW)
    input  wire        ctrl_req,       // 1 : yêu cầu sử dụng bus từ CU 
    input  wire        ctrl_we,        // 0: đọc, 1: ghi
    // Giao tiếp nội bộ với CPU
    // MAR
    input  wire [31:0] pc_in,          // PC
    input  wire [31:0] alu_addr_in,    // ALU (rs + offset)
    // MBR
    input  wire [31:0] cpu_wdata_in,   // rt (reg_b_q)
    output wire [31:0] cpu_rdata_out,  // Dữ liệu đọc đưa về pha WB
    output wire        bus_ready_out,  // Báo về CU khi bộ nhớ hoàn tất
    //Bus nối ra SRAM Wrapper ( các wire )
    output wire [31:0] bus_addr,       // Address Bus
    output wire [31:0] bus_wdata,      // Data 
    input  wire [31:0] bus_rdata,      // Data Bus
    output wire        bus_req,       
    output wire        bus_we,         
    input  wire        bus_ready       
);  
    // Hai thanh ghi đệm MAR và MBR
    reg [31:0] reg_addr; 
    reg [31:0] reg_data; 
    // Chốt địa chỉ hoặc dữ liệu khi khối điều khiển bật mar_en / mbr_en
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            reg_addr <= 32'h0000_0000;
            reg_data <= 32'h0000_0000;
        end else begin
            // Thanh đệm DFF
            if (mar_en) begin
                reg_addr <= alu_addr_in;
            end
            // Mux đi kèm thanh ghi đệm DFF
            if (mbr_en) begin
                reg_data <= mbr_src_mem ? bus_rdata : cpu_wdata_in;
            end
        end
    end
    // Các wire Bus
    assign bus_addr      = addr_sel ? reg_addr : pc_in; 
    assign bus_wdata     = reg_data;
    assign bus_req       = ctrl_req;
    assign bus_we        = ctrl_we;
    assign bus_ready_out = bus_ready;
    assign cpu_rdata_out = reg_data;
endmodule
