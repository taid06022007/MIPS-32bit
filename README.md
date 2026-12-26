# MIPS 32-bit Multi-Cycle CPU (Verilog-2001)

Dự án thiết kế lõi vi xử lý **MIPS 32-bit** kiến trúc **Multi-Cycle** (thực thi tuần tự 1 lệnh tại một thời điểm qua FSM 5 trạng thái `IF → ID → EX → MEM → WB`), viết bằng **Verilog-2001** thuần, hỗ trợ **32 lệnh rút gọn** (word-only `LW`/`SW`) và **18 tín hiệu điều khiển**.

Bộ nhớ chính **1 KB (`256 × 32-bit`, Von Neumann)** được đóng gói trong [`sram_wrapper_1kb.v`](rtl/sram_wrapper_1kb.v), chuyển đổi linh hoạt giữa Behavioral RAM và **4 khối OpenRAM SRAM Macro `dpram_1rw_1r_256x8`** ghép song song. Dự án kèm sẵn thư viện chuẩn **SkyWater 130nm** (`pdk_sky130nm/`) để phục vụ tổng hợp logic bằng Yosys.

---

## Tài liệu & Sơ đồ thiết kế

- **[`mips32_soc_architecture.drawio`](mips32_soc_architecture.drawio)** — Sơ đồ kiến trúc SoC đầy đủ gồm 2 trang *(mở bằng draw.io Desktop, extension Draw.io Integration hoặc https://app.diagrams.net)*:
  - *Trang 1 (`1. SoC Datapath & Buffers`):* 6 khối chức năng, 8 MUX, các thanh ghi đệm, 3 Bus bộ nhớ và 18 tín hiệu điều khiển.
  - *Trang 2 (`2. Control Map by State`):* cây phân phối 18 tín hiệu điều khiển từ `u_ctrl` theo 5 pha FSM (`IF / ID / EX / MEM / WB`).
- **[`README_ISA.md`](README_ISA.md)** — Đặc tả chi tiết **32 lệnh** hỗ trợ phân tích trực tiếp từ RTL (`opcode`, `funct`, `ALU_OP`, ma trận tín hiệu điều khiển, lưu ý phần cứng & ví dụ mã hóa 32-bit).

---

## Cấu trúc thư mục

```text
.
├── README.md                                # Giới thiệu tổng quan dự án
├── README_ISA.md                            # Đặc tả tập lệnh (ISA) & ma trận điều khiển từ RTL
├── mips32_soc_architecture.drawio           # Sơ đồ khối SoC, MUX, bộ đệm & Control Map (2 trang)
├── .gitignore                               # Bỏ qua file tạm, sóng mô phỏng & ghi chú cá nhân
├── rtl/                                     # Mã nguồn Verilog-2001 các khối CPU & SRAM Wrapper
│   ├── mips32_defs.vh                       # Hằng số FSM, opcode, funct, ALU, MUX
│   ├── pc_reg.v                             # Thanh ghi bộ đếm chương trình (PC)
│   ├── decoder.v                            # Thanh ghi lệnh (IR) & tách trường bit
│   ├── regfile.v                            # Tập thanh ghi 32 x 32-bit ($0 luôn bằng 0)
│   ├── alu.v                                # ALU, dịch bit Barrel Shifter & 4 cờ Z/N/C/V
│   ├── control_fsm.v                        # Khối điều khiển nối cứng (FSM 5 trạng thái)
│   ├── biu.v                                # Giao diện Bus: reg_addr (MAR), reg_data (MBR)
│   ├── mips32_core.v                        # Lõi CPU ghép 6 khối con & thanh ghi đệm
│   ├── sram_wrapper_1kb.v                   # Wrapper 1 KB ghép 4 macro 256x8
│   └── mips32_soc_top.v                     # Top-level nối CPU với bộ nhớ 1 KB
├── sram_macros/                             # OpenRAM SRAM Macro (FreePDK45)
│   ├── dpram_1rw_1r_256x8.v
│   └── dpram_1rw_1r_256x8_TT_1p0V_25C.lib
├── pdk_sky130nm/                            # Thư viện standard cell SkyWater 130nm (HD)
│   ├── primitives.v
│   ├── sky130_fd_sc_hd.v
│   └── sky130_fd_sc_hd__tt_025C_1v80.lib
└── tb/
    └── tb_mips32_soc.v                      # Testbench tự kiểm tra 32 thanh ghi & ô nhớ
```

---

## Kiến trúc tổng quan

- **Lõi CPU ([`rtl/mips32_core.v`](rtl/mips32_core.v)):** kết nối 6 module con (`pc_reg`, `decoder`, `regfile`, `alu`, `control_fsm`, `biu`), 4 thanh ghi đệm liên pha (`reg_a_q`, `reg_b_q`, `alu_out_q`, `pc_link_q`) và `MAR`/`MBR` trong [`rtl/biu.v`](rtl/biu.v) — xem chi tiết đường dây tại [`mips32_soc_architecture.drawio`](mips32_soc_architecture.drawio).
- **Tập lệnh (ISA):** **32 lệnh** (`18 R-type + 12 I-type + 2 J-type`), word-only 32-bit, không có branch delay slot — xem đầy đủ tại [`README_ISA.md`](README_ISA.md).
- **Số chu kỳ thực thi** *(SRAM trễ 1 nhịp nên `IF` và `MEM` mất 2 chu kỳ)*:
  - **4 chu kỳ:** `J`, `JR`, `BEQ`, `BNE`, `SYSCALL`
  - **5 chu kỳ:** R-type ALU/Shift, I-type ALU, `LUI`, `JAL`
  - **6 chu kỳ:** `SW`
  - **7 chu kỳ:** `LW`
- **Giao diện ngoài tối giản ([`rtl/mips32_soc_top.v`](rtl/mips32_soc_top.v)):** `clk`, `rst_n` (input) và `halted`, `illegal_insn` (output); đã lược bỏ các cổng `dbg_*`.

---

## Chạy nhanh mô phỏng & tổng hợp

```bash
# 1. Mô phỏng Behavioral RAM (pass: 0 errors, cycles=549)
iverilog -g2001 -Wall -I rtl -o mips32_behav.vvp \
  rtl/pc_reg.v rtl/decoder.v rtl/regfile.v rtl/alu.v \
  rtl/control_fsm.v rtl/biu.v rtl/mips32_core.v \
  rtl/sram_wrapper_1kb.v rtl/mips32_soc_top.v tb/tb_mips32_soc.v
vvp mips32_behav.vvp

# 2. Mô phỏng với 4 khối OpenRAM SRAM Macro thật (pass: 0 errors, cycles=549)
iverilog -g2001 -Wall -DUSE_SRAM_MACRO -I rtl -o mips32_macro.vvp \
  sram_macros/dpram_1rw_1r_256x8.v \
  rtl/pc_reg.v rtl/decoder.v rtl/regfile.v rtl/alu.v \
  rtl/control_fsm.v rtl/biu.v rtl/mips32_core.v \
  rtl/sram_wrapper_1kb.v rtl/mips32_soc_top.v tb/tb_mips32_soc.v
vvp mips32_macro.vvp

# 3. Tổng hợp lõi mips32_core lên SkyWater 130nm bằng Yosys
yosys -p "read_liberty -lib pdk_sky130nm/sky130_fd_sc_hd__tt_025C_1v80.lib; read_verilog -I rtl rtl/pc_reg.v rtl/decoder.v rtl/regfile.v rtl/alu.v rtl/control_fsm.v rtl/biu.v rtl/mips32_core.v; hierarchy -check -top mips32_core; synth -top mips32_core; dfflibmap -liberty pdk_sky130nm/sky130_fd_sc_hd__tt_025C_1v80.lib; check -assert; stat"
```

*(Lưu ý: `.lib` trong `sram_macros/` thuộc FreePDK45 còn `pdk_sky130nm/` là SkyWater 130nm; khi tổng hợp toàn bộ `mips32_soc_top` với `-DUSE_SRAM_MACRO -DSYNTHESIS`, 4 macro `dpram_1rw_1r_256x8` được xem là blackbox.)*
