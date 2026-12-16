/* ldpi_test.c - ldpi rd, imm(rs1): rd = mem64[rs1]; rs1 += imm   (custom-1, I-type), CV-Wally RTL.
 * Directed (+8, 0, negative, back-to-back streams, use of rd and of the updated base in the very next instruction)
 * plus a randomized stream against C.  Return 0 = pass. */
#include <stdint.h>

static uint64_t buf[64] __attribute__((aligned(64)));
static uint32_t rs = 0xC0FFEE11u;
static uint32_t rnd(void) { rs = rs * 1664525u + 1013904223u; return rs; }

#define LDPI(v, p, imm) __asm__ volatile(".insn i 0x2b, 0x0, %0, " #imm "(%1)" : "=&r"(v), "+r"(p) : : "memory")

int main(void)
{
    int fails = 0;
    for (int i = 0; i < 64; i++) buf[i] = 0x0101010101010101ull * (uint64_t)(i + 1) ^ ((uint64_t)i << 40);
    {
        uintptr_t p = (uintptr_t)&buf[4]; uint64_t v;
        LDPI(v, p, 8);   if (v != buf[4] || p != (uintptr_t)&buf[5]) fails++;
        LDPI(v, p, 0);   if (v != buf[5] || p != (uintptr_t)&buf[5]) fails++;
        LDPI(v, p, 16);  if (v != buf[5] || p != (uintptr_t)&buf[7]) fails++;
        LDPI(v, p, -24); if (v != buf[7] || p != (uintptr_t)&buf[4]) fails++;
    }
    {   /* stream: each ldpi uses the base updated by the previous one, immediately */
        uintptr_t p = (uintptr_t)&buf[0]; uint64_t s = 0, ref = 0, v;
        for (int i = 0; i < 64; i++) { LDPI(v, p, 8); s += v; ref += buf[i]; }
        if (s != ref || p != (uintptr_t)&buf[64]) fails++;
    }
    {   /* two interleaved streams (as the GEMM inner loop does) with a dot-product-like consumer */
        uintptr_t a = (uintptr_t)&buf[0], b = (uintptr_t)&buf[32]; uint64_t x, y, acc = 0, ref = 0;
        for (int i = 0; i < 32; i++) { LDPI(x, a, 8); LDPI(y, b, 8); acc += x ^ y; ref += buf[i] ^ buf[32 + i]; }
        if (acc != ref) fails++;
    }
    for (int it = 0; it < 500; it++) {
        int idx = rnd() % 60; uintptr_t p = (uintptr_t)&buf[idx]; uint64_t v;
        LDPI(v, p, 8);
        if (v != buf[idx] || p != (uintptr_t)&buf[idx + 1]) fails++;
        LDPI(v, p, 16);
        if (v != buf[idx + 1] || p != (uintptr_t)&buf[idx + 3]) fails++;
    }
    return fails > 100 ? 100 : fails;
}
