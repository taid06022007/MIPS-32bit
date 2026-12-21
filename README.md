# MIPS 32-bit Multi-Cycle CPU (Verilog-2001)

Dự án thiết kế lõi vi xử lý **MIPS 32-bit** kiến trúc **Multi-Cycle** (tại một thời điểm xử lý tuần tự 1 lệnh qua FSM 5 trạng thái `IF → ID → EX → MEM → WB`), viết bằng **Verilog-2001** thuần, tách rõ từng khối chức năng và chú thích tiếng Việt dễ đọc.

Bộ nhớ chính **1 KB (`256 × 32-bit`, Von Neumann)** được đóng gói trong [`sram_wrapper_1kb.v`](rtl/sram_wrapper_1kb.v), hỗ trợ chuyển đổi linh hoạt giữa mô hình hành vi (Behavioral RAM) và **4 khối OpenRAM SRAM Macro `dpram_1rw_1r_256x8`** ghép song song. Dự án kèm sẵn thư viện chuẩn tế bào **SkyWater 130nm** (`pdk_sky130nm/`) để phục vụ tổng hợp logic bằng Yosys.

---

## Cấu trúc thư mục

```text
.
├── README.md                                # Giới thiệu ngắn gọn dự án
├── .gitignore                               # Bỏ qua file tạm & ghi chú cá nhân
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

```mermaid
flowchart LR
    subgraph CORE["mips32_core"]
        PC["pc_reg (PC)"]
        DEC["decoder (IR)"]
        RF["regfile (32x32)"]
        ALU["alu + Flags"]
        CU["control_fsm (5 states)"]
        BIU["biu (reg_addr / reg_data)"]

        PC --> BIU
        BIU --> DEC
        DEC --> CU
        DEC --> RF
        RF --> ALU
        ALU --> RF
        ALU --> BIU
        BIU --> RF
        CU -.-> PC
        CU -.-> DEC
        CU -.-> RF
        CU -.-> ALU
        CU -.-> BIU
    end

    MEM["sram_wrapper_1kb (4 x dpram_1rw_1r_256x8)"]
    BIU <-->|"Address / Data / Control Bus"| MEM
```

* **Chu trình thực thi 5 trạng thái (`IF → ID → EX → MEM → WB`):**
  * `J`, `JR`, `BEQ`, `BNE`, `SYSCALL`: **4 chu kỳ**
  * R-type, I-type ALU, `LUI`, `JAL`: **5 chu kỳ**
  * `SW`: **6 chu kỳ**
  * `LW`: **7 chu kỳ**
* **Tập lệnh hỗ trợ (word-only 32-bit, không có branch delay slot):**
  * **R-type:** `ADD`, `ADDU`, `SUB`, `SUBU`, `AND`, `OR`, `XOR`, `NOR`, `SLT`, `SLTU`, `SLL`, `SRL`, `SRA`, `SLLV`, `SRLV`, `SRAV`, `JR`, `SYSCALL`
  * **I-type:** `ADDI`, `ADDIU`, `SLTI`, `SLTIU`, `ANDI`, `ORI`, `XORI`, `LUI`, `LW`, `SW`, `BEQ`, `BNE`
  * **J-type:** `J`, `JAL`

---

## Chạy nhanh mô phỏng & tổng hợp

```bash
# 1. Mô phỏng Behavioral RAM
iverilog -g2001 -Wall -I rtl -o mips32_behav.vvp \
  rtl/pc_reg.v rtl/decoder.v rtl/regfile.v rtl/alu.v \
  rtl/control_fsm.v rtl/biu.v rtl/mips32_core.v \
  rtl/sram_wrapper_1kb.v rtl/mips32_soc_top.v tb/tb_mips32_soc.v
vvp mips32_behav.vvp

# 2. Mô phỏng với 4 khối OpenRAM SRAM Macro thật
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
