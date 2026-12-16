/* run_layers16.c - the W8A16 (qmac16) kernel on the REAL int16 activations of the TFLite 16x8 ResNet-18,
 * checked byte for byte against the TFLite interpreter output (gen16/, scripts/export_layers_w8a16.py).
 * Prints  L16 <layer> <M> <N> <K> <instret> <mismatches>  per layer.  Exit code = total mismatches.
 * Run: spike --isa=rv64imc_zicntr --extlib=ext/libqmac8.so --extension=qmac8 */
#include <stdint.h>
#include "htif.h"
#include "layer16.h"
#include "layers16.h"

#define OUT_MAX 802816
static int16_t out_buf[OUT_MAX] __attribute__((aligned(8)));

int main(void)
{
    long total_bad = 0;
    uint64_t tot = 0;
    for (int i = 0; i < NUM_LAYERS16; i++) {
        const layer16_t *L = &LAYERS16[i];
        const long n = (long)L->M * L->N;
        if (n > OUT_MAX) return 121;
        uint64_t t0 = rd_instret();
        run_layer16(L, out_buf);
        uint64_t t1 = rd_instret();
        long bad = 0;
        for (long j = 0; j < n; j++) bad += (out_buf[j] != L->y[j]);
        total_bad += bad;
        tot += t1 - t0;
        uint64_t v[6] = { (uint64_t)i, (uint64_t)L->M, (uint64_t)L->N, (uint64_t)L->K, t1 - t0, (uint64_t)bad };
        htif_line("L16", v, 6);
    }
    htif_line("L16TOTAL", &tot, 1);
    return total_bad ? (int)(total_bad > 120 ? 120 : total_bad) : 0;
}
