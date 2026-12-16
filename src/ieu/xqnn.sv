///////////////////////////////////////////////////////////////////////////////////////////////
// xqnn.sv
//
// Purpose: Xqnn custom extension for quantized neural-network inference (ACA term project)
//   qmac16 rd, rs1, rs2  custom-0 (0x0b), funct7=0000001, funct3=001 (weights rs2[31:0]) / 010 (weights rs2[63:32])
//       rd = rd + sum_{i=0..3} int16(rs1[16i+15:16i]) * int8(W[i])      (64-bit accumulate, W8A16)
//   qmac8 rd, rs1, rs2   custom-0 (0x0b), funct7=0000001, funct3=000
//       rd = sext32( (int32)rd + sum_{i=0..7} int8(rs1[8i+7:8i]) * int8(rs2[8i+7:8i]) )
//   qreq  rd, rs1, rs2   custom-0 (0x0b), funct7=0000010, funct3=000
//       rs1 = int32 accumulator
//       rs2 = {amax[63:56], amin[55:48], zp[47:40], shift[39:32], mult[31:0]}  (all signed)
//       rd  = sext8( clamp( RDBPOT( SRDHM( acc << max(shift,0), mult ), max(-shift,0) ) + zp, amin, amax ) )
//   Bit-exact with TFLite/gemmlowp MultiplyByQuantizedMultiplier (ACA_project/src/tfl_requant.h)
//   and with the Spike model ACA_project/ext/qmac8.cc.
//   Both are executed in the Execute stage, combinationally, and merged into IEUResultE so they
//   forward from the Memory stage exactly like ALU results (no bubble in an accumulate chain).
//   Shift amounts outside [-31,31] are saturated to 31 (Spike leaves the left shift > 31 undefined).
//
// Written for the ACA term project on CORE-V Wally.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
///////////////////////////////////////////////////////////////////////////////////////////////

