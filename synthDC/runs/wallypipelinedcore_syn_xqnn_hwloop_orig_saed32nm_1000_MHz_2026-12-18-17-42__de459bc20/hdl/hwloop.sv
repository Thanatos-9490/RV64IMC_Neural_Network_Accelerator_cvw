///////////////////////////////////////////
// hwloop.sv
//
// Purpose: Xqnn Hardware Zero-Overhead Loop Unit.
//
//   Eliminates branch + decrement overhead from the GEMM inner loop.
//   When enabled (XQNN_HWLOOP_SUPPORTED=1), the CPU exposes 3 custom
//   M-mode CSRs:
//
//     CSR 0xBC0  lp_count  (R/W): loop iteration count; write N to run N times
//     CSR 0xBC1  lp_start  (R/W): loop start PC (normally set automatically)
//     CSR 0xBC2  lp_end    (R/W): loop end PC
//
//   Loop setup (software):
//     csrw  lp_end,   <end_label>   ; set end PC
//     csrwi lp_count, N             ; set count → hardware captures PC+4 as lp_start
//     <loop body>
//     <end_label>:                  ; when PCF == lp_end → redirect to lp_start, lp_count--
//
//   Hardware behaviour:
//     - Every cycle in Fetch stage: if PCF == LP_END_REGW && LP_COUNT_REGW > 0
//       → override PC selection with LP_START_REGW, decrement LP_COUNT_REGW.
//     - When LP_COUNT_REGW reaches 0, loop falls through normally.
//     - csrw lp_count automatically captures (PCM+4) as LP_START_REGW
//       so the loop body starts at the instruction after the csrw.
//
//   ISA justification:
//     X2 inner loop (GEMM, 16 MACs/iter) spends 16.1% of instructions on
//     branch+loop-counter.  Hardware loop eliminates 2 instr/iter (bne + addi):
//       X2: 3 ldpi + 2 qmac8 + 1 bne + 1 addi_cnt = 7 insns/iter
//       X4: 3 ldpi + 2 qmac8                        = 5 insns/iter  → 1.4× gain
//
// A component of the CORE-V-WALLY RV64IMC Xqnn project.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
///////////////////////////////////////////

module hwloop import cvw::*; #(parameter cvw_t P) (
  input  logic              clk, reset,
  // CSR write interface (from privileged/csrm)
  input  logic              WriteLP_COUNTM,  // csrw lp_count in Memory stage
  input  logic              WriteLP_STARTM,  // csrw lp_start in Memory stage
  input  logic              WriteLP_ENDM,    // csrw lp_end   in Memory stage
  input  logic [P.XLEN-1:0] CSRWriteValM,    // value being written
  input  logic [P.XLEN-1:0] PCLinkM,         // PC+4 of the csrw insn → auto lp_start
  // PC from Fetch stage
  input  logic [P.XLEN-1:0] PCF,             // current fetch PC
  input  logic              StallF,          // stall signal
  input  logic              FlushD,          // flush signal
  // Output
  output logic              HWLoopRedirectF, // 1 → redirect PCNextF to LP_START
  output logic [P.XLEN-1:0] LP_START_REGW,  // loop start PC (exposed to CSR read)
  output logic [P.XLEN-1:0] LP_END_REGW,    // loop end PC
  output logic [P.XLEN-1:0] LP_COUNT_REGW   // remaining iterations
);

  logic [P.XLEN-1:0] LPCountNext;
  logic              LoopHit;

  // Detect loop-end: PCF has reached the end address and count > 0
  assign LoopHit = (PCF == LP_END_REGW) && (LP_COUNT_REGW != '0);

  // Output redirect
  assign HWLoopRedirectF = LoopHit;

  // lp_start: written explicitly by csrw, or auto-captured as PCLinkM when
  // csrw lp_count is executed (the instruction after csrw is the loop start)
  always_ff @(posedge clk or posedge reset)
    if (reset)
      LP_START_REGW <= '0;
    else if (WriteLP_STARTM)
      LP_START_REGW <= CSRWriteValM;
    else if (WriteLP_COUNTM)
      LP_START_REGW <= PCLinkM;  // auto-capture: loop starts right after csrw

  // lp_end register
  always_ff @(posedge clk or posedge reset)
    if (reset)
      LP_END_REGW <= '0;
    else if (WriteLP_ENDM)
      LP_END_REGW <= CSRWriteValM;

  // lp_count register: decrement on loop-hit, write on csrw
  assign LPCountNext = WriteLP_COUNTM ? CSRWriteValM :
                       (LoopHit && ~StallF) ? LP_COUNT_REGW - 1 :
                       LP_COUNT_REGW;

  always_ff @(posedge clk or posedge reset)
    if (reset)
      LP_COUNT_REGW <= '0;
    else if (~StallF || WriteLP_COUNTM)
      LP_COUNT_REGW <= LPCountNext;

endmodule
