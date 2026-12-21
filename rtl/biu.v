`timescale 1ns/1ps
// ============================================================================
// File: biu.v
// Chức năng: Khối giao tiếp giữa lõi CPU và bộ nhớ ngoài (Bus Interface Unit).
//   Chỉ gồm đúng 2 thanh ghi chốt và nối thẳng ra 3 đường Bus:
//     - reg_addr (MAR): giữ tạm địa chỉ bộ nhớ khi chạy lệnh LW / SW.
//     - reg_data (MBR): giữ tạm dữ liệu sắp ghi (SW) hoặc vừa đọc về (LW).
//     - 3 đường Bus   : Địa chỉ (bus_addr), Dữ liệu (bus_wdata/bus_rdata),
//                       và Điều khiển (bus_req, bus_we, bus_ready).
// ============================================================================

module biu (
    input  wire        clk,
    input  wire        rst_n,

    // Tín hiệu điều khiển từ CU
    input  wire        addr_sel,       // 0: xuất PC (IF), 1: xuất reg_addr (MEM)
    input  wire        mar_en,         // Cho phép nạp địa chỉ mới vào reg_addr
    input  wire        mbr_en,         // Cho phép nạp dữ liệu mới vào reg_data
    input  wire        mbr_src_mem,    // 0: lấy từ CPU (SW), 1: lấy từ Bus (LW)
    input  wire        ctrl_req,       // Yêu cầu đọc / ghi từ CU
    input  wire        ctrl_we,        // 0: đọc, 1: ghi

    // Giao tiếp nội bộ với CPU
    input  wire [31:0] pc_in,          // Địa chỉ lệnh từ PC
    input  wire [31:0] alu_addr_in,    // Địa chỉ dữ liệu từ ALU (rs + offset)
    input  wire [31:0] cpu_wdata_in,   // Dữ liệu ghi từ thanh ghi rt (reg_b_q)
    output wire [31:0] cpu_rdata_out,  // Dữ liệu đọc đưa về pha WB
    output wire [31:0] mar_out,        // Giá trị reg_addr (dễ quan sát sóng)
    output wire        bus_ready_out,  // Báo về CU khi bộ nhớ hoàn tất

    // 3 Bus nối ra SRAM Wrapper
    output wire [31:0] bus_addr,       // Address Bus
    output wire [31:0] bus_wdata,      // Data Bus (ghi)
    input  wire [31:0] bus_rdata,      // Data Bus (đọc)
    output wire        bus_req,        // Control Bus: yêu cầu truy cập
    output wire        bus_we,         // Control Bus: 0=đọc, 1=ghi
    input  wire        bus_ready       // Control Bus: sẵn sàng
);

    reg [31:0] reg_addr; // Thanh ghi giữ địa chỉ bộ nhớ (MAR)
    reg [31:0] reg_data; // Thanh ghi giữ tạm dữ liệu đọc/ghi (MBR)

    // Chốt địa chỉ hoặc dữ liệu khi khối điều khiển bật mar_en / mbr_en
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            reg_addr <= 32'h0000_0000;
            reg_data <= 32'h0000_0000;
        end else begin
            if (mar_en) begin
                reg_addr <= alu_addr_in;
            end
            if (mbr_en) begin
                // mbr_src_mem=1: lấy từ bộ nhớ (LW); =0: lấy từ thanh ghi CPU (SW)
                reg_data <= mbr_src_mem ? bus_rdata : cpu_wdata_in;
            end
        end
    end

    // Nối thẳng ra 3 đường Bus bên ngoài (địa chỉ, dữ liệu, điều khiển)
    assign bus_addr      = addr_sel ? reg_addr : pc_in; // IF dùng PC, MEM dùng reg_addr
    assign bus_wdata     = reg_data;
    assign bus_req       = ctrl_req;
    assign bus_we        = ctrl_we;
    assign bus_ready_out = bus_ready;

    // Trả dữ liệu vừa đọc và địa chỉ MAR về bên trong CPU / để quan sát sóng
    assign cpu_rdata_out = reg_data;
    assign mar_out       = reg_addr;

endmodule
