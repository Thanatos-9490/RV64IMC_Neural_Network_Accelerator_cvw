/* ---------------------------------------------------------------------------
 * run_layers_w8a16.c - W8A16 (qmac16) kernel on the REAL ResNet-18 layers, vs TFLite, + instret.
 *
 * The A tensor of every layer is the real INT8 activation (im2col).  It is sign-extended to INT16 and
 * run through the qmac16 kernel.  Because int16(a8) * w8 == int8(a8) * w8, the accumulator equals the
 * W8A8 one, so the output must match the TFLite W8A8 reference byte for byte.  This checks the
 * qmac16 datapath, the kernel and the weight/activation layout on real data; it does NOT check the
 * 16-bit dynamic range (covered by verify_gemm_random + verify_qmac8) nor TFLite's 16x8 rounding.
 *
 * For every layer it prints   W16 <layer> <M> <N> <K> <instret X0> <instret X1> <instret W16> <bad>
 * (X0 = qmac8 + software requant: the like-for-like comparison, W16 also requantises in software).
 * Run: spike --isa=rv64imc_zicntr --extlib=ext/libqmac8.so --extension=qmac8
 * ------------------------------------------------------------------------- */
#include <stdint.h>
#include "layer_kernels.h"
#include "htif.h"
#include "layers.h"

#define OUT_MAX 802816
#define A_MAX   1906688                      /* max M*Kp over the 21 layers */
static int8_t  out_buf[OUT_MAX] __attribute__((aligned(8)));
static int16_t a16[A_MAX] __attribute__((aligned(8)));

static long count_bad(const layer_t *L, const int8_t *out)
{
    long bad = 0, n = (long)L->M * L->N;
    for (long j = 0; j < n; j++) bad += (out[j] != L->y[j]);
    return bad;
}

int main(void)
{
    long total_bad = 0;
    uint64_t tot[3] = {0, 0, 0};
    for (int i = 0; i < NUM_LAYERS; i++) {
        const layer_t *L = &LAYERS[i];
        const long na = (long)L->M * L->Kp;
        if ((long)L->M * L->N > OUT_MAX || na > A_MAX) return 121;
        uint64_t t0 = rd_instret();
        run_layer(L, CFG_X0, out_buf);
        uint64_t t1 = rd_instret();
        long b0 = count_bad(L, out_buf);
        uint64_t t2 = rd_instret();
        run_layer(L, CFG_X1, out_buf);
        uint64_t t3 = rd_instret();
        long b1 = count_bad(L, out_buf);
        for (long j = 0; j < na; j++) a16[j] = (int16_t)L->a[j];
        uint64_t t4 = rd_instret();
        run_layer_w8a16(L, a16, out_buf);
        uint64_t t5 = rd_instret();
        long b2 = count_bad(L, out_buf);
        total_bad += b0 + b1 + b2;
        uint64_t v[8] = { (uint64_t)i, (uint64_t)L->M, (uint64_t)L->N, (uint64_t)L->K,
                          t1 - t0, t3 - t2, t5 - t4, (uint64_t)(b0 + b1 + b2) };
        tot[0] += v[4]; tot[1] += v[5]; tot[2] += v[6];
        htif_line("W16", v, 8);
    }
    htif_line("W16TOTAL", tot, 3);
    return total_bad ? (int)(total_bad > 120 ? 120 : total_bad) : 0;
}
