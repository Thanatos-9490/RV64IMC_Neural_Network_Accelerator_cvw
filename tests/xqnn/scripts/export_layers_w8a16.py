#!/usr/bin/env python3
"""Export the 21 CONV_2D / FULLY_CONNECTED layers of the REAL TFLite W8A16 ResNet-18 (int16 activations,
int8 weights, int64 bias, int16 outputs) for bit-exact bare-metal checks.  Needs TensorFlow:
  /home/user/anaconda3/envs/aca_term_prj/bin/python scripts/export_layers_w8a16.py
Writes gen16/{opNN_{a,w,bias,mult,shift,y}.bin, layers16.S, layers16.h, layers16.json}.

Ground truth = TFLite BUILTIN_REF interpreter on the graph truncated at the layer.  The numpy model of
the 16x8 requantisation must reproduce the interpreter output exactly, otherwise the script fails.
"""
import json
import os
import sys

import numpy as np
import tensorflow as tf
from tensorflow.lite.python import schema_py_generated as S

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import export_c16  # noqa: E402
import layer_build as LB  # noqa: E402
import quantize_model as Q  # noqa: E402
import tflq  # noqa: E402

MODEL = os.path.join(ROOT, "models", "resnet18_w8a16.tflite")
OUT = os.path.join(ROOT, "gen16")


def mulq64(x, mult, shift):
    """TFLite MultiplyByQuantizedMultiplier(int64 x, int32 mult, int shift): the 16x8 reference path."""
    red = ((mult + (1 << 15)) >> 16) if mult < 0x7FFF0000 else 0x7FFF
    total = 15 - shift
    r = (x.astype(object) * red + (1 << (total - 1))) >> total
    return np.clip(np.array(r, dtype=np.int64), -(1 << 31), (1 << 31) - 1)


