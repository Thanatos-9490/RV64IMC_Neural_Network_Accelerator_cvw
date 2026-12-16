# Xqnn: danh sách cải tiến (qmac16, X3, kiểm thử, benchmark RTL)

Tài liệu liệt kê các thay đổi đã thêm vào phần Xqnn có sẵn (`qmac8`, `qreq`, `ldpi`), kèm số dòng trong file và tác động lên code gốc.
Số dòng là của trạng thái hiện tại; sẽ lệch nếu file được sửa tiếp.
Đường dẫn tính từ `/home/user/cvw`.

Quy ước "code gốc" có hai mức:
- **CVW upstream**: repo CORE-V Wally chưa chỉnh gì.
- **Xqnn trước đợt này**: `qmac8`, `qreq`, `ldpi` đã có (các file `src/ieu/xqnn.sv`, `tests/xqnn/...` chưa commit).

## Tóm tắt

| # | Cải tiến | Loại | Kết quả |
|---|---|---|---|
| 1 | `qmac16.lo` / `qmac16.hi` trong RTL (W8A16, dùng chung 8 bộ nhân) | Phần cứng | Qua test trực tiếp trên RTL (Verilator) |
| 2 | Giải mã `qmac16` trong controller, nối `Funct3E` vào `xqnn` | Phần cứng | Như trên |
| 3 | `qmac16` trong Spike (extension) | ISA simulator | `spike_verify` qua |
| 4 | Wrapper C `qmac16_lo/hi` | Phần mềm | Dùng bởi kernel và test |
| 5 | Kernel `gemm_x3` (2×2 register blocking, mở K ×2, không `ldpi`) | Phần mềm | 13795 cycle, CPI 1.100, nhanh hơn X2 và X1 trên RTL |
| 6 | Kernel `gemm_w8a16` / `run_layer_w8a16` | Phần mềm | Qua 60 ca ngẫu nhiên trên Spike |
| 7 | Test `qmac16` (RTL, Spike), test GEMM W8A16, X3 trong test ngẫu nhiên | Kiểm thử | Qua; một mutation làm test fail đúng |
| 8 | Benchmark RTL mở rộng sang M=2 và thêm cấu hình X3 | Hạ tầng đo | Bảng bên dưới |

Kết quả RTL (layer op13, M=2, N=16, dữ liệu ResNet-18 thật, 0 mismatch với TFLite):

| Cấu hình | RTL config | Cycle | Instret | CPI | Speedup vs B0 |
|---|---|---:|---:|---:|---:|
| B0 | rv64imc | 371118 | 260186 | 1.426 | 1.00× |
| B1 | rv64imc | 159324 | 149683 | 1.064 | 2.33× |
| X0 | rv64imcx | 30045 | 22776 | 1.319 | 12.35× |
| X1 | rv64imcx | 25926 | 21247 | 1.220 | 14.31× |
| X2 (`ldpi`) | rv64imcx2 | 18962 | 14299 | 1.326 | 19.57× |
| **X3** | rv64imcx | **13795** | **12542** | **1.100** | **26.90×** |

---

## 1. `qmac16.lo` / `qmac16.hi` trong khối thực thi `xqnn`

**File:** `src/ieu/xqnn.sv`

| Dòng | Nội dung |
|---|---|
| 5–6 | Chú thích đầu file: mã hóa và ngữ nghĩa `qmac16` (funct3 = 001 dùng weight `rs2[31:0]`, funct3 = 010 dùng `rs2[63:32]`) |
| 24–28 | Cập nhật chú thích các cổng; thêm cổng `Funct3` (dòng 27) và `QmacE` cho cả qmac8/qmac16 |
| 33–67 | Thay khối qmac8 cũ bằng khối chung qmac8/qmac16 |
| 46–47 | `Mode16 = Funct3[1:0] != 0`, `HiW = Funct3[1]` |
| 54 | Operand activation 9 bit: byte thấp (j chẵn) không dấu `{1'b0, byte}`, byte cao (j lẻ) có dấu |
| 55 | Weight chọn theo `HiW`: `SrcB[32 + 8*(j/2)]` hoặc `SrcB[8*(j/2)]` |
| 57–58 | Chế độ qmac8: operand dấu mở rộng 9 bit, weight `SrcB[8*j]` (hành vi cũ) |
| 60 | `Prod[j] = OpA[j] * OpW[j]` (9×8 bit có dấu, 17 bit) |
| 63–64 | Tổng qmac16: `Prod[2i] + (Prod[2i+1] << 8)` cộng vào accumulator 64 bit |
| 111 | Mux kết quả: thêm nhánh `else if (Mode16) ResultE = Mac16Result` |

