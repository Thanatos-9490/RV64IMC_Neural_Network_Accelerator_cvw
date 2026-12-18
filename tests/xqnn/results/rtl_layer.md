RTL (Verilator) GEMM kernel, layer op13, M=2, N=16, real ResNet-18 W8A8 data; output checked vs TFLite

Kernel descriptions:
- B0: naive scalar loop, software requant — rv64imc baseline
- B1: 2-channel tile, 4× K unroll, software requant — software optimization only
- X0: B1 + qmac8, software requant — incremental (qmac8 effect)
- X1: B1 + qmac8 + qreq — incremental (qreq effect)
- X2: X1 + ldpi (post-increment load, fused ptr bump) — requires 2nd regfile write port
- X3: X1 with 2×2 register blocking (2 output rows × 2 channels, no ldpi) — no extra RTL
- W16: W8A16 qmac16 (INT16 activations × INT8 weights) — qmac16 extension

| config | RTL config | description | mismatches | cycles | instret | CPI | cycle speedup vs B0 |
|---|---|---|---:|---:|---:|---:|---:|
| B0  | rv64imc   | scalar baseline           | 0 | 371118 | 260186 | 1.426 | 1.00x  |
| B1  | rv64imc   | software optimized        | 0 | 159324 | 149683 | 1.064 | 2.33x  |
| X0  | rv64imcx  | +qmac8                    | 0 |  30045 |  22776 | 1.319 | 12.35x |
| X1  | rv64imcx  | +qmac8+qreq               | 0 |  25926 |  21247 | 1.220 | 14.31x |
| X2  | rv64imcx2 | +qmac8+qreq+ldpi          | 0 |  18962 |  14299 | 1.326 | 19.57x |
| X3  | rv64imcx  | +qmac8+qreq+2×2 blocking  | 0 |  13795 |  12542 | 1.100 | 26.90x |
| W16 | rv64imcx  | +qmac16 (W8A16)           | 0 |  36941 |  29666 | 1.245 | 10.05x |

Notes:
- X2 requires rv64imcx2 (second register file write port for ldpi)
- X3 runs on plain rv64imcx — no additional RTL hardware needed beyond X1
- X3 speedup over X1: 25926/13795 = 1.88× additional gain from 2×2 blocking
- X3 vs X2: 18962/13795 = 1.37× — X3 beats X2 without needing ldpi RTL extension
- W16 slowdown vs X1 due to larger activation data (2×) despite fewer iterations per output
