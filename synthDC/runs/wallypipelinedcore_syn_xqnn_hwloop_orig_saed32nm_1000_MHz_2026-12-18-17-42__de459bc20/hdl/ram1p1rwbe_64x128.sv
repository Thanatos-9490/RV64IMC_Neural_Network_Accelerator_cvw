///////////////////////////////////////////
// ram1p1rwbe_64x128.sv
//
// Written:  James Stine james.stine@okstate.edu 28 January 2023
// Modified: David Harris
//
// Purpose: 64x128 single-port SRAM macro wrapper.
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2023-26 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

module ram1p1rwbe_64x128(
  input  logic          CLK,
  input  logic          CEB,
  input  logic          WEB,
  input  logic [5:0]    A,
  input  logic [127:0]  D,
  input  logic [127:0]  BWEB,
  output logic [127:0]  Q
);

  // replace "generic64x128RAM" with "TS1N..64X128.." module from your memory vendor
  // generic64x128RAM sramIP (.CLK, .CEB, .WEB, .A, .D, .BWEB, .Q);
  `ifdef SAED32_SRAM
    // Use one 64x8 macro per byte to preserve byte-write enables.
    genvar i;
    for (i = 0; i < 16; i++) begin : sram_byte
        SRAM1RW64x8 sramIP(
        .A(A), .CE(CLK), .WEB(WEB | BWEB[i*8]), .OEB(1'b0), .CSB(CEB),
        .I(D[i*8 +: 8]), .O(Q[i*8 +: 8]));
    end
  `else
    TS1N28HPCPSVTB64X128M4SW sramIP(.CLK, .CEB, .WEB, .A, .D, .BWEB, .Q);
  `endif

endmodule