**Toán học:** `int16(A) * W = (int8(A_hi) * W) << 8 + (uint8(A_lo) * W)`. Vì vậy 8 bộ nhân dùng chung cho cả hai chế độ; phép dịch trái 8 bit là dây nối cứng.

**Tác động lên code gốc**
- **Giá trị qmac8 không đổi:** trước là 8 bộ nhân 8×8 có dấu; nay là 8 bộ nhân 9×8 với bit thứ 9 là bit dấu, kết quả giống hệt. Test qmac8 cũ vẫn qua.
- **Thông lượng:** qmac16 cho 4 MAC INT16×INT8 mỗi lệnh (qmac8 cho 8 MAC INT8). Một lệnh load weight 64 bit phục vụ hai lệnh `qmac16` (`.lo` rồi `.hi`).
- **Accumulator:** qmac16 dùng cả thanh ghi `rd` 64 bit (không tràn). qmac8 vẫn tích lũy int32 rồi mở rộng dấu.
- **Chi phí phần cứng (ước lượng, chưa đo):** thêm mux 2:1 ở operand các bộ nhân, một cây cộng 64 bit cho nhánh qmac16, và bộ nhân rộng hơn 1 bit. Chưa tổng hợp nên chưa có số diện tích hay Fmax.
- **Thời gian:** vẫn tổ hợp trong tầng E, kết quả vẫn đi qua `IEUResultE` và được forward như ALU. Đường cộng 64 bit của qmac16 có thể thành critical path mới; cần tổng hợp để kiểm tra.
- **Không đụng `muldiv`:** tránh độ trễ nhiều chu kỳ của khối nhân chia CVW.

## 2. Giải mã `qmac16` và nối `Funct3E`

**File:** `src/ieu/controller.sv`

| Dòng | Nội dung |
|---|---|
| 243 | Chú thích: funct3 = 000 qmac8, 001 qmac16 nửa thấp, 010 qmac16 nửa cao |
| 244 | `XqmacD` khớp funct3 ∈ {000, 001, 010} với funct7 = 0000001 (trước đó chỉ funct3 = 000) |

**File:** `src/ieu/datapath.sv`

| Dòng | Nội dung |
|---|---|
| 115 | Thêm `.Funct3(Funct3E)` vào instance `xqnnunit` |

**Tác động lên code gốc**
- `qmac16` dùng lại toàn bộ đường điều khiển của `qmac8`: cùng cờ `XqmacE`, cùng cổng đọc thứ 3 (accumulator = `rd`), cùng forwarding `ForwardCE`, cùng stall `MatchDE` (dùng `XqmacD`, nay bao gồm qmac16). **Không thêm hazard logic mới.**
- `Funct3E` đã có sẵn ở tầng E nên không cần thêm thanh ghi pipeline.
- Giải mã mới chỉ mở rộng một biểu thức tổ hợp, và chỉ có hiệu lực khi `P.XQNN_SUPPORTED = 1`. Config chuẩn (`XQNN_SUPPORTED = 0`) không đổi hành vi.
- Funct3 khác (011–111) với funct7 = 0000001 vẫn là lệnh bất hợp lệ.

## 3. `qmac16` trong Spike

**File:** `tests/xqnn/ext/qmac8.cc`

| Dòng | Nội dung |
|---|---|
| 81–102 | `qmac16_handler<HI>`: lấy weight `rs2 >> (HI ? 32 : 0)`, tích lũy 4 phép `int16 × int8` vào `rd` 64 bit |
| 193–199 | Đăng ký hai lệnh: `.lo` match `0x0200100B`, `.hi` match `0x0200200B` (mask `0xFE00707F`) |
| 222–223 | Disassembler: `qmac16.lo`, `qmac16.hi` |

**Tác động lên code gốc**
- Spike có mô hình tham chiếu khớp RTL cho `qmac16`, nên profiling ở mức ISA và kiểm chứng RTL dùng chung một ngữ nghĩa.
- Tên lệnh hiện đúng trong trace và PC-histogram (các script profile phân loại theo disassembly).
- Handler `qmac8`, `qreq`, `ldpi` không đổi.

