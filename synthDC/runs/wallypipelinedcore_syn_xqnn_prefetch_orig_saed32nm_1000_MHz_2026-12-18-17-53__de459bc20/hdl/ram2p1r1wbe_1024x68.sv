///////////////////////////////////////////
// ram2p1r1wbe_1024x68.sv
//
// Written:  James Stine james.stine@okstate.edu 28 January 2023
// Modified: David Harris
//
// Purpose: 1024x68 two-port SRAM macro wrapper.
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2023-26 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

module ram2p1r1wbe_1024x68(
  input  logic          CLKA,
  input  logic          CLKB,
  input  logic          CEBA,
  input  logic          CEBB,
  input  logic          WEBA,
  input  logic          WEBB,
  input  logic [9:0]    AA,
  input  logic [9:0]    AB,
  input  logic [67:0]   DA,
  input  logic [67:0]   DB,
  input  logic [67:0]   BWEBA,
  input  logic [67:0]   BWEBB,
  output logic [67:0]   QA,
  output logic [67:0]   QB
);

  // replace "generic1024x68RAM" with "TSDN..1024X68.." module from your memory vendor
  // generic1024x68RAM sramIP (.CLKA, .CLKB, .CEBA, .CEBB, .WEBA, .WEBB,
  //          .AA, .AB, .DA, .DB, .BWEBA, .BWEBB, .QA, .QB);
  `ifdef SAED32_SRAM
  // Eight depth banks and three width slices form a 1024x96 physical memory.
  logic [95:0] DAPad, DBPad, BWEBAPad, BWEBBPad;
  logic [95:0] QABank [0:7];
  logic [95:0] QBBank [0:7];
  logic [95:0] QAPad, QBPad;
  logic [2:0]  AABankQ, ABBankQ;

  assign DAPad     = {28'b0, DA};
  assign DBPad     = {28'b0, DB};
  assign BWEBAPad  = {28'b0, BWEBA};
  assign BWEBBPad  = {28'b0, BWEBB};
  assign QAPad     = QABank[AABankQ];
  assign QBPad     = QBBank[ABBankQ];
  assign QA        = QAPad[67:0];
  assign QB        = QBPad[67:0];

  always_ff @(posedge CLKA)
      if (!CEBA) AABankQ <= AA[9:7];
  always_ff @(posedge CLKB)
      if (!CEBB) ABBankQ <= AB[9:7];

  genvar bank, slice;
  for (bank = 0; bank < 8; bank++) begin : depth_bank
      localparam logic [2:0] BANK_ID = bank;
      for (slice = 0; slice < 3; slice++) begin : width_slice
      SRAM2RW128x32 sramIP(
          .A1(AA[6:0]), .A2(AB[6:0]), .CE1(CLKA), .CE2(CLKB),
          .WEB1(WEBA | ~(|BWEBAPad[slice*32 +: 32])),
          .WEB2(WEBB | ~(|BWEBBPad[slice*32 +: 32])),
          .OEB1(1'b0), .OEB2(1'b0),
          .CSB1(CEBA | (AA[9:7] != BANK_ID)),
          .CSB2(CEBB | (AB[9:7] != BANK_ID)),
          .I1(DAPad[slice*32 +: 32]), .I2(DBPad[slice*32 +: 32]),
          .O1(QABank[bank][slice*32 +: 32]),
          .O2(QBBank[bank][slice*32 +: 32]));
      end
  end
  `else
  TSDN28HPCPA1024X68M4MW sramIP(.CLKA, .CLKB, .CEBA, .CEBB, .WEBA, .WEBB,
    .AA, .AB, .DA, .DB, .BWEBA, .BWEBB, .QA, .QB,
    .RTSEL(2'b01), .WTSEL(2'b01), .VG(1'b1), .VS(1'b1)); // timing and voltage settings required by the datasheet
  `endif

endmodule
