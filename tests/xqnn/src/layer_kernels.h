/* ---------------------------------------------------------------------------
 * layer_kernels.h - quantized GEMM-form layer kernels (conv via im2col, FC)
 * run on REAL ResNet-18 W8A8 layers (gen/layers.h).  Four configurations,
 * same semantics, bit-identical output:
 *
 *   B0  baseline RV64IMC        naive scalar MAC loop, software requant
 *   B1  software-optimised      2-channel register tile, 4x unrolled K,
 *                               software requant (no custom instructions)
 *   X0  RV64IMC + qmac8         same tile as B1, qmac8 MAC, software requant
 *   X1  RV64IMC + qmac8 + qreq  same tile as B1, qmac8 MAC, qreq requant
 *
 * B1, X0, X1 share one loop structure, so B1 -> X0 isolates qmac8 and
 * X0 -> X1 isolates qreq.
 *
 *   out[m][n] = requant( bias'[n] + sum_k A[m][k] * W[n][k] )
 *
 * A and W rows are Kp (K rounded up to 8) bytes apart and zero padded.
 * ------------------------------------------------------------------------- */
#ifndef LAYER_KERNELS_H
#define LAYER_KERNELS_H

#include <stdint.h>
#include "layer_t.h"

/* X1T = X1 with cache-blocked loop order (same instructions per MAC, same bytes) */
/* X2  = X1  + ldpi (post-increment load);  X2T = X1T + ldpi */
/* X4  = X1  + hardware zero-overhead loop (hwloop CSR, eliminates bne+addi per iter) */
enum { CFG_B0 = 0, CFG_B1 = 1, CFG_X0 = 2, CFG_X1 = 3, CFG_X1T = 4,
       CFG_X2 = 5, CFG_X2T = 6,
       CFG_X3 = 7,
       CFG_W16 = 8,
       CFG_X4 = 9 };   /* X4 = X1 + hwloop; X3 = 2x2 blocking; W16 = W8A16 qmac16 */

/* out is [M][N] int8 */
void run_layer(const layer_t *L, int cfg, int8_t *out);

/* W8A16 (qmac16): a16 is [M][Kp] int16, W is the layer's int8 weights; software requant.
 * Needs the Xqnn RTL/Spike extension (qmac16.lo/.hi). */
void run_layer_w8a16(const layer_t *L, const int16_t *a16, int8_t *out);

#endif
