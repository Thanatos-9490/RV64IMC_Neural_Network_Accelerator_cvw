# W8A16 kernel on the REAL TFLite 16x8 ResNet-18 (int16 activations)

Reference: TFLite BUILTIN_REF interpreter on the real model `models/resnet18_w8a16.tflite`, one image; exported by `scripts/export_layers_w8a16.py` (numpy model of the 16x8 requant equals TFLite on all 21 layers); run with `make w8a16_real`.

| layer | M | N | K | instret | mismatches |
|---|---:|---:|---:|---:|---:|
| op0 | 12544 | 64 | 147 | 113765146 | 0 |
| op1 | 3136 | 64 | 576 | 92322735 | 0 |
| op2 | 3136 | 64 | 576 | 92226688 | 0 |
| op3 | 3136 | 64 | 576 | 92341624 | 0 |
| op4 | 3136 | 64 | 576 | 92226688 | 0 |
| op5 | 784 | 128 | 576 | 46146277 | 0 |
| op6 | 784 | 128 | 1152 | 89439568 | 0 |
| op7 | 784 | 128 | 64 | 7552336 | 0 |
| op8 | 784 | 128 | 1152 | 89513829 | 0 |
| op9 | 784 | 128 | 1152 | 89439568 | 0 |
| op10 | 196 | 256 | 1152 | 44746265 | 0 |
| op11 | 196 | 256 | 2304 | 88065412 | 0 |
| op12 | 196 | 256 | 128 | 6178180 | 0 |
| op13 | 196 | 256 | 2304 | 88104969 | 0 |
| op14 | 196 | 256 | 2304 | 88065412 | 0 |
| op15 | 49 | 512 | 2304 | 44051237 | 0 |
| op16 | 49 | 512 | 4608 | 87383185 | 0 |
| op17 | 49 | 512 | 256 | 5495953 | 0 |
| op18 | 49 | 512 | 4608 | 87403620 | 0 |
| op19 | 49 | 512 | 4608 | 87383185 | 0 |
| op20 | 1 | 1000 | 512 | 411098 | 0 |
| **total** | | | | 1432262975 | 0 |
