/* layer16.c - W8A16 kernel (qmac16) for the real TFLite 16x8 layers.  Same loop structure as
 * gemm_w8a16 in layer_kernels.c (2 output channels, 8 K per iteration: 2 ld A + 2 ld W + 4 qmac16),
 * but with int64 bias, a 64-bit accumulator that is NOT truncated before requantisation, and the
 * TFLite 16x8 requantisation (tfl_mulq64) in software. */
#include "layer16.h"
#include "nnaccel.h"

static inline int16_t req16(const layer16_t *L, int n, int64_t acc)
{
    int32_t v = tfl_mulq64(acc, L->mult[n], L->shift[n]);
    if (v < L->act_min) v = L->act_min;
    if (v > L->act_max) v = L->act_max;
    return (int16_t)v;
}

void run_layer16(const layer16_t *L, int16_t *out)
{
    const int M = L->M, N = L->N, Kp = L->Kp;
    for (int m = 0; m < M; m++) {
        const int16_t *a = L->a + (long)m * Kp;
        for (int n = 0; n < N; n += 2) {
            const int8_t *w0 = L->w + (long)n * Kp;
            const int8_t *w1 = w0 + Kp;
            int64_t s0 = L->bias[n], s1 = L->bias[n + 1];
            for (int k = 0; k < Kp; k += 8) {
                uint64_t a_lo = *(const uint64_t *)(a + k);
                uint64_t a_hi = *(const uint64_t *)(a + k + 4);
                uint64_t x0 = *(const uint64_t *)(w0 + k), x1 = *(const uint64_t *)(w1 + k);
                s0 = qmac16_lo(s0, a_lo, x0);
                s0 = qmac16_hi(s0, a_hi, x0);
                s1 = qmac16_lo(s1, a_lo, x1);
                s1 = qmac16_hi(s1, a_hi, x1);
            }
            out[(long)m * N + n]     = req16(L, n, s0);
            out[(long)m * N + n + 1] = req16(L, n + 1, s1);
        }
    }
}