def im2col(A, W, opt, Y):
    N, kh, kw, C = W.shape
    Hh, Ww = A.shape[1], A.shape[2]
    st = opt.strideH
    if opt.padding == 0:                                    # SAME (input zero point is 0 for int16)
        oh, ow = -(-Hh // st), -(-Ww // st)
        ph = max((oh - 1) * st + kh - Hh, 0)
        pw = max((ow - 1) * st + kw - Ww, 0)
        A = np.pad(A, ((0, 0), (ph // 2, ph - ph // 2), (pw // 2, pw - pw // 2), (0, 0)))
    Hp, Wp = A.shape[1], A.shape[2]
    oh, ow = (Hp - kh) // st + 1, (Wp - kw) // st + 1
    assert Y.shape == (1, oh, ow, N), (Y.shape, (oh, ow, N))
    Ain = np.empty((oh * ow, kh * kw * C), np.int16)
    for yy in range(oh):
        for xx in range(ow):
            Ain[yy * ow + xx] = A[0, yy * st:yy * st + kh, xx * st:xx * st + kw, :].reshape(-1)
    return Ain


def build(b, k, op, kind, x):
    ti, tw, tb, to = op.inputs[0], op.inputs[1], op.inputs[2], op.outputs[0]
    it = tf.lite.Interpreter(model_content=LB.truncated(b, k), experimental_preserve_all_tensors=True,
                             experimental_op_resolver_type=LB.RES)
    it.allocate_tensors()
    it.set_tensor(it.get_input_details()[0]["index"], x)
    it.invoke()
    Y = it.get_tensor(it.get_output_details()[0]["index"])
    A, W, B = it.get_tensor(ti), it.get_tensor(tw), it.get_tensor(tb).astype(np.int64)
    assert A.dtype == np.int16 and W.dtype == np.int8 and Y.dtype == np.int16
    td = {t["index"]: t for t in it.get_tensor_details()}
    qi, qw, qo = (td[i]["quantization_parameters"] for i in (ti, tw, to))
    assert int(qi["zero_points"][0]) == 0 and int(qo["zero_points"][0]) == 0
    s_i, s_o = float(qi["scales"][0]), float(qo["scales"][0])
    sw = np.asarray(qw["scales"], np.float64)
    sw = np.full(W.shape[0], sw[0]) if sw.size == 1 else sw
    opt = op.builtinOptions
    act = LB.ACT[getattr(opt, "fusedActivationFunction", 0)]
    assert act in ("NONE", "RELU"), act
    amin, amax = (0 if act == "RELU" else -32768), 32767
    if kind == "CONV_2D":
        Ain = im2col(A, W, opt, Y)
        Wm = np.ascontiguousarray(W.reshape(W.shape[0], -1))
    else:
        Ain, Wm = A.reshape(1, -1), np.ascontiguousarray(W)
    M, K = Ain.shape
    N = Wm.shape[0]
    Kp = (K + 7) // 8 * 8
    acc = Ain.astype(np.int64) @ Wm.astype(np.int64).T + B
    mu = np.zeros(N, np.int64)
    sh = np.zeros(N, np.int64)
    for c in range(N):
        mu[c], sh[c] = tflq.quantize_multiplier(s_i * float(sw[c]) / s_o)
    gold = np.empty(acc.shape, np.int64)
    for c in range(N):
        gold[:, c] = mulq64(acc[:, c], int(mu[c]), int(sh[c]))
    gold = np.clip(gold, amin, amax).astype(np.int16).reshape(Y.shape)
    a16 = np.zeros((M, Kp), np.int16); a16[:, :K] = Ain
    w8 = np.zeros((N, Kp), np.int8); w8[:, :K] = Wm
    e = dict(name="op%02d" % k, kind=kind, op_index=k, M=M, N=N, K=K, Kp=Kp, act=act, act_min=amin, act_max=amax,
             numpy_matches_tflite=bool((gold == Y).all()), acc_absmax=int(np.abs(acc).max()),
             a_absmax=int(np.abs(Ain.astype(np.int32)).max()), exceeds_int32=bool(np.abs(acc).max() >= 2**31))
    blobs = dict(a=a16, w=w8, bias=B, mult=mu.astype(np.int32), shift=sh.astype(np.int8), y=Y)
    return e, blobs


def main():
    b = open(MODEL, "rb").read()
    m = S.ModelT.InitFromObj(S.Model.GetRootAsModel(b, 0))
    it0 = tf.lite.Interpreter(model_content=b, experimental_op_resolver_type=LB.RES)
    it0.allocate_tensors()
    s0, z0 = it0.get_input_details()[0]["quantization"]
    assert z0 == 0 and it0.get_input_details()[0]["dtype"] == np.int16
    img = Q.load_u8(Q.sample("val", 1, 3)[0][0])          # same image as the W8A8 export
    x = np.clip(np.round(Q.to_input(img, "imagenet") / s0), -32768, 32767).astype(np.int16)
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        os.remove(os.path.join(OUT, f))
    meta, ok = [], True
    for k, op in enumerate(m.subgraphs[0].operators):
        kind = LB.kind_of(m, op)
        if kind not in ("CONV_2D", "FULLY_CONNECTED"):
            continue
        e, blobs = build(b, k, op, kind, x)
        ok &= e["numpy_matches_tflite"]
        meta.append(e)
        print("%s %-16s M=%-6d N=%-4d K=%-5d |a|max=%-6d |acc|max=%-12d >int32=%-5s numpy==TFLite: %s"
              % (e["name"], kind, e["M"], e["N"], e["K"], e["a_absmax"], e["acc_absmax"], e["exceeds_int32"],
                 e["numpy_matches_tflite"]), flush=True)
        for key, v in blobs.items():
            open(os.path.join(OUT, f"{e['name']}_{key}.bin"), "wb").write(np.ascontiguousarray(v).tobytes())
    json.dump(meta, open(os.path.join(OUT, "layers16.json"), "w"), indent=2)
    export_c16.emit(meta, OUT)
    return 0 if ok and meta else 1


if __name__ == "__main__":
    sys.exit(main())