## 4. Wrapper C cho `qmac16`

**File:** `tests/xqnn/src/nnaccel.h`

| Dòng | Nội dung |
|---|---|
| 101–116 | `qmac16_lo`, `qmac16_hi` bằng `.insn r 0x0b, 0x1/0x2, 0x01` (accumulator `int64_t`, ràng buộc `"+r"`) |
| 132–135 | Mô hình phần mềm cho bản host (x86) để kiểm thử kernel |

**Tác động:** kernel C dùng được `qmac16` mà không cần assembler hỗ trợ lệnh mới. Accumulator `int64_t` giúp compiler không chèn lệnh mở rộng dấu thừa (cùng cách `qmac8_acc` đã làm).

## 5. Kernel X3: 2×2 register blocking + mở vòng lặp K, không dùng `ldpi`

**File:** `tests/xqnn/src/layer_kernels.c`

| Dòng | Nội dung |
|---|---|
| 195–199 | Chú thích thiết kế X3 |
| 200–246 | `gemm_x3` |
| 204–205 | Mỗi lần xử lý 2 hàng đầu ra (`m`, `m+1`) |
| 206–208 | 2 kênh đầu ra (`n`, `n+1`) → 4 accumulator `s00, s01, s10, s11` |
| 210–218 | Khi `Kp % 16 == 0`: mở K ×2, mỗi vòng 8 load + 8 `qmac8` |
| 219–225 | Trường hợp còn lại: 4 load + 4 `qmac8` mỗi 8 phần tử K |
| 232–245 | Hàng cuối lẻ (`M` lẻ): dùng tile 1×2 như X1 |
| 299 | `case CFG_X3` trong `run_layer` |

**File:** `tests/xqnn/src/layer_kernels.h`

| Dòng | Nội dung |
|---|---|
| 28–29 | `CFG_X3 = 7` |

**Tác động lên code gốc**
- **Tỷ lệ load/MAC:** X1 cần 3 load cho 2 `qmac8` (1.5 load/qmac8). X3 dùng 2 load A + 2 load W cho 4 `qmac8` (1.0 load/qmac8), giảm áp lực load và số lần chờ load-use.
- **Không cần cổng ghi thứ 2** của register file, nên chạy trên `rv64imcx` chuẩn, không cần `rv64imcx2`. Cấu hình tốt nhất không phải sửa regfile của CVW.
- **Đo trên RTL:** 13795 cycle, CPI 1.100, so với X2 (18962, CPI 1.326) và X1 (25926, CPI 1.220). X3 là cấu hình nhanh nhất trong bảng.
- **Kết quả không đổi:** bit-exact so với X1 (test GEMM ngẫu nhiên trên Spike và RTL op13 với TFLite).
- **Giới hạn:** cần 4 accumulator và 8 thanh ghi tạm trong vòng lặp; với `M` lẻ có đoạn phụ. Chưa đo X3 trên Spike toàn model nên chưa có số lệnh động của cả mạng, và chưa blocking theo tile cache (như X1T/X2T).

## 6. Kernel W8A16

**File:** `tests/xqnn/src/layer_kernels.c`

| Dòng | Nội dung |
|---|---|
| 248–255 | Chú thích: activation INT16, weight INT8 |
| 256–278 | `gemm_w8a16`: mỗi 8 phần tử K gồm 2 load A, 2 load W, 4 `qmac16` |
| 269–272 | `qmac16_lo` dùng `a_lo` với nửa thấp của weight, `qmac16_hi` dùng `a_hi` với nửa cao |
| 275–276 | Requant bằng phần mềm (`req_sw`) trên phần int32 của accumulator |
| 280–283 | `run_layer_w8a16` |

**File:** `tests/xqnn/src/layer_kernels.h`

| Dòng | Nội dung |
|---|---|
| 33–36 | Khai báo `run_layer_w8a16` |

**Tác động lên code gốc**
- Bổ sung đường thực thi W8A16 (phần mở rộng trong đề: so sánh độ chính xác và hiệu năng với W8A8).
- Giữ cùng tỷ lệ load/MAC như qmac8: một load weight 64 bit phục vụ hai lệnh `qmac16`.
- **Giới hạn:** requant vẫn là phần mềm (chưa có `qreq` xuất INT16 hay cờ chế độ); kernel chỉ được kiểm chứng trên Spike, chưa chạy trên RTL; chưa có tile giảm một nửa cho cache; accumulator vượt int32 sẽ không được requant đúng (test bỏ qua các ca đó).

