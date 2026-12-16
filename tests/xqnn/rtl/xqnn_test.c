/* xqnn_test.c - directed + randomized verification of qmac8 / qreq on CV-Wally RTL.
 * Reference: src/tfl_requant.h (the same C reference used for the Spike extension).
 * Dependent chains of qmac8 into the same rd exercise the accumulator forwarding path.
 * Return value 0 = pass; otherwise the number of failing checks (capped at 100).      */
#include <stdint.h>
#include "tfl_requant.h"

static inline int64_t qmac8_i(int64_t acc, uint64_t a, uint64_t w)
{ __asm__(".insn r 0x0b, 0x0, 0x01, %0, %1, %2" : "+r"(acc) : "r"(a), "r"(w)); return acc; }
static inline int64_t qreq_i(int64_t acc, uint64_t p)
{ int64_t o; __asm__(".insn r 0x0b, 0x0, 0x02, %0, %1, %2" : "=r"(o) : "r"(acc), "r"(p)); return o; }

#define QM16(sfx, f3) static inline int64_t qmac16_##sfx(int64_t acc, uint64_t a, uint64_t w) \
    { __asm__(".insn r 0x0b, " #f3 ", 0x01, %0, %1, %2" : "+r"(acc) : "r"(a), "r"(w)); return acc; }
QM16(lo, 0x1)
QM16(hi, 0x2)

static uint32_t rs = 0x12345678u;
static uint32_t rnd(void) { rs = rs * 1664525u + 1013904223u; return rs; }
static uint64_t rnd64(void) { return ((uint64_t)rnd() << 32) | rnd(); }

static int32_t ref_mac(int32_t acc, uint64_t a, uint64_t w)
{
    for (int i = 0; i < 8; i++)
        acc += (int32_t)(int8_t)(a >> (8 * i)) * (int32_t)(int8_t)(w >> (8 * i));
    return acc;
}
static uint64_t pack(int32_t m, int sh, int zp, int amin, int amax)
{
    return (uint64_t)(uint32_t)m | ((uint64_t)(uint8_t)sh << 32) | ((uint64_t)(uint8_t)zp << 40)
         | ((uint64_t)(uint8_t)amin << 48) | ((uint64_t)(uint8_t)amax << 56);
}

int main(void)
{
    int fails = 0;
    if (qmac8_i(0, 0x0101010101010101ull, 0x0101010101010101ull) != 8) fails++;
    if (qmac8_i(5, 0x8080808080808080ull, 0x8080808080808080ull) != 5 + 8 * 16384) fails++;
    if (qmac8_i(-7, 0x7F7F7F7F7F7F7F7Full, 0x8080808080808080ull) != -7 - 8 * 127 * 128) fails++;
    for (int t = 0; t < 200; t++) {
        int64_t acc = (int32_t)rnd() >> 8;
        int32_t r = (int32_t)acc;
        for (int k = 0; k < 6; k++) {
            uint64_t a = rnd64(), w = rnd64();
            acc = qmac8_i(acc, a, w);
            r = ref_mac(r, a, w);
            if ((int32_t)acc != r || acc != (int64_t)r) { fails++; break; }
        }
    }
    /* qmac16.lo / .hi: 4 x int16 activation * int8 weight, 64-bit accumulate, weights from rs2[31:0] / rs2[63:32] */
    {
        uint64_t a = 0x8000FFFF7FFF0001ull;                        /* -32768, -1, 32767, 1 */
        if (qmac16_lo(0, a, 0x7F80FF0100000000ull | 0x7F80FF01ull) != -32768 * 127 + -1 * -128 + 32767 * -1 + 1 * 1) fails++;
        if (qmac16_hi(5, a, 0x7F80FF01FF020304ull) != 5 + (-32768) * 127 + (-1) * (-128) + 32767 * (-1) + 1 * 1) fails++;
        for (int t = 0; t < 400; t++) {
            int64_t acc = (int64_t)rnd64() >> (t % 40), r = acc;
            uint64_t aa = rnd64(), ww = rnd64();
            int hi = t & 1;
            for (int i = 0; i < 4; i++)
                r += (int64_t)(int16_t)(aa >> (16 * i)) * (int8_t)(ww >> ((hi ? 32 : 0) + 8 * i));
            int64_t g = hi ? qmac16_hi(acc, aa, ww) : qmac16_lo(acc, aa, ww);
            if (g != r) fails++;
            /* dependent chain through the accumulator forwarding path, mixed with qmac8 */
            int64_t c = qmac16_hi(qmac16_lo(acc, aa, ww), aa, ww);
            int64_t rc = acc;
            for (int h = 0; h < 2; h++)
                for (int i = 0; i < 4; i++)
                    rc += (int64_t)(int16_t)(aa >> (16 * i)) * (int8_t)(ww >> (32 * h + 8 * i));
            if (c != rc) fails++;
            if (qmac8_i(g, aa, ww) != (int64_t)ref_mac((int32_t)g, aa, ww)) fails++;
        }
    }
    static const int shifts[] = {-14, -9, -5, -1, 0, 1};
    for (int t = 0; t < 600; t++) {
        int sh = t < 300 ? shifts[t % 6] : (int)(rnd() % 16) - 14;
        int32_t acc = (int32_t)rnd() >> (8 + (rnd() % 8));
        if (sh > 0) acc >>= 4;
        int32_t m = (int32_t)(0x40000000u + (rnd() & 0x3FFFFFFFu));
        int zp = (int)(rnd() % 256) - 128;
        int amin = (t & 1) ? -128 : zp, amax = (t & 2) ? 127 : (zp + 20 > 127 ? 127 : zp + 20);
        if (amin > amax) { amin = -128; amax = 127; }
        if (qreq_i(acc, pack(m, sh, zp, amin, amax)) != (int64_t)tfl_requant_i8(acc, m, sh, zp, amin, amax)) fails++;
    }
    int32_t edge[] = {0, 1, -1, 2, -2, 3, -3, 127, -128, 129, -129, 65535, -65536, 1 << 24, -(1 << 24)};
    for (unsigned i = 0; i < sizeof edge / sizeof edge[0]; i++)
        for (int s = -8; s <= 0; s += 4)
            if (qreq_i(edge[i], pack(1 << 30, s, 0, -128, 127)) != (int64_t)tfl_requant_i8(edge[i], 1 << 30, s, 0, -128, 127)) fails++;
    return fails > 100 ? 100 : fails;
}
