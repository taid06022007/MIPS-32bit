# Kiến trúc Tập lệnh (ISA) — Lõi CPU MIPS 32-bit Multi-Cycle (Phân tích từ RTL)

Tài liệu này tổng hợp và giải thích **chính xác 100% theo mã nguồn RTL** trong thư mục `rtl/` (không tham chiếu bảng tra bên ngoài), bao gồm:
- [`rtl/mips32_defs.vh`](rtl/mips32_defs.vh) — định nghĩa `STATE_*`, `OP_*`, `FUNCT_*`, `ALU_*`, `REGDST_*`, `WB_*`, `PCSRC_*`
- [`rtl/decoder.v`](rtl/decoder.v) — tách trường bit và mở rộng hằng số (`imm_sext`, `imm_zext`)
- [`rtl/control_fsm.v`](rtl/control_fsm.v) — nhận diện nhóm lệnh hợp lệ (`is_valid_insn`), FSM 5 pha và phát 18 tín hiệu điều khiển
- [`rtl/alu.v`](rtl/alu.v) — thực thi 12 phép toán ALU/Shifter và tạo cờ trạng thái
- [`rtl/regfile.v`](rtl/regfile.v) — tập 32 thanh ghi 32-bit (`$0` luôn bằng `0`)
- [`rtl/mips32_core.v`](rtl/mips32_core.v) — MUX địa chỉ `PC`, MUX ghi về `WB`, và thanh ghi đệm liên pha
- [`rtl/biu.v`](rtl/biu.v) & [`rtl/sram_wrapper_1kb.v`](rtl/sram_wrapper_1kb.v) — giao tiếp bộ nhớ 32-bit (1 KB = 256 từ)

---

## 1. Tổng quan tập lệnh hỗ trợ

- **Tổng số lệnh hợp lệ:** **32 lệnh** cố định độ dài 32-bit (**18** R-type + **12** I-type + **2** J-type).
- **Kiến trúc thực thi:** Multi-Cycle tuần tự (không Pipeline, không có Branch/Jump Delay Slot), FSM 5 trạng thái `IF → ID → EX → MEM → WB`.
- **Truy cập bộ nhớ:** chỉ đọc/ghi theo từ **32-bit** (`LW`, `SW`) qua không gian Von Neumann **1 KB** (`0x0000..0x03FC`).
- **Kiểm tra hợp lệ:** ở pha `STATE_ID`, nếu mã lệnh không khớp `is_valid_insn`, CPU bật cờ `illegal_insn = 1` và dừng tại `STATE_IF`.

### Bảng 1 — Phân loại thông minh theo 12 nhánh giải mã trong `control_fsm.v`

| # | Wire nhận diện (`control_fsm.v`) | Khuôn | SL | Danh sách lệnh | Đường đi FSM | Số chu kỳ |
|---:|---|---|---:|---|---|---:|
| 1 | `is_rtype_alu` | R-type | 10 | `ADD`, `ADDU`, `SUB`, `SUBU`, `AND`, `OR`, `XOR`, `NOR`, `SLT`, `SLTU` | `IF(2) → ID(1) → EX(1) → WB(1)` | **5** |
| 2 | `is_rtype_shift_imm` | R-type | 3 | `SLL`, `SRL`, `SRA` | `IF(2) → ID(1) → EX(1) → WB(1)` | **5** |
| 3 | `is_rtype_shift_var` | R-type | 3 | `SLLV`, `SRLV`, `SRAV` | `IF(2) → ID(1) → EX(1) → WB(1)` | **5** |
| 4 | `is_jr` | R-type | 1 | `JR` | `IF(2) → ID(1) → EX(1)` | **4** |
| 5 | `is_syscall` | R-type | 1 | `SYSCALL` *(dừng CPU)* | `IF(2) → ID(1) → EX(1)` | **4** |
| 6 | `is_itype_alu` | I-type | 7 | `ADDI`, `ADDIU`, `SLTI`, `SLTIU`, `ANDI`, `ORI`, `XORI` | `IF(2) → ID(1) → EX(1) → WB(1)` | **5** |
| 7 | `is_lui` | I-type | 1 | `LUI` | `IF(2) → ID(1) → EX(1) → WB(1)` | **5** |
| 8 | `is_load` | I-type | 1 | `LW` | `IF(2) → ID(1) → EX(1) → MEM(2) → WB(1)` | **7** |
| 9 | `is_store` | I-type | 1 | `SW` | `IF(2) → ID(1) → EX(1) → MEM(2)` | **6** |
| 10 | `is_beq`, `is_bne` | I-type | 2 | `BEQ`, `BNE` | `IF(2) → ID(1) → EX(1)` | **4** |
| 11 | `is_j` | J-type | 1 | `J` | `IF(2) → ID(1) → EX(1)` | **4** |
| 12 | `is_jal` | J-type | 1 | `JAL` | `IF(2) → ID(1) → EX(1) → WB(1)` | **5** |
| | **Tổng cộng** | | **32** | **18 R-type + 12 I-type + 2 J-type** | *(SRAM trễ 1 nhịp nên `IF` và `MEM` mất 2 chu kỳ)* | **4 – 7** |

