/* ---------------------------------------------------------------------------
 * cache_probe.c - directed access pattern with a hand-computed answer for the
 * cache simulator (ext/cachesweep.cc).  tests/test_cachesweep.py runs it.
 *
 * Only the probe loads touch memory: the line base lives in a register and all
 * offsets are compile-time constants, so a 1-set / 4-way / 64 B cache sees
 * exactly the lines  A B C D A E B  (A..E = 5 distinct 64-byte lines).
 *
 *   LRU : A B C D miss(4); A hit; E evicts B (LRU); B miss      -> 6 misses
 *   FIFO: A B C D miss(4); A hit; E evicts A (oldest); B hit    -> 5 misses
 *   PLRU: A->w0 B->w1 C->w2 D->w3, A hit points the tree to the upper pair,
 *         E evicts C (way 2), B hit                             -> 5 misses
 * -DBLOCK=1 runs  A B A C A B  instead, on a 2-way / 1-set / 64 B cache:
 *   LRU : A B miss; A hit; C evicts B; A hit; B evicts C        -> 4 misses
 *   FIFO: A B miss; A hit; C evicts A; A evicts B; B evicts C   -> 5 misses
 * Each block is a separate build so no cache state leaks between them.
 * ------------------------------------------------------------------------- */
#include <stdint.h>

volatile uint8_t phase_mark[64] __attribute__((aligned(64)));
static volatile uint8_t probe[8 * 64] __attribute__((aligned(64)));

#ifndef BLOCK
#define BLOCK 0
#endif
#define LD(i) ((void)*(volatile uint8_t *)(base + (i) * 64))

int main(void)
{
    const uintptr_t base = (uintptr_t)probe;
    phase_mark[0] = 1;
#if BLOCK == 0
    LD(0); LD(1); LD(2); LD(3); LD(0); LD(4); LD(1);      /* A B C D A E B */
#else
    LD(0); LD(1); LD(0); LD(2); LD(0); LD(1);             /* A B A C A B */
#endif
    phase_mark[63] = 1;
    return 0;
}
