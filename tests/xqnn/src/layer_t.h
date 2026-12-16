/* ---------------------------------------------------------------------------
 * layer_t.h - descriptor of one GEMM-form layer (conv via im2col, or FC).
 *
 *   out[M][N] = requant( bias[n] + sum_k A[m][k] * W[n][k] )
 *
 * A and W rows are Kp (K rounded up to 8) bytes apart and zero padded.
 * Used by gen/layers.h (21 stand-alone layers, A = pre-built im2col matrix) and
 * by gen/model.h (full network, A = im2col buffer filled at run time).
 * ------------------------------------------------------------------------- */
#ifndef LAYER_T_H
#define LAYER_T_H
#include <stdint.h>

typedef struct {
    const char *name;
    int M, N, K, Kp;   /* out[M][N] = A[M][Kp] * W[N][Kp]^T; K true, Kp = K rounded up to 8 */
    int out_zp, act_min, act_max;
    const int8_t *a, *w, *y;
    const int32_t *bias, *mult;
    const int8_t *shift;
    const uint64_t *packed;          /* per-channel qreq operand */
} layer_t;

#endif