---

## 2. Khuôn dạng mã lệnh 32-bit (từ `rtl/decoder.v`)

Thanh ghi lệnh `ir_out[31:0]` chốt mã lệnh ở cuối `STATE_IF`, sau đó [`rtl/decoder.v`](rtl/decoder.v) cắt trực tiếp bằng dây dẫn tổ hợp (`wire`):

```text
Bit:      31────26  25────21  20────16  15────11  10─────6  5──────0
R-type:  [ opcode ][   rs   ][   rt   ][   rd   ][ shamt  ][ funct  ]   (6+5+5+5+5+6 = 32 bit)
I-type:  [ opcode ][   rs   ][   rt   ][          immediate         ]   (6+5+5+16    = 32 bit)
J-type:  [ opcode ][                     j_addr                     ]   (6+26        = 32 bit)
```

| Trường trong `decoder.v` | Lát bit từ `ir_out` | Độ rộng | Vai trò trong lõi `mips32_core` |
|---|---|---:|---|
| `opcode` | `ir_out[31:26]` | 6b | Phân biệt R-type (`6'h00`), các lệnh I-type và J-type; gửi tới `u_ctrl` |
| `rs` | `ir_out[25:21]` | 5b | Địa chỉ đọc cổng 1 (`raddr1`) của `u_regfile` → chốt vào `reg_a_q` |
| `rt` | `ir_out[20:16]` | 5b | Địa chỉ đọc cổng 2 (`raddr2`) → chốt vào `reg_b_q`; cũng là thanh ghi đích của I-type (`REGDST_RT`) |
| `rd` | `ir_out[15:11]` | 5b | Thanh ghi đích của R-type ALU/Shift (`REGDST_RD`) |
| `shamt` | `ir_out[10:6]` | 5b | Số bit dịch hằng (`0..31`) cho `SLL`, `SRL`, `SRA` (`shift_var = 0`) |
| `funct` | `ir_out[5:0]` | 6b | Phân biệt chi tiết 18 lệnh R-type khi `opcode == 6'h00`; gửi tới `u_ctrl` |
| `j_addr` | `ir_out[25:0]` | 26b | Địa chỉ đích word cho `J`, `JAL` (ghép thành `{pc_out[31:28], j_addr, 2'b00}`) |
| `imm_sext` | `{{16{ir_out[15]}}, ir_out[15:0]}` | 32b | Mở rộng dấu cho `ADDI`, `ADDIU`, `SLTI`, `SLTIU`, `LW`, `SW`, `BEQ`, `BNE` |
| `imm_zext` | `{16'h0000, ir_out[15:0]}` | 32b | Mở rộng `0` cho `ANDI`, `ORI`, `XORI`, `LUI` |

### 5 chế độ địa chỉ hiện thực trong `mips32_core.v`

