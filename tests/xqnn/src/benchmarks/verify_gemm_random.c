/* ---------------------------------------------------------------------------
 * verify_gemm_random.c - randomized GEMM-level verification on Spike.
 *
 * For many random layer shapes (M, N even, K any value 1..300 so Kp padding and
 * the B1 tail loop are exercised), random int8 data including extreme values
 * (-128 / 127), random int32 biases, random per-channel Q31 multipliers, shifts
 * (left AND right), zero points and activation clamps, every kernel config
 * (B0 B1 X0 X1 X1T X2 X2T) is compared with an independent plain-C reference
 * (tfl_requant_i8 over a 64-bit dot product).  The reference accumulates in
 * int64 and the test asserts it stays inside int32 (so the 32-bit accumulator
 * wrap of qmac8 is not what is being tested here, see the saturation case).
 *
 * Exit code = number of mismatching (config, case) pairs, capped at 100.
 * ------------------------------------------------------------------------- */
#include <stdint.h>
#include "layer_kernels.h"
#include "tfl_requant.h"
#include "nnaccel.h"

#define MAXM 12
#define MAXN 12
#define MAXKP 304

static int8_t A[MAXM * MAXKP] __attribute__((aligned(8)));
static int8_t W[MAXN * MAXKP] __attribute__((aligned(8)));
static int32_t BIAS[MAXN], MULT[MAXN];
static int8_t SHIFT[MAXN];
static uint64_t PACK[MAXN];
static int8_t OUT[MAXM * MAXN] __attribute__((aligned(8)));
static int8_t REF[MAXM * MAXN];

static uint32_t rs = 0xBADC0DE5u;
static uint32_t rnd(void) { rs = rs * 1664525u + 1013904223u; return rs; }
static int8_t rnd_i8(int extreme)
{
    uint32_t r = rnd();
    if (extreme && (r & 7) == 0) return (r & 8) ? -128 : 127;
    return (int8_t)(r >> 8);
}

int main(void)
{
    int fails = 0;
    static const int cfgs[] = {CFG_B0, CFG_B1, CFG_X0, CFG_X1, CFG_X1T, CFG_X2, CFG_X2T, CFG_X3};
    for (int it = 0; it < 120; it++) {
        const int M = 1 + rnd() % MAXM;
        const int N = 2 * (1 + rnd() % (MAXN / 2));
        const int K = 1 + rnd() % 300;
        const int Kp = (K + 7) / 8 * 8;
        const int extreme = it & 1;
        for (int m = 0; m < M; m++)
            for (int k = 0; k < Kp; k++)
                A[m * Kp + k] = k < K ? rnd_i8(extreme) : 0;
        for (int n = 0; n < N; n++) {
            for (int k = 0; k < Kp; k++)
                W[n * Kp + k] = k < K ? rnd_i8(extreme) : 0;
            BIAS[n] = (int32_t)(rnd() % 200001) - 100000;
            MULT[n] = (int32_t)(0x40000000u + (rnd() & 0x3FFFFFFFu));   /* [0.5,1) Q31 */
            SHIFT[n] = (int8_t)((int)(rnd() % 14) - 11);               /* -11 .. +2 */
        }
        const int zp = (int)(rnd() % 256) - 128;
        int amin = -128, amax = 127;
        if (amin < -128) amin = -128;
        switch (rnd() % 3) { case 1: amin = zp; break; case 2: amin = zp; amax = zp + 6; break; }
        if (amax > 127) amax = 127;
        if (amin > amax) amin = amax;
        for (int n = 0; n < N; n++)
            PACK[n] = nn_pack_req_params(MULT[n], SHIFT[n], zp, amin, amax);

        int ok_range = 1;
        for (int m = 0; m < M; m++)
            for (int n = 0; n < N; n++) {
                int64_t acc = BIAS[n];
                for (int k = 0; k < K; k++)
                    acc += (int32_t)A[m * Kp + k] * (int32_t)W[n * Kp + k];
                if (acc > INT32_MAX || acc < INT32_MIN) ok_range = 0;
                REF[m * N + n] = tfl_requant_i8((int32_t)acc, MULT[n], SHIFT[n], zp, amin, amax);
            }
        if (!ok_range) { fails++; continue; }

        layer_t L = {"rnd", M, N, K, Kp, zp, amin, amax, A, W, 0, BIAS, MULT, SHIFT, PACK};
        for (unsigned c = 0; c < sizeof cfgs / sizeof cfgs[0]; c++) {
            for (int i = 0; i < M * N; i++) OUT[i] = 0x55;
            run_layer(&L, cfgs[c], OUT);
            for (int i = 0; i < M * N; i++)
                if (OUT[i] != REF[i]) { fails++; break; }
        }
    }
    /* ---- W8A16 (qmac16) kernel vs plain-C reference, random int16 activations ---- */
    static int16_t A16[MAXM * MAXKP] __attribute__((aligned(8)));
    for (int it = 0; it < 60; it++) {
        const int M = 1 + rnd() % MAXM, N = 2 * (1 + rnd() % (MAXN / 2));
        const int K = 1 + rnd() % 300, Kp = (K + 7) / 8 * 8;
        for (int m = 0; m < M; m++)
            for (int k = 0; k < Kp; k++)
                A16[m * Kp + k] = k < K ? (int16_t)(it & 1 ? ((rnd() & 8) ? -32768 : 32767) : (rnd() >> 8)) : 0;
        for (int n = 0; n < N; n++) {
            for (int k = 0; k < Kp; k++) W[n * Kp + k] = k < K ? rnd_i8(it & 2) : 0;
            BIAS[n] = (int32_t)(rnd() % 200001) - 100000;
            MULT[n] = (int32_t)(0x40000000u + (rnd() & 0x3FFFFFFFu));
            SHIFT[n] = (int8_t)(-(int)(rnd() % 6) - 8);            /* -13 .. -8: scales int16 range back to int8 */
            PACK[n] = nn_pack_req_params(MULT[n], SHIFT[n], 0, -128, 127);
        }
        int ok = 1;
        for (int m = 0; m < M; m++)
            for (int n = 0; n < N; n++) {
                int64_t acc = BIAS[n];
                for (int k = 0; k < K; k++) acc += (int64_t)A16[m * Kp + k] * W[n * Kp + k];
                if (acc > INT32_MAX || acc < INT32_MIN) ok = 0;
                REF[m * N + n] = tfl_requant_i8((int32_t)acc, MULT[n], SHIFT[n], 0, -128, 127);
            }
        if (!ok) continue;                                          /* int32 requant input would saturate: skip */
        layer_t L = {"rnd16", M, N, K, Kp, 0, -128, 127, 0, W, 0, BIAS, MULT, SHIFT, PACK};
        for (int i = 0; i < M * N; i++) OUT[i] = 0x55;
        run_layer_w8a16(&L, A16, OUT);
        for (int i = 0; i < M * N; i++)
            if (OUT[i] != REF[i]) { fails++; break; }
    }
    return fails > 100 ? 100 : fails;
}
