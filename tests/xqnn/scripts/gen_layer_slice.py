#!/usr/bin/env python3
"""Generate build files that embed ONE real ResNet-18 W8A8 GEMM layer (from gen/layers.json + gen/*.bin)
so it fits in the 8 MB IROM/DTIM of the CV-Wally rv64imc* configurations.

usage: gen_layer_slice.py <opNN> <outdir>
writes <outdir>/layer_data.S (.incbin of that layer's tensors) and <outdir>/layer_desc.h (dimensions).
"""
import json
import os
import sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
op, out = sys.argv[1], sys.argv[2]
layers = {layer["name"]: layer for layer in json.load(open(os.path.join(root, "gen", "layers.json")))}
L = layers[op]
os.makedirs(out, exist_ok=True)
with open(os.path.join(out, "layer_data.S"), "w") as f:
    f.write("    .section .rodata\n")
    for n, sym in (("a", "A"), ("w", "W"), ("bias", "BIAS"), ("mult", "MULT"), ("shift", "SHIFT"), ("packed", "PACKED"), ("y", "Y")):
        f.write(f"    .balign 8\n    .globl LS_{sym}\nLS_{sym}:\n    .incbin \"{os.path.join(root, 'gen', f'{op}_{n}.bin')}\"\n")
with open(os.path.join(out, "layer_desc.h"), "w") as f:
    f.write(f"#define LS_NAME \"{op}\"\n#define LS_M {L['M']}\n#define LS_N {L['N']}\n#define LS_K {L['K']}\n#define LS_KP {L['Kp']}\n")
    f.write(f"#define LS_OUTZP {L['out_zp']}\n#define LS_AMIN {L['act_min']}\n#define LS_AMAX {L['act_max']}\n")