| Chế độ địa chỉ | Công thức RTL | Lệnh tiêu biểu |
|---|---|---|
| **Immediate** | Toán hạng lấy từ `imm_sext` hoặc `imm_zext` | `ADDI`, `ADDIU`, `SLTI`, `SLTIU`, `ANDI`, `ORI`, `XORI`, `LUI` |
| **Register** | Toán hạng lấy từ `reg_a_q` (`rs`), `reg_b_q` (`rt`) | R-type ALU/Shift, `JR` (`pc_next = reg_a_q`) |
| **Base + Offset** | `MAR <= reg_a_q + imm_sext` (dùng `mem_addr[9:2]`) | `LW`, `SW` |
| **PC-relative** | `branch_target = pc_out + {imm_sext[29:0], 2'b00}` *(với `pc_out` đã là `PC + 4`)* | `BEQ`, `BNE` |
| **Pseudodirect** | `jump_target = {pc_out[31:28], j_addr, 2'b00}` | `J`, `JAL` |

---

## 3. Bảng tra cứu chi tiết toàn bộ 32 lệnh

### Bảng 2A — 18 lệnh R-type (`OP_RTYPE`: `opcode = 6'h00 = 000000`)

| Nhóm con | Lệnh | Cú pháp | `funct` (Hex) | `funct` (6-bit) | `ALU_OP` | `shift_var` | Phép toán RTL thực tế | Ghi về / Cập nhật | Chu kỳ |
|---|---|---|---|---|---|---:|---|---|---:|
| ALU số học | `ADD` | `add rd, rs, rt` | `0x20` | `100000` | `ALU_ADD` (`0`) | `0` | `reg_a_q + reg_b_q` *(không bẫy tràn)* | `regs[rd] <= alu_out_q` | 5 |
| ALU số học | `ADDU` | `addu rd, rs, rt` | `0x21` | `100001` | `ALU_ADD` (`0`) | `0` | `reg_a_q + reg_b_q` | `regs[rd] <= alu_out_q` | 5 |
| ALU số học | `SUB` | `sub rd, rs, rt` | `0x22` | `100010` | `ALU_SUB` (`1`) | `0` | `reg_a_q + (~reg_b_q) + 1` *(không bẫy tràn)* | `regs[rd] <= alu_out_q` | 5 |
| ALU số học | `SUBU` | `subu rd, rs, rt` | `0x23` | `100011` | `ALU_SUB` (`1`) | `0` | `reg_a_q + (~reg_b_q) + 1` | `regs[rd] <= alu_out_q` | 5 |
| ALU logic | `AND` | `and rd, rs, rt` | `0x24` | `100100` | `ALU_AND` (`2`) | `0` | `reg_a_q & reg_b_q` | `regs[rd] <= alu_out_q` | 5 |
| ALU logic | `OR` | `or rd, rs, rt` | `0x25` | `100101` | `ALU_OR` (`3`) | `0` | `reg_a_q \| reg_b_q` | `regs[rd] <= alu_out_q` | 5 |
| ALU logic | `XOR` | `xor rd, rs, rt` | `0x26` | `100110` | `ALU_XOR` (`4`) | `0` | `reg_a_q ^ reg_b_q` | `regs[rd] <= alu_out_q` | 5 |
| ALU logic | `NOR` | `nor rd, rs, rt` | `0x27` | `100111` | `ALU_NOR` (`5`) | `0` | `~(reg_a_q \| reg_b_q)` | `regs[rd] <= alu_out_q` | 5 |
| So sánh | `SLT` | `slt rd, rs, rt` | `0x2A` | `101010` | `ALU_SLT` (`6`) | `0` | `($signed(reg_a_q) < $signed(reg_b_q)) ? 1 : 0` | `regs[rd] <= alu_out_q` | 5 |
| So sánh | `SLTU` | `sltu rd, rs, rt` | `0x2B` | `101011` | `ALU_SLTU` (`7`) | `0` | `(reg_a_q < reg_b_q) ? 1 : 0` | `regs[rd] <= alu_out_q` | 5 |
| Dịch hằng | `SLL` | `sll rd, rt, shamt` | `0x00` | `000000` | `ALU_SLL` (`8`) | `0` | `reg_b_q << shamt[4:0]` | `regs[rd] <= alu_out_q` | 5 |
| Dịch hằng | `SRL` | `srl rd, rt, shamt` | `0x02` | `000010` | `ALU_SRL` (`9`) | `0` | `reg_b_q >> shamt[4:0]` *(chèn `0`)* | `regs[rd] <= alu_out_q` | 5 |
| Dịch hằng | `SRA` | `sra rd, rt, shamt` | `0x03` | `000011` | `ALU_SRA` (`10`) | `0` | `$signed(reg_b_q) >>> shamt[4:0]` *(giữ dấu)* | `regs[rd] <= alu_out_q` | 5 |
| Dịch biến | `SLLV` | `sllv rd, rt, rs` | `0x04` | `000100` | `ALU_SLL` (`8`) | `1` | `reg_b_q << reg_a_q[4:0]` | `regs[rd] <= alu_out_q` | 5 |
| Dịch biến | `SRLV` | `srlv rd, rt, rs` | `0x06` | `000110` | `ALU_SRL` (`9`) | `1` | `reg_b_q >> reg_a_q[4:0]` *(chèn `0`)* | `regs[rd] <= alu_out_q` | 5 |
| Dịch biến | `SRAV` | `srav rd, rt, rs` | `0x07` | `000111` | `ALU_SRA` (`10`) | `1` | `$signed(reg_b_q) >>> reg_a_q[4:0]` *(giữ dấu)* | `regs[rd] <= alu_out_q` | 5 |
| Điều khiển | `JR` | `jr rs` | `0x08` | `001000` | *(mặc định `ADD`)* | `0` | `pc_next = reg_a_q` | `PC <= reg_a_q` *(EX)* | 4 |
| Hệ thống | `SYSCALL` | `syscall` | `0x0C` | `001100` | *(mặc định `ADD`)* | `0` | `set_halt = 1` *(dừng CPU)* | `halted <= 1` *(EX)* | 4 |

