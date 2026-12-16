/* layer_slice.c - run the ACA_project GEMM kernels (src/layer_kernels.c, unmodified) on CV-Wally RTL
 * over a slice of a REAL ResNet-18 W8A8 layer: first row (M=1), first SLICE_N output channels.
 * The result is compared byte-for-byte with the TFLite reference output (gen/<op>_y.bin).
 *
 *   -DCFG_ONLY=<0..6>  kernel configuration (B0 B1 X0 X1 X1T X2 X2T), see src/layer_kernels.h
 *   -DREPORT=0 mismatches (0 = pass) | 1 cycles | 2 instret   (value returned through tohost)
 */
#include <stdint.h>
#include "layer_kernels.h"
#include "layer_desc.h"

#ifndef SLICE_N
#define SLICE_N 16
#endif
#ifndef REPORT
#define REPORT 0
#endif
#ifndef CFG_ONLY
#error "define CFG_ONLY"
#endif

extern const int8_t LS_A[], LS_W[], LS_Y[], LS_SHIFT[];
extern const int32_t LS_BIAS[], LS_MULT[];
extern const uint64_t LS_PACKED[];

#ifndef SLICE_M
#define SLICE_M 1
#endif
static int8_t out[SLICE_M * SLICE_N] __attribute__((aligned(8)));
#if CFG_ONLY == 8                      /* W8A16: activations sign-extended to int16 (done before timing) */
static int16_t a16[SLICE_M * LS_KP] __attribute__((aligned(8)));
#endif

static inline uint64_t rd_cycle(void) { uint64_t x; __asm__ volatile("csrr %0, mcycle" : "=r"(x)); return x; }
static inline uint64_t rd_instret(void) { uint64_t x; __asm__ volatile("csrr %0, minstret" : "=r"(x)); return x; }

int main(void)
{
    layer_t L = { LS_NAME, SLICE_M, SLICE_N, LS_K, LS_KP, LS_OUTZP, LS_AMIN, LS_AMAX,
                  LS_A, LS_W, LS_Y, LS_BIAS, LS_MULT, LS_SHIFT, LS_PACKED };
    (void)LS_M; (void)LS_N;
    static volatile uint64_t cnt[4];
#if CFG_ONLY == 8
    for (int i = 0; i < SLICE_M * LS_KP; i++) a16[i] = (int16_t)LS_A[i];
#endif
    cnt[0] = rd_cycle(); cnt[1] = rd_instret();
#if CFG_ONLY == 8
    run_layer_w8a16(&L, a16, out);
#else
    run_layer(&L, CFG_ONLY, out);
#endif
    cnt[2] = rd_cycle(); cnt[3] = rd_instret();
    int bad = 0;
    for (int m = 0; m < SLICE_M; m++)
        for (int i = 0; i < SLICE_N; i++) bad += (out[m * SLICE_N + i] != LS_Y[(long)m * LS_N + i]);
    if (REPORT == 0) return bad;
    if (bad) return 0x3fffffff;
    return (int)((REPORT == 1 ? cnt[2] - cnt[0] : cnt[3] - cnt[1]) & 0x3fffffff);
}
