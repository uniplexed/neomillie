// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// The save state engine for neogeo_pocket_ss, its parameters taken from the netlist's .svh (tools/ss_gen.py), so
// core_top.v, which is Verilog, instantiates it with plain ports. NEOGEO_SS builds only.
`include "neogeo_pocket_ss.svh"
`ifdef NEOGEO_CD
  `define SS_MEM_DW 32               // the CD audio buffer
`else
  `define SS_MEM_DW 26
`endif
module ss_core (
    input         clk_74a,
    input         CLK_96M,
    input         CLK_48M,
    input  [31:0] bridge_addr,
    input         bridge_rd,
    input         bridge_wr,
    input  [31:0] bridge_wr_data,
    output [31:0] bridge_rd_data,
    output [31:0] savestate_addr,
    output [31:0] savestate_size,
    output [31:0] savestate_maxloadsize,
    input         savestate_start,
    output        savestate_start_ack,
    output        savestate_start_busy,
    output        savestate_start_ok,
    output        savestate_start_err,
    input         savestate_load,
    output        savestate_load_ack,
    output        savestate_load_busy,
    output        savestate_load_ok,
    output        savestate_load_err,
    input         ss_quiet,
    output        ss_freeze,
    output        ss_restore,
    output  [4:0] ss_mem_sel,
    output [15:0] ss_mem_addr,
    output [`SS_MEM_DW-1:0] ss_mem_wdata,
    output        ss_mem_we,
    output        ss_mem_rd,
    input  [`SS_MEM_DW-1:0] ss_mem_rdata,
    output        ss_shift_CLK_48M,
    output        ss_si_CLK_48M,
    input         ss_so_CLK_48M,
    output        ss_shift_CLK_48M_neg,
    output        ss_si_CLK_48M_neg,
    input         ss_so_CLK_48M_neg,
    output        ss_shift_CLK_96M,
    output        ss_si_CLK_96M,
    input         ss_so_CLK_96M,
    output        ss_bk_req,
    output        ss_bk_we,
    output  [1:0] ss_bk_chip,
    output [24:0] ss_bk_addr,
    output [15:0] ss_bk_wdata,
    input  [15:0] ss_bk_rdata,
    input         ss_bk_ack,
    output        ss_busy
);
    localparam int NRAM = `NEOGEO_POCKET_SS_RAMS;
    localparam int RAM_AW [NRAM] = `NEOGEO_POCKET_SS_RAM_AW;
    localparam int RAM_DW [NRAM] = `NEOGEO_POCKET_SS_RAM_DW;

    // The bulk regions: pocket/mem_map.svh's places, as 16-bit words (chips: 0 CRAM0, 1 CRAM1, 2 SDRAM, 3 SRAM)
`ifdef NEOGEO_CD
    localparam int NBK = 4;                                       // PROG, PCM, SPR, FIX; the CD's Z80 RAM is in M10K
    localparam int BK_LW   [NBK] = '{20, 19, 21, 16};
    localparam int BK_CHIP [NBK] = '{0, 1, 2, 3};
    localparam int BK_BASE [NBK] = '{0, 0, 0, 0};
`else
    localparam int NBK = 1;                                       // the MVS backup RAM, 64 KB
    localparam int BK_LW   [NBK] = '{15};
    localparam int BK_CHIP [NBK] = '{0};
    localparam int BK_BASE [NBK] = '{'hD20000 >> 1};
`endif

    ss_engine #(
        .BASE(32'h9000_0000), .N48(`NEOGEO_POCKET_SS_BITS_CLK_48M), .N48N(`NEOGEO_POCKET_SS_BITS_CLK_48M_NEG),
        .N96(`NEOGEO_POCKET_SS_BITS_CLK_96M), .NRAM(NRAM), .RAM_AW(RAM_AW), .RAM_DW(RAM_DW),
        .RAM_SAVE(`NEOGEO_POCKET_SS_RAM_SAVE), .TAG(`NEOGEO_POCKET_SS_HASH), .MDW(`SS_MEM_DW),
        .NBK(NBK), .BK_LW(BK_LW), .BK_CHIP(BK_CHIP), .BK_BASE(BK_BASE)
    ) engine (.*, .ss_go(1'b1), .ss_at_go());
endmodule