### Bảng 2B — 12 lệnh I-type *(không dùng trường `funct`)*

| Nhóm con | Lệnh | Cú pháp | `opcode` (Hex) | `opcode` (6-bit) | `ALU_OP` | `imm_zero_ext` | Phép toán RTL thực tế | Ghi về / Cập nhật | Chu kỳ |
|---|---|---|---|---|---|---:|---|---|---:|
| ALU tức thời | `ADDI` | `addi rt, rs, imm` | `0x08` | `001000` | `ALU_ADD` (`0`) | `0` (`sext`) | `reg_a_q + imm_sext` *(không bẫy tràn)* | `regs[rt] <= alu_out_q` | 5 |
| ALU tức thời | `ADDIU` | `addiu rt, rs, imm` | `0x09` | `001001` | `ALU_ADD` (`0`) | `0` (`sext`) | `reg_a_q + imm_sext` | `regs[rt] <= alu_out_q` | 5 |
| So sánh | `SLTI` | `slti rt, rs, imm` | `0x0A` | `001010` | `ALU_SLT` (`6`) | `0` (`sext`) | `($signed(reg_a_q) < $signed(imm_sext)) ? 1 : 0` | `regs[rt] <= alu_out_q` | 5 |
| So sánh | `SLTIU` | `sltiu rt, rs, imm` | `0x0B` | `001011` | `ALU_SLTU` (`7`) | `0` (`sext`) | `(reg_a_q < imm_sext) ? 1 : 0` *(mở rộng dấu trước, so không dấu)* | `regs[rt] <= alu_out_q` | 5 |
| Logic | `ANDI` | `andi rt, rs, imm` | `0x0C` | `001100` | `ALU_AND` (`2`) | `1` (`zext`) | `reg_a_q & imm_zext` | `regs[rt] <= alu_out_q` | 5 |
| Logic | `ORI` | `ori rt, rs, imm` | `0x0D` | `001101` | `ALU_OR` (`3`) | `1` (`zext`) | `reg_a_q \| imm_zext` | `regs[rt] <= alu_out_q` | 5 |
| Logic | `XORI` | `xori rt, rs, imm` | `0x0E` | `001110` | `ALU_XOR` (`4`) | `1` (`zext`) | `reg_a_q ^ imm_zext` | `regs[rt] <= alu_out_q` | 5 |
| Nạp cao | `LUI` | `lui rt, imm` | `0x0F` | `001111` | `ALU_LUI` (`11`) | `1` (`zext`) | `{imm_zext[15:0], 16'h0000}` | `regs[rt] <= alu_out_q` | 5 |
| Bộ nhớ | `LW` | `lw rt, off(rs)` | `0x23` | `100011` | `ALU_ADD` (`0`) | `0` (`sext`) | `MAR <= reg_a_q + imm_sext`; đọc `SRAM[MAR[9:2]]` → `MBR` | `regs[rt] <= MBR` | 7 |
| Bộ nhớ | `SW` | `sw rt, off(rs)` | `0x2B` | `101011` | `ALU_ADD` (`0`) | `0` (`sext`) | `MAR <= reg_a_q + imm_sext`; `MBR <= reg_b_q`; ghi `SRAM[MAR[9:2]]` | `SRAM[MAR[9:2]] <= MBR` | 6 |
| Rẽ nhánh | `BEQ` | `beq rs, rt, off` | `0x04` | `000100` | `ALU_SUB` (`1`) | *(dùng `rt`)* | Trừ `reg_a_q - reg_b_q`; nếu `flag_z == 1` → nhảy `branch_target` | `PC <= branch_target` *(EX)* | 4 |
| Rẽ nhánh | `BNE` | `bne rs, rt, off` | `0x05` | `000101` | `ALU_SUB` (`1`) | *(dùng `rt`)* | Trừ `reg_a_q - reg_b_q`; nếu `flag_z == 0` → nhảy `branch_target` | `PC <= branch_target` *(EX)* | 4 |