## 7. Kiểm thử

**File:** `tests/xqnn/rtl/xqnn_test.c` (RTL)

| Dòng | Nội dung |
|---|---|
| 13–16 | Macro `QM16` định nghĩa `qmac16_lo/hi` ở phạm vi file |
| 50–71 | Test: 2 ca directed, 400 ca ngẫu nhiên (lo/hi xen kẽ), chuỗi phụ thuộc `qmac16.lo → qmac16.hi` qua đường forwarding accumulator, và trộn với `qmac8` |

**File:** `tests/xqnn/src/benchmarks/verify_qmac8.c` (Spike)

| Dòng | Nội dung |
|---|---|
| 75–87 | 2000 ca ngẫu nhiên `qmac16.lo/.hi` so với tham chiếu C, cộng 1 ca biên (-32768 × -128) |

**File:** `tests/xqnn/src/benchmarks/verify_gemm_random.c`

| Dòng | Nội dung |
|---|---|
| 44 | Thêm `CFG_X3` vào danh sách cấu hình kiểm tra (8 cấu hình) |
| 89–118 | 60 ca GEMM W8A16 ngẫu nhiên (gồm giá trị cực trị -32768/32767) so với tham chiếu C |

**Tác động:** `qmac16` và X3 được kiểm chứng ở cả Spike và RTL với cùng tham chiếu. Một mutation (đổi hằng `...0001` thành `...0002` trong test directed) làm test RTL fail đúng (`tohost = 5`), nên test có khả năng phát hiện lỗi.

## 8. Mở rộng benchmark RTL

**File:** `tests/xqnn/rtl/layer_slice.c`

| Dòng | Nội dung |
|---|---|
| 26–29 | `SLICE_M` (mặc định 1) và buffer `out[SLICE_M * SLICE_N]` |
| 36 | Descriptor dùng `SLICE_M` thay cho hằng 1 |
| 44–45 | So sánh toàn bộ `SLICE_M × SLICE_N` đầu ra với TFLite |

**File:** `tests/xqnn/rtl/rtl.mk`

| Dòng | Nội dung |
|---|---|
| 11 | `SLICE_M ?= 2` |
| 18 | `RTLCFG_7 = rv64imcx` (X3) |
| 34 | Truyền `-DSLICE_M` khi biên dịch |
| 50 | `rtl_layer` chạy thêm `layer_c7_r0.elf` (X3) trên `rv64imcx` |

**File:** `tests/xqnn/scripts/rtl_bench.py`

| Dòng | Nội dung |
|---|---|
| 10 | Thêm `(7, "X3", "rv64imcx")` |
| 33 | Tiêu đề kết quả ghi `M=2` |

**Tác động lên code gốc**
- Slice cũ chỉ có M=1 nên 2×2 blocking không thể hiện được; slice mới M=2 cho phép đo X3.
- **Số liệu cũ (M=1) và mới (M=2) không so sánh trực tiếp được.** Bảng đầu tài liệu chạy lại tất cả cấu hình với M=2.
- `tests/xqnn/results/rtl_layer.md` bị script ghi đè bằng bảng M=2.

---

## Phạm vi chưa làm

- **Chưa chạy `regression-wally`** để xác nhận config chuẩn của CVW (`rv32*`, `rv64gc`) không bị ảnh hưởng. Các thay đổi nằm trong nhánh có điều kiện `XQNN_SUPPORTED`, nhưng nên kiểm chứng trước khi nộp.
- **Chưa đo Fmax và diện tích** cho `qmac16` (cần Synopsys DC/SAED hoặc công cụ thay thế).
- **Chưa chạy kernel W8A16 trên RTL**; mới có test lệnh trực tiếp trên RTL và kernel trên Spike.
- **Chưa làm** `qreq` xuất INT16, dual-accumulator 2×32 bit, và bật bộ dự đoán nhánh (`BPRED_SUPPORTED = 0` trong `rv64imc*`).
- **Chưa đo X3 trên Spike toàn model** để có số lệnh động.
