/* layer16.h - W8A16 GEMM-form layer (real TFLite 16x8 ResNet-18): int16 activations, int8 weights,
 * int64 bias, int16 output.   out[m][n] = clamp(MulQ64(bias[n] + sum_k A[m][k]*W[n][k], mult[n], shift[n])) */
#ifndef LAYER16_H
#define LAYER16_H
#include <stdint.h>

typedef struct {
    const char *name;
    int M, N, K, Kp;
    int act_min, act_max;
    const int16_t *a;
    const int8_t *w;
    const int16_t *y;
    const int64_t *bias;
    const int32_t *mult;
    const int8_t *shift;
} layer16_t;

/* TFLite MultiplyByQuantizedMultiplier(int64 x, int32 mult, int shift), the 16x8 reference path. */
static inline int32_t tfl_mulq64(int64_t x, int32_t mult, int shift)
{
    int32_t red = (mult < 0x7FFF0000) ? ((mult + (1 << 15)) >> 16) : 0x7FFF;
    int total = 15 - shift;
    int64_t r = (x * (int64_t)red + ((int64_t)1 << (total - 1))) >> total;
    if (r < INT32_MIN) r = INT32_MIN;
    if (r > INT32_MAX) r = INT32_MAX;
    return (int32_t)r;
}

/* qmac16 kernel, 64-bit accumulator, requant per TFLite 16x8.  out is [M][N] int16. */
void run_layer16(const layer16_t *L, int16_t *out);

#endif