### Bảng 2C — 2 lệnh J-type

| Lệnh | Cú pháp | `opcode` (Hex) | `opcode` (6-bit) | Cập nhật `PC` ở `STATE_EX` | Ghi thanh ghi ở `STATE_WB` | Chu kỳ |
|---|---|---|---|---|---|---:|
| `J` | `j target` | `0x02` | `000010` | `pc_en = 1`, `pc_src = PCSRC_JUMP` → `{pc_out[31:28], j_addr, 2'b00}` | *(không qua WB)* | 4 |
| `JAL` | `jal target` | `0x03` | `000011` | `pc_en = 1`, `pc_src = PCSRC_JUMP` → `{pc_out[31:28], j_addr, 2'b00}` *(đồng thời `pc_link_q <= pc_out`)* | `regs[31]` (`$ra`) `<= pc_link_q` *(chính là `PC + 4`)* | 5 |

---

## 4. Bảng 3 — Ma trận điều khiển thông minh (Nhóm lệnh ↔ Tín hiệu `control_fsm.v`)

> **Hai pha chung cho mọi lệnh hợp lệ:**
> - **`STATE_IF` (2 nhịp):** `addr_sel = 0`, `mem_req = 1`, `mem_we = 0`; khi `mem_ready = 1` bật `ir_en = 1`, `pc_en = 1`, `pc_src = PCSRC_PLUS4`.
> - **`STATE_ID` (1 nhịp):** `ab_en = 1` (chốt `reg_a_q`, `reg_b_q`); nếu `!is_valid_insn` bật `set_illegal = 1`.
> - Ở **`STATE_EX`**, `alu_out_en = 1` được bật mặc định cho mọi nhánh lệnh (kể cả `J`, `JR`, `BEQ`, `BNE`, `SYSCALL`, nhưng các lệnh đó không dùng lại `alu_out_q`).

