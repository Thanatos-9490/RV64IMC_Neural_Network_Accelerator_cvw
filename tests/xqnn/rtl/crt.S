# Minimal bare-metal startup for the Xqnn RTL tests (CV-Wally, M-mode, no HTIF console).
# Result convention (testbench): store to tohost: 1 = pass, (code << 1) | 1 = fail.
# On any trap: tohost = (((mepc & 0xffffff) << 8) | mcause) << 1 | 1, so the failure shows where and why.
  .section ".text.init"
  .globl _start
_start:
  la t0, trap
  csrw mtvec, t0
.option push
.option norelax
  la gp, __global_pointer$
.option pop
  la sp, _stack_top
  call main
  slli a0, a0, 1
  ori a0, a0, 1
  la t0, tohost
  sd a0, 0(t0)
1: j 1b
  .align 2
trap:
  csrr t1, mcause
  csrr t2, mepc
  slli t2, t2, 8
  or t1, t1, t2
  slli t1, t1, 1
  ori t1, t1, 1
  la t0, tohost
  sd t1, 0(t0)
1: j 1b
  .section ".tohost","aw",@progbits
  .align 6
  .globl tohost
tohost: .dword 0
  .align 6
  .globl fromhost
fromhost: .dword 0
  .section .bss
  .align 4
  .space 65536
_stack_top:
