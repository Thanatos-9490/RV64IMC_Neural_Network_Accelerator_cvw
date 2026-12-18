#!/usr/bin/env python3
"""Measure cycles / instructions / CPI of the project GEMM kernels on CV-Wally RTL (Verilator).
usage: rtl_bench.py <WALLY> <xqnn dir> <layer op> <slice N>   -> results/rtl_layer.md
Each kernel config runs on the RTL configuration that implements its instructions."""
import re
import subprocess
import sys

wally, xq, layer, sn = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
cfgs = [(0, "B0", "rv64imc"), (1, "B1", "rv64imc"), (2, "X0", "rv64imcx"), (3, "X1", "rv64imcx"),
        (5, "X2", "rv64imcx2"), (7, "X3", "rv64imcx"), (8, "W16", "rv64imcx"),
        (9, "X4", "rv64imcx3")]  # X4: X1 + hardware zero-overhead loop


def run(cfg, rtl, rep):
    elf = f"{xq}/build_rtl/layer_c{cfg}_r{rep}.elf"
    subprocess.run(["make", "-s", "-C", xq, elf, f"LAYER={layer}", f"SLICE_N={sn}"], check=True)
    out = subprocess.run(["wsim", rtl, elf, "--sim", "verilator"], cwd=wally, capture_output=True, text=True).stdout
    m = re.search(r"test exit code (\d+)", out)
    if "succeeded" in out and rep == 0:
        return 0
    if not m:
        raise SystemExit(f"no result for cfg {cfg} rep {rep}:\n{out[-400:]}")
    return int(m.group(1))


rows = []
for cfg, name, rtl in cfgs:
    bad = run(cfg, rtl, 0)
    cyc, ins = run(cfg, rtl, 1), run(cfg, rtl, 2)
    rows.append((name, rtl, bad, cyc, ins))
    print(name, rtl, "mismatch", bad, "cycles", cyc, "instret", ins, "CPI %.3f" % (cyc / ins), flush=True)
base = rows[0][3]
with open(f"{xq}/results/rtl_layer.md", "w") as f:
    f.write(f"RTL (Verilator) GEMM kernel, layer {layer}, M=2, N={sn}, real ResNet-18 W8A8 data; output checked vs TFLite\n\n")
    f.write("| config | RTL config | mismatches | cycles | instret | CPI | cycle speedup vs B0 |\n|---|---|---:|---:|---:|---:|---:|\n")
    for name, rtl, bad, cyc, ins in rows:
        f.write(f"| {name} | {rtl} | {bad} | {cyc} | {ins} | {cyc / ins:.3f} | {base / cyc:.2f}x |\n")