| Nhóm lệnh | `alu_src_b` | `imm_zero_ext` | `shift_var` | `mar_en` | `mbr_en / mbr_src_mem` *(EX)* | `MEM`: `req / we / mbr` | `EX`: `pc_en / pc_src` | `WB`: `rf_we / reg_dst / wb_src` | `set_halt` |
|---|---:|---:|---:|---:|---|---|---|---|---:|
| `is_rtype_alu` | `0` | `0` | `0` | `0` | `0 / 0` | *(không qua)* | `0 / +4` | `1 / RD / WB_ALU` | `0` |
| `is_rtype_shift_imm` | `0` | `0` | `0` | `0` | `0 / 0` | *(không qua)* | `0 / +4` | `1 / RD / WB_ALU` | `0` |
| `is_rtype_shift_var` | `0` | `0` | `1` | `0` | `0 / 0` | *(không qua)* | `0 / +4` | `1 / RD / WB_ALU` | `0` |
| `is_itype_alu` (có dấu: `ADDI/U, SLTI/U`) | `1` | `0` | `0` | `0` | `0 / 0` | *(không qua)* | `0 / +4` | `1 / RT / WB_ALU` | `0` |
| `is_itype_alu` (logic: `ANDI/ORI/XORI`) | `1` | `1` | `0` | `0` | `0 / 0` | *(không qua)* | `0 / +4` | `1 / RT / WB_ALU` | `0` |
| `is_lui` | `1` | `1` | `0` | `0` | `0 / 0` | *(không qua)* | `0 / +4` | `1 / RT / WB_ALU` | `0` |
| `is_load` (`LW`) | `1` | `0` | `0` | **`1`** | `0 / 0` | `1 / 0 /` khi ready: **`mbr_en=1, src=1`** | `0 / +4` | `1 / RT / WB_MEM` | `0` |
| `is_store` (`SW`) | `1` | `0` | `0` | **`1`** | **`1 / 0`** *(chốt `reg_b_q`)* | `1 / 1 / 0` | `0 / +4` | *(không qua)* | `0` |
| `is_beq` / `is_bne` | `0` | `0` | `0` | `0` | `0 / 0` | *(không qua)* | `Z` (`BEQ`) / `!Z` (`BNE`), **`BRANCH`** | *(không qua)* | `0` |
| `is_j` | `0` | `0` | `0` | `0` | `0 / 0` | *(không qua)* | `1 /` **`JUMP`** | *(không qua)* | `0` |
| `is_jal` | `0` | `0` | `0` | `0` | `0 / 0` | *(không qua)* | `1 /` **`JUMP`** | `1 / RA ($31) / WB_PC4` | `0` |
| `is_jr` | `0` | `0` | `0` | `0` | `0 / 0` | *(không qua)* | `1 /` **`JR`** | *(không qua)* | `0` |
| `is_syscall` | `0` | `0` | `0` | `0` | `0 / 0` | *(không qua)* | `0 / +4` | *(không qua)* | **`1`** |

---

## 5. Bảng 4 — Hằng số mã hóa nội bộ trong `rtl/mips32_defs.vh`

### 5.1. Mã phép toán ALU (`alu_op[3:0]` — dùng 12/16 mã)

