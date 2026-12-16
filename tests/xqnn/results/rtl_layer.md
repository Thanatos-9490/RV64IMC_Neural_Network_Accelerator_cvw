RTL (Verilator) GEMM kernel, layer op13, M=2, N=16, real ResNet-18 W8A8 data; output checked vs TFLite

| config | RTL config | mismatches | cycles | instret | CPI | cycle speedup vs B0 |
|---|---|---:|---:|---:|---:|---:|
| B0 | rv64imc | 0 | 371118 | 260186 | 1.426 | 1.00x |
| B1 | rv64imc | 0 | 159324 | 149683 | 1.064 | 2.33x |
| X0 | rv64imcx | 0 | 30045 | 22776 | 1.319 | 12.35x |
| X1 | rv64imcx | 0 | 25926 | 21247 | 1.220 | 14.31x |
| X2 | rv64imcx2 | 0 | 18962 | 14299 | 1.326 | 19.57x |
| X3 | rv64imcx | 0 | 13795 | 12542 | 1.100 | 26.90x |
| W16 | rv64imcx | 0 | 36941 | 29666 | 1.245 | 10.05x |