module xqnn #(parameter XLEN = 64) (
  input  logic [XLEN-1:0] SrcA,      // rs1: packed activations (qmac8/qmac16) or int32 accumulator (qreq)
  input  logic [XLEN-1:0] SrcB,      // rs2: packed weights (qmac8/qmac16) or packed requant parameters (qreq)
  input  logic [XLEN-1:0] SrcC,      // rd as source: accumulator of qmac8 / qmac16
  input  logic [2:0]      Funct3,    // qmac: 000 = qmac8, 001 = qmac16 (weights rs2[31:0]), 010 = qmac16 (weights rs2[63:32])
  input  logic            QmacE,     // qmac8 or qmac16 selected
  input  logic            QreqE,     // qreq selected
  output logic [XLEN-1:0] ResultE    // result to merge into IEUResultE
);

  /////////////////////// qmac8 / qmac16 (shared multipliers) ///////////////////////
  // Eight 9x8 signed multipliers.  The 9th bit of the activation operand is the sign for qmac8 and for the
  // high byte of a qmac16 activation, and 0 for the (unsigned) low byte of a qmac16 activation:
  //   int16(A) * W = (int8(A_hi) * W) << 8  +  (uint8(A_lo) * W)
  // so qmac16 only changes the operand wiring and the final adder tree (the << 8 is wired, not logic).
  logic              Mode16, HiW;
  logic signed [8:0]  OpA [7:0];
  logic signed [7:0]  OpW [7:0];
  logic signed [16:0] Prod [7:0];
  logic signed [31:0] MacSum;
  logic        [31:0] MacResult;
  logic signed [63:0] Mac16Sum;
  logic        [63:0] Mac16Result;
  assign Mode16 = (Funct3[1:0] != 2'b00);
  assign HiW    = Funct3[1];
  always_comb begin
    MacSum   = $signed(SrcC[31:0]);
    Mac16Sum = $signed(SrcC);
    for (int j = 0; j < 8; j++) begin
      if (Mode16) begin
        // multiplier j: activation byte j (low byte for even j, high byte for odd j), weight (j/2) of the selected half
        OpA[j] = (j % 2 == 0) ? {1'b0, SrcA[8*j +: 8]} : {SrcA[8*j+7], SrcA[8*j +: 8]};
        OpW[j] = HiW ? SrcB[32 + 8*(j/2) +: 8] : SrcB[8*(j/2) +: 8];
      end else begin
        OpA[j] = {SrcA[8*j+7], SrcA[8*j +: 8]};
        OpW[j] = SrcB[8*j +: 8];
      end
      Prod[j] = OpA[j] * OpW[j];
      MacSum  = MacSum + 32'(Prod[j]);
    end
    for (int i = 0; i < 4; i++)
      Mac16Sum = Mac16Sum + 64'(Prod[2*i]) + (64'(Prod[2*i+1]) <<< 8);
  end
  assign MacResult   = MacSum;
  assign Mac16Result = Mac16Sum;

  /////////////////////////////// qreq ////////////////////////////////
  logic signed [31:0] Acc, Mult, Shifted, Srdhm, Rdbp;
  logic signed [7:0]  Shift8, Zp, AMin, AMax;
  logic        [4:0]  LShift, RShift;
  logic signed [63:0] AB, Nudged, Quot;
  logic signed [31:0] RoundMask, Rem, Thr;
  logic signed [32:0] Biased, Clamped;
  logic        [7:0]  ReqResult;

  assign Acc    = SrcA[31:0];
  assign Mult   = SrcB[31:0];
  assign Shift8 = SrcB[39:32];
  assign Zp     = SrcB[47:40];
  assign AMin   = SrcB[55:48];
  assign AMax   = SrcB[63:56];

  // shift > 0: left shift of the accumulator; shift <= 0: rounding right shift after the multiply
  assign LShift = (Shift8 > 31)  ? 5'd31 : (Shift8 > 0)  ? Shift8[4:0]  : 5'd0;
  assign RShift = (Shift8 < -31) ? 5'd31 : (Shift8 <= 0) ? 5'(-Shift8) : 5'd0;

  assign Shifted = Acc <<< LShift;

  // SaturatingRoundingDoublingHighMul
  assign AB     = 64'(Shifted) * 64'(Mult);
  assign Nudged = AB + ((AB >= 0) ? 64'sd1073741824 : (64'sd1 - 64'sd1073741824));
  // division by 2^31 truncating toward zero
  assign Quot   = (Nudged < 0) ? ((Nudged + 64'sd2147483647) >>> 31) : (Nudged >>> 31);
  assign Srdhm  = (Shifted == 32'sh80000000 && Mult == 32'sh80000000) ? 32'sh7FFFFFFF : Quot[31:0];

  // RoundingDivideByPOT (round to nearest, ties away from zero)
  assign RoundMask = (32'sd1 <<< RShift) - 32'sd1;
  assign Rem       = Srdhm & RoundMask;
  assign Thr       = (RoundMask >>> 1) + ((Srdhm < 0) ? 32'sd1 : 32'sd0);
  assign Rdbp      = (Srdhm >>> RShift) + ((Rem > Thr) ? 32'sd1 : 32'sd0);

  assign Biased    = 33'(Rdbp) + 33'(Zp);
  assign Clamped   = (Biased < 33'(AMin)) ? 33'(AMin) : (Biased > 33'(AMax)) ? 33'(AMax) : Biased;
  assign ReqResult = Clamped[7:0];

  /////////////////////////////// result //////////////////////////////
  always_comb
    if (QreqE)       ResultE = {{(XLEN-8){ReqResult[7]}}, ReqResult};
    else if (Mode16) ResultE = Mac16Result;                         // qmac16: full 64-bit accumulator
    else             ResultE = {{(XLEN-32){MacResult[31]}}, MacResult};  // qmac8
  // QmacE is not needed to form the data (the datapath selects ResultE with QmacE | QreqE)
  logic unused;
  assign unused = QmacE;
endmodule