| Hằng số | Giá trị | Công thức trong `rtl/alu.v` | Ghi chú cờ |
|---|---:|---|---|
| `ALU_ADD` | `4'd0` | `sum33 = {1'b0, a} + {1'b0, b}; result = sum33[31:0]` | Cập nhật `flag_c = sum33[32]`, `flag_v` |
| `ALU_SUB` | `4'd1` | `diff33 = {1'b0, a} + {1'b0, ~b} + 33'd1; result = diff33[31:0]` | `flag_c = 1` nghĩa là `a >= b` *(không mượn)*; `flag_v` |
| `ALU_AND` | `4'd2` | `a & b` | `flag_c = 0, flag_v = 0` |
| `ALU_OR` | `4'd3` | `a \| b` | `flag_c = 0, flag_v = 0` |
| `ALU_XOR` | `4'd4` | `a ^ b` | `flag_c = 0, flag_v = 0` |
| `ALU_NOR` | `4'd5` | `~(a \| b)` | `flag_c = 0, flag_v = 0` |
| `ALU_SLT` | `4'd6` | `($signed(a) < $signed(b)) ? 32'd1 : 32'd0` | So sánh có dấu bù 2 |
| `ALU_SLTU` | `4'd7` | `(a < b) ? 32'd1 : 32'd0` | So sánh không dấu |
| `ALU_SLL` | `4'd8` | `b << shamt` | Dịch trái logic *(dịch toán hạng `b`)* |
| `ALU_SRL` | `4'd9` | `b >> shamt` | Dịch phải logic *(chèn bit `0`)* |
| `ALU_SRA` | `4'd10` | `$signed(b) >>> shamt` | Dịch phải số học *(giữ bit dấu)* |
| `ALU_LUI` | `4'd11` | `{b[15:0], 16'h0000}` | Đẩy 16 bit thấp lên 16 bit cao |

*(Luôn tính `flag_z = (result == 32'h0)` và `flag_n = result[31]`. Ở cấp `mips32_core.v`, chỉ **`flag_z`** được nối về `u_ctrl`; `flag_n`, `flag_c`, `flag_v` được để hở sau khi bỏ dây debug.)*

### 5.2. Mã trạng thái FSM & 3 bộ MUX đa ngõ

| Trạng thái FSM (`state[2:0]`) | Giá trị | | `reg_dst[1:0]` | `wb_src[1:0]` | `pc_src[1:0]` |
|---|---:|---|---|---|---|
| `STATE_IF` | `3'd0` | `2'd0` | `REGDST_RT` → `rt[20:16]` | `WB_ALU` → `alu_out_q` | `PCSRC_PLUS4` → `pc_out + 4` |
| `STATE_ID` | `3'd1` | `2'd1` | `REGDST_RD` → `rd[15:11]` | `WB_MEM` → `mbr_rdata` | `PCSRC_BRANCH` → `pc_out + (imm_sext << 2)` |
| `STATE_EX` | `3'd2` | `2'd2` | `REGDST_RA` → `5'd31` (`$ra`) | `WB_PC4` → `pc_link_q` | `PCSRC_JUMP` → `{pc_out[31:28], j_addr, 2'b00}` |
| `STATE_MEM` | `3'd3` | `2'd3` | *(mặc định → `rt`)* | *(mặc định → `alu_out_q`)* | `PCSRC_JR` → `reg_a_q` |
| `STATE_WB` | `3'd4` | | | | |

---

## 6. Đặc thù triển khai thực tế trong RTL *(quan trọng khi báo cáo & vấn đáp)*

1. **`ADD`/`ADDU`, `SUB`/`SUBU`, `ADDI`/`ADDIU` chạy giống hệt nhau:** lõi không có khối CP0 xử lý ngắt/bẫy tràn số và `flag_v` không nối vào `u_ctrl`, nên cặp lệnh có/không dấu cho cùng kết quả 32-bit bù 2.
2. **Toán hạng của các lệnh dịch bit là `rt` (`b`), không phải `rs` (`a`):** khớp chuẩn MIPS32 (`b << shamt`, `b >> shamt`, `$signed(b) >>> shamt`). Với `SLLV`/`SRLV`/`SRAV`, chỉ 5 bit thấp `reg_a_q[4:0]` (`0..31`) được dùng làm số bit dịch.
3. **`SLTIU` mở rộng dấu trước rồi so sánh không dấu:** `imm_zero_ext = 0` đưa `imm_sext` vào `alu_b`, sau đó `ALU_SLTU` so `a < b` không dấu (ví dụ `sltiu $19, $1, -1` so sánh `15 < 32'hFFFF_FFFF` → trả `1`, có kiểm chứng trong [`tb/tb_mips32_soc.v`](tb/tb_mips32_soc.v)).
4. **`NOP` là `32'h0000_0000` (`sll $0, $0, 0`):** hợp lệ, vẫn đi đủ 5 chu kỳ (`IF → ID → EX → WB`); phép ghi vào `$0` bị chặn cứng bởi `waddr != 5'd0` trong [`rtl/regfile.v`](rtl/regfile.v).
5. **Không có Branch/Jump Delay Slot:** `pc_out` đã tăng thành `PC + 4` ngay cuối `STATE_IF`, nên ở `STATE_EX`:
   - `branch_target` chỉ cộng `{imm_sext[29:0], 2'b00}` (không cộng 4 lần nữa);
   - `pc_link_q` của `JAL` chép thẳng `pc_out` (`PC + 4`).
