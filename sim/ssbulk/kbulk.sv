// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// pocket_mem_mux and sram_port as the CD core wires them, alone, for sim/ssbulk: tools/ss_gen.py makes a save state
// netlist of this, with the CD build's --free and --quiet for the two (gen.sh). The console side is the fix fetch only.
module kbulk(
    input             CLK_96M,
    input             CLK_48M,
    input             MEM_INIT,
    input             nRESET,
    input             PCK2,
    input      [15:0] S_LATCH,
    output     [15:0] SROM_DATA,
    output            ss_idle,

    input             ss_bk_req,
    input             ss_bk_we,
    input       [1:0] ss_bk_chip,
    input      [24:0] ss_bk_addr,
    input      [15:0] ss_bk_wdata,
    output     [15:0] ss_bk_rdata,
    output            ss_bk_ack,

    inout      [15:0] dram_dq,
    output     [12:0] dram_a,
    output      [1:0] dram_dqm,
    output      [1:0] dram_ba,
    output            dram_we_n,
    output            dram_ras_n,
    output            dram_cas_n,
    output            dram_cke,
    output            dram_clk,

    output     [16:0] sram_a,
    inout      [15:0] sram_dq,
    output            sram_oe_n,
    output            sram_we_n,
    output            sram_ub_n,
    output            sram_lb_n
);

wire        fx_req, fx_we, fx_ack, ss_fx_req, ss_fx_ack;
wire [16:0] fx_word;
wire  [1:0] fx_be;
wire [15:0] fx_wdata, fx_rdata;
wire [15:0] cram0_dq, cram1_dq;

pocket_mem_mux #(.CD_BUILD(1)) SDRAM_MUX (
    .CLK(CLK_96M), .MEM_INIT(MEM_INIT), .nRESET(nRESET), .nSYSTEM_G(1'b1), .SYSTEM_CDx(1'b1),
    .M68K_ADDR(20'd0), .M68K_DATA(16'd0), .nAS(1'b1), .nLDS(1'b1), .nUDS(1'b1), .nROMOE(1'b1), .nPORTOE(1'b1),
    .nSROMOE(1'b1), .P2ROM_ADDR(27'd0), .PROM_DATA(), .PROM_DATA_READY(),
    .PCK2(PCK2), .S_LATCH(S_LATCH), .FIX_BANK(2'd0), .FIX_EN(1'b1), .SROM_DATA(SROM_DATA),
    .BK_RD(1'b0), .BK_WR(2'b00), .bk_req(1'b0), .bk_we(1'b0), .bk_addr(15'd0), .bk_wdata(16'd0), .bk_ack(),
    .bk_rdata(), .ROM_COPY_BUSY(),
    .PCK1(1'b0), .CROM_ADDR(27'd0), .SPR_EN(1'b0), .CR_DOUBLE(), .REFRESH_EN(1'b0),
    .DL_EN(1'b0), .DL_DATA(16'd0), .DL_ADDR(27'd0), .DL_WR(1'b0), .DL_INDEX(8'd0), .dl_overflow(), .dbg_c0(),
    .CD_TR_AREA(3'd0), .CD_EXT_WR(1'b0), .CD_EXT_RD(1'b0), .CD_EXT_WR_READY(), .CD_USE_FIX(1'b0),
    .CD_TR_RD_FIX(1'b0), .CD_TR_WR_FIX(1'b0), .CD_BANK_SPR(2'd0), .CD_USE_SPR(1'b0), .CD_TR_RD_SPR(1'b0),
    .CD_TR_WR_SPR(1'b0), .CD_TR_WR_PCM(1'b0), .CD_BANK_PCM(1'b0), .CD_FIX_DTACK(),
    .DMA_ADDR_OUT(24'd0), .DMA_ADDR_IN(24'd0), .DMA_DATA_OUT(16'd0), .DMA_RUNNING(1'b0), .DMA_SDRAM_BUSY(),
    .adpcma_addr(25'd0), .adpcma_dout(), .adpcma_req(1'b0), .adpcma_ack(),
    .adpcmb_addr(25'd0), .adpcmb_dout(), .adpcmb_req(1'b0), .adpcmb_ack(), .v2_offset(24'd0),
    .m1_addr(19'd0), .m1_dout(), .m1_req(1'b0), .m1_ack(),
    .fx_req(fx_req), .fx_we(fx_we), .fx_word(fx_word), .fx_be(fx_be), .fx_wdata(fx_wdata), .fx_ack(fx_ack),
    .fx_rdata(fx_rdata), .ss_fx_req(ss_fx_req), .ss_fx_ack(ss_fx_ack),
    .rw_valid(1'b0), .rw_word(25'd0), .rw_data(16'd0), .rw_take(), .rr_req(1'b0), .rr_word(25'd0), .rr_done(), .rr_data(),
    .dram_dq(dram_dq), .dram_a(dram_a), .dram_dqm(dram_dqm), .dram_ba(dram_ba), .dram_we_n(dram_we_n),
    .dram_ras_n(dram_ras_n), .dram_cas_n(dram_cas_n), .dram_cke(dram_cke), .dram_clk(dram_clk),
    .cram0_a(), .cram0_dq(cram0_dq), .cram0_wait(1'b0), .cram0_clk(), .cram0_adv_n(), .cram0_cre(), .cram0_ce0_n(),
    .cram0_ce1_n(), .cram0_oe_n(), .cram0_we_n(), .cram0_ub_n(), .cram0_lb_n(),
    .cram1_a(), .cram1_dq(cram1_dq), .cram1_wait(1'b0), .cram1_clk(), .cram1_adv_n(), .cram1_cre(), .cram1_ce0_n(),
    .cram1_ce1_n(), .cram1_oe_n(), .cram1_we_n(), .cram1_ub_n(), .cram1_lb_n(),
    .ss_idle(ss_idle), .ss_bk_req(ss_bk_req), .ss_bk_we(ss_bk_we), .ss_bk_chip(ss_bk_chip), .ss_bk_addr(ss_bk_addr),
    .ss_bk_wdata(ss_bk_wdata), .ss_bk_rdata(ss_bk_rdata), .ss_bk_ack(ss_bk_ack)
);

sram_port SRAM_PORT (
    .clk(CLK_48M), .req(fx_req), .we(fx_we), .word(fx_word), .be(fx_be), .wdata(fx_wdata), .ack(fx_ack),
    .rdata(fx_rdata), .ss_req(ss_fx_req), .ss_we(ss_bk_we), .ss_word(ss_bk_addr[16:0]), .ss_wdata(ss_bk_wdata),
    .ss_ack(ss_fx_ack),
    .sram_a(sram_a), .sram_dq(sram_dq), .sram_oe_n(sram_oe_n), .sram_we_n(sram_we_n), .sram_ub_n(sram_ub_n),
    .sram_lb_n(sram_lb_n)
);

endmodule
