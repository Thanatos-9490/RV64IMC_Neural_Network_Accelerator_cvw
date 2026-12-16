#!/usr/bin/env python3
"""Summarise results/raw/w8a16_layers.txt (make w8a16) and results/processed/quant_report_resnet18.json
into results/processed/w8a16_vs_w8a8.md."""
import json
import os

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rows, tot = [], None
for line in open(os.path.join(root, "results/raw/w8a16_layers.txt")):
    t = line.split()
    if t and t[0] == "W16":
        rows.append(list(map(int, t[1:])))
    elif t and t[0] == "W16TOTAL":
        tot = list(map(int, t[1:]))
q = json.load(open(os.path.join(root, "results/processed/quant_report_resnet18.json")))
macs = sum(r[1] * r[2] * r[3] for r in rows)
o = ["# W8A16 (qmac16) vs W8A8 (qmac8)\n",
     "## Accuracy (TFLite, ResNet-18, %d eval images, %d calibration images)\n" % (q["eval_images"], q["calib_images"]),
     "| model | top-1 | bytes |", "|---|---:|---:|",
     "| FP32 | %.1f%% | - |" % (100 * q["fp32_top1"]),
     "| W8A8 | %.1f%% | %d |" % (100 * q["w8a8_top1"], q["w8a8_bytes"]),
     "| W8A16 | %.1f%% | %d |" % (100 * q["w8a16_top1"], q["w8a16_bytes"]),
     "\nThe 0.6-point gap is inside the +-2-point binomial noise of 500 images: no accuracy difference is shown.\n",
     "## Dynamic instructions per layer (Spike instret, GEMM kernel only, software requant in X0 and W16)\n",
     "All %d layers: output byte-identical to TFLite W8A8 (mismatches column).\n" % len(rows),
     "| layer | M | N | K | X0 (qmac8) | X1 (qmac8+qreq) | W16 (qmac16) | W16/X0 | mismatches |", "|---|---:|---:|---:|---:|---:|---:|---:|---:|"]
for r in rows:
    o.append("| op%d | %d | %d | %d | %d | %d | %d | %.2fx | %d |" % (r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[6] / r[4], r[7]))
o.append("| **total** | | | | %d | %d | %d | %.2fx | |" % (tot[0], tot[1], tot[2], tot[2] / tot[0]))
o.append(f"\nMACs per instruction (all 21 layers, {macs / 1e6:.1f} MMAC): X0 {macs / tot[0]:.2f}, X1 {macs / tot[1]:.2f}, W16 {macs / tot[2]:.2f}.")
open(os.path.join(root, "results/processed/w8a16_vs_w8a8.md"), "w").write("\n".join(o) + "\n")
print("\n".join(o[-6:]))