6. **Giải mã địa chỉ bộ nhớ rút gọn:** [`rtl/sram_wrapper_1kb.v`](rtl/sram_wrapper_1kb.v) chỉ dùng `mem_addr[9:2]` để chọn 1 trong 256 từ (`0x0000..0x03FC`); 2 bit thấp `[1:0]` bị bỏ qua (không kiểm tra lỗi căn lề/unaligned), và địa chỉ vượt quá 1 KB sẽ tự cuộn vòng (wrap-around).
7. **Giải mã `is_valid_insn` tối giản trong `control_fsm.v`:** các lệnh `JR`, `SYSCALL`, `LUI` chỉ khớp `opcode` (và `funct` với R-type), không ép các trường bit thừa (`rt`, `rd`, `shamt`, `rs`) phải bằng `0`.
8. **Phạm vi đã lược bỏ:** không hỗ trợ `LB`/`LH`/`LBU`/`LHU`/`SB`/`SH`, nhân/chia (`MULT`/`DIV`, `HI`/`LO`), dấu phẩy động (FPU), ngoại lệ/ngắt (CP0), và Pipeline. Mọi mã lệnh ngoài 32 lệnh trên đều kích hoạt `illegal_insn = 1` ở `STATE_ID`.
9. **Hành vi khi dừng:** khi `halted = 1` (sau `SYSCALL`) hoặc `illegal_insn = 1`, nhánh `if (halted || illegal_insn)` trong `control_fsm.v` giữ nguyên `state` tại `STATE_IF` và khóa toàn bộ `mem_req`, `pc_en`, `ir_en`, `rf_we` về `0` cho tới khi reset (`rst_n = 0`).

---

## 7. Ví dụ mã hóa 32-bit thực tế (trích từ `tb/tb_mips32_soc.v`)

- **R-type — word 4:** `add $4, $1, $2` (`enc_r(1, 2, 4, 0, FUNCT_ADD)`)
  ```text
  opcode = 000000 (0x00) | rs = 00001 ($1) | rt = 00010 ($2) | rd = 00100 ($4) | shamt = 00000 | funct = 100000 (0x20)
  => 0000_0000_0010_0010_0010_0000_0010_0000 = 32'h0022_2020
  ```
- **I-type — word 44:** `lw $30, 0x0224($0)` (`enc_i(OP_LW, 0, 30, 16'h0224)`)
  ```text
  opcode = 100011 (0x23) | rs = 00000 ($0) | rt = 11110 ($30) | imm = 0000_0010_0010_0100 (0x0224)
  => 1000_1100_0001_1110_0000_0010_0010_0100 = 32'h8C1E_0224
  ```
- **J-type — word 49 (`PC = 0x00C4`):** `jal 0x00D8` *(nhảy tới hàm con ở word 54 = `54 × 4 = 0x00D8`, lưu `$ra = 0x00C8`)*
  ```text
  opcode = 000011 (0x03) | j_addr = 00_0000_0000_0000_0000_0011_0110 (0x00D8 >> 2 = 54 = 0x36)
  => 0000_1100_0000_0000_0000_0000_0011_0110 = 32'h0C00_0036
  ```
