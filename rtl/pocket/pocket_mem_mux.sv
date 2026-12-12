//============================================================================
//  Memory mux of the Neo Geo core for the Analogue Pocket.
//
//  Port of sdram_mux.sv and the client side of ddram.sv from NeoGeo_MiSTer onto the Pocket's
//  SDRAM and two PSRAM chips.
//
//  sdram_mux.sv: Copyright (C) 2018 Sean 'Furrtek' Gonsalves
//  ddram.sv:     Copyright (c) 2017 Sorgelig
//  Arbitration policy and ADPCM/Z80 mapping after cram_16bit.v and cram_8bit.v of Mazamars312's
//  Neo Geo Overdrive for Pocket ("Free of use"), reimplemented with no code copied.
//
//  This program is free software; you can redistribute it and/or modify it under the terms of
//  the GNU General Public License as published by the Free Software Foundation; either version
//  3 of the License, or (at your option) any later version. sdram_mux.sv is GPL-2-or-later,
//  ddram.sv GPL-3-or-later; the combined work is distributed under GPL-3.
//============================================================================

// All clocks are CLK_96M. Each chip has one registered master:
//   CRAM0  loader > save path and posted backup write (cart) > 68K > fix (cart) > CD write > Z80 > S and M1 copy,
//          and a Z80 access starts only in the window after PCK2 falls
//   CRAM1  loader > CD write > ADPCM-A > ADPCM-B
//   SDRAM  sprite > CD read > loader > CD write > CD ring read > CD ring write; refresh is a toggle the controller takes
//          first, spaced apart here, and a slot that finds a CD write waiting passes to it, as sdram_mux ranks them
//   SRAM   fix > CD read > CD write, or fix > copy write > Z80 in the cart core, through sram_port
//
// Requests stay pending until served, so clients arriving together are all served in order, and
// no path relies on the CPUs being in reset. With nRESET low no CPU or ADPCM read reaches a CRAM
// (their toggles are answered at once), so a load under reset is a pure write stream.
//
// Top word of a PSRAM die (3FFFFFh): no guard. The loader writes ascending from 512 KB aligned
// bases, and the write to a top word follows the write below it. The CD never writes a top word:
// PROG RAM ends at 0x1FFFFF and PCM RAM at 0xFFFFF, below both tops.
//
// Loader: DL_ADDR is the byte offset within the file, DL_WR is one clock per word. Words go
// through a small FIFO, as the bridge has no back-pressure. Sustained limit: one word per 10
// clocks on CRAM, per 9 on SDRAM, and a burst of 4 beyond that; a word arriving at a full FIFO
// is dropped and sets dl_overflow until MEM_INIT. Do not start before the SDRAM has left its
// 125 us startup after MEM_INIT.
//
// CD: PROG RAM is in CRAM0. A rising CD_EXT_RD is a 68K read, answered on PROM_DATA. A rising CD_EXT_WR,
// CD_TR_WR_SPR, CD_TR_WR_PCM or CD_TR_WR_FIX is posted to one queue, as the 68K's own writes may arrive
// behind other traffic. A read ranks above the queue, as sdram_mux: a read of a word still queued would be
// stale, and it cannot happen at the 68K's 32 clocks per bus cycle, as the head has started before the next
// one. The ring clients are inside that margin too: test_spr_margin_with_ring measures a SPR write at worst 16 clocks to the head with
// ring reads and writes beside it (15 without), against 24. A faster 68K must check this again (the bench's WR_TO_RD). DMA_SDRAM_BUSY stalls the DMA engine per
// access, so only the 68K can find the queue full. A FIX write holds the 68K's DTACK until it is in the chip
// (CD_FIX_DTACK), so a FF0149 cannot overtake one in flight. A PCM write is posted as SPR's since 0.6.0: held until it was in
// CRAM1, the BIOS's upload of 256 KB took an overclocked 68K 10 frames more than the loop itself (Fatal Fury 3, measured on
// the Pocket). No read overtakes it: CRAM1 serves the queue ahead of ADPCM's reads, which are the 68K's PCM reads too.
//
// The remaps are sdram_mux.sv:120,123 with the chip changed: SPR RAM is at the SDRAM's 0 (4 MB), FIX RAM
// at the SRAM's word 0 (nSYSTEM_G is always 1 in the CD build, so the fix always reads it), and PCM RAM at
// CRAM1's 0, whose byte address is {CD_BANK_PCM, A[19:1]}, as neogeo.sv:1693 and the ADPCM-A read side.
// A video fix read happens with CD_USE_FIX low only and a transfer needs it high, so the two do not meet; if
// one were to find the other in flight it waits, as the SRAM has one master here.
// cd.sv's TR_ZONE looks at DMA_ADDR_OUT alone, so a DMA from PROG RAM to the window raises CD_TR_RD_* with
// CD_EXT_RD. That read is PROG RAM's, as the casez of sdram_mux.sv:112. A CD_* signal with SYSTEM_CDx=0 has
// no effect.
module pocket_mem_mux #(
    parameter RFSH_MAX = 720,   // clocks after a refresh toggle before the watchdog fires; with the
                                // controller's 8 clock busy window, 728 x 10.417 ns < 7.8 us
    parameter RFSH_MIN = 10,    // no refresh toggles closer than this: two in one busy window cancel
    // A Z80 access starts only this many clocks after PCK2 falls (Mazamars312's value, a 64 clock
    // period), so that none is in flight when the next fix request lands. 127 turns it off.
    parameter [6:0] Z80_WINDOW = 53,
    parameter RD_WAIT = 8,      // of cram_ctrl; the core builds 8 (neogeo.qsf), Mazamars312's core samples at 6
    // PROM_DATA and PROM_DATA_READY in the ack clock, a clock sooner, as Mazamars312's cram_16bit.v
    parameter bit READY_COMB = 0,
    // Posted CD writes queued. 2 for the 68K's one per 32 clocks; a faster 68K may want more.
    parameter CD_WQ_DEPTH = 2,
    // The CD paths exist. SYSTEM_CDx turns them on at run time
    parameter bit CD_BUILD = 0,
    // The CD ring's accesses start only in the first RING_WIN clocks after PCK1 falls, so that with the sprite fetch 64
    // clocks apart none is in the SDRAM when the next one comes, even queued behind an access and a refresh: unwindowed, a
    // ring write and a refresh ahead of it made a sprite fetch 30 clocks late, against 27 (sim/mem's test_ring_with_sprites)
    parameter RING_WIN = 32,
    // The cart core's layout: S and M1 in the SRAM, MVS backup RAM in CRAM0
    parameter bit ROM_SRAM = 0,
    // Direct-mapped read caches for what stays on CRAM0: 2K words of M1 (5 M10K), 1K words of fix (3 M10K)
    parameter bit M1_CACHE = 0,
    parameter bit FIX_CACHE = 0,
    // Memory test only: loader index 14 writes CRAM0 linearly, as the indices above leave holes
    parameter bit RAW_CRAM0 = 0
) (
    input             CLK,
    input             MEM_INIT,     // resets the memory controllers (PLL not locked)
    input             nRESET,
    input             nSYSTEM_G,
    input             SYSTEM_CDx,

    input      [20:1] M68K_ADDR,
    input      [15:0] M68K_DATA,
    input             nAS,
    input             nLDS,
    input             nUDS,
    input             nROMOE,
    input             nPORTOE,
    input             nSROMOE,
    input      [26:0] P2ROM_ADDR,
    output     [15:0] PROM_DATA,
    output            PROM_DATA_READY,

    input             PCK2,
    input      [15:0] S_LATCH,
    input       [1:0] FIX_BANK,
    input             FIX_EN,
    output reg [15:0] SROM_DATA = 0,

    // ROM_SRAM: the 68K's reads and writes of the MVS backup RAM, and the save path. bk_req toggles, with the rest
    // stable until bk_ack equals it
    input             BK_RD,
    input       [1:0] BK_WR,            // {high, low} lane
    input             bk_req,
    input             bk_we,
    input      [14:0] bk_addr,
    input      [15:0] bk_wdata,
    output reg        bk_ack = 0,
    output reg [15:0] bk_rdata = 0,
    output            ROM_COPY_BUSY,    // the SRAM's copy of S and M1 is not complete: hold the core in reset

    input             PCK1,
    input      [26:0] CROM_ADDR,
    input             SPR_EN,
    output reg [63:0] CR_DOUBLE = 0,

    input             REFRESH_EN,

    input             DL_EN,
    input      [15:0] DL_DATA,
    input      [26:0] DL_ADDR,
    input             DL_WR,
    input       [7:0] DL_INDEX,
    output reg        dl_overflow = 0,  // sticky: DL_WR arrived with the FIFO full, a word was lost
    output     [27:0] dbg_c0,           // for the memory test only: {req, owner, 68K pending, fix pending, word}
`ifdef NEOGEO_WAIT_COUNTER
    output reg  [1:0] dbg_at_req = 1,   // CRAM0 when the 68K's last request arrived: owner code, C0_68K for idle
    output    [383:0] dbg_dma,          // wait_counter.sv, words in the order of the assign below
`endif

    input       [2:0] CD_TR_AREA,
    input             CD_EXT_WR,
    input             CD_EXT_RD,
    output            CD_EXT_WR_READY,  // 0 while a CD write waits on a full queue: the top holds nDTACK
    input             CD_USE_FIX,
    input             CD_TR_RD_FIX,
    input             CD_TR_WR_FIX,
    input       [1:0] CD_BANK_SPR,
    input             CD_USE_SPR,
    input             CD_TR_RD_SPR,
    input             CD_TR_WR_SPR,
    input             CD_TR_WR_PCM,
    input             CD_BANK_PCM,
    output reg        CD_FIX_DTACK = 0, // a CPU FIX write is in the chip, until nAS rises
    input      [23:0] DMA_ADDR_OUT,
    input      [23:0] DMA_ADDR_IN,
    input      [15:0] DMA_DATA_OUT,
    input             DMA_RUNNING,
    output            DMA_SDRAM_BUSY,
    output            FILL_BUSY,        // the CD build's memory fill runs: the top holds the console in reset

    input      [24:0] adpcma_addr,
    output reg  [7:0] adpcma_dout = 0,
    input             adpcma_req,
    output reg        adpcma_ack = 0,
    input      [24:0] adpcmb_addr,
    output reg  [7:0] adpcmb_dout = 0,
    input             adpcmb_req,
    output reg        adpcmb_ack = 0,
    input      [23:0] v2_offset,    // CRAM1 byte address of an ADPCM-B address with bit 24 set
    input      [18:0] m1_addr,
    output reg  [7:0] m1_dout = 0,
    input             m1_req,
    output reg        m1_ack = 0,

    // The SRAM: sram_port, on the related CLK_48M. FIX RAM of the CD build, S and M1 with ROM_SRAM
    output reg        fx_req = 0,       // toggle
    output reg        fx_we = 0,
    output reg [16:0] fx_word = 0,
    output reg  [1:0] fx_be = 2'b11,
    output reg [15:0] fx_wdata = 0,
    input             fx_ack,
    input      [15:0] fx_rdata,
    output reg        ss_fx_req = 0,    // the save state engine's own toggle to sram_port, and its ack (CD build)
    input             ss_fx_ack,

    // The CD ring, past the SPR RAM (cd_ring_wr.sv). Writes: rw_word and rw_data are taken by a one clock rw_take. Reads, on
    // the related CLK_48M: rr_req toggles with rr_word, a multiple of 4, stable until rr_done equals it; rr_data, the burst
    // with word 0 in [15:0], is valid from then. Tie both off in the cart build
    input             rw_valid,
    input      [24:0] rw_word,
    input      [15:0] rw_data,
    output reg        rw_take = 0,
    input             rr_req,
    input      [24:0] rr_word,
    output reg        rr_done = 0,
    output reg [63:0] rr_data = 0,

    // SDRAM pins
    inout      [15:0] dram_dq,
    output     [12:0] dram_a,
    output      [1:0] dram_dqm,
    output      [1:0] dram_ba,
    output            dram_we_n,
    output            dram_ras_n,
    output            dram_cas_n,
    output            dram_cke,
    output            dram_clk,

    // CRAM0 pins
    output    [21:16] cram0_a,
    inout      [15:0] cram0_dq,
    input             cram0_wait,
    output            cram0_clk,
    output            cram0_adv_n,
    output            cram0_cre,
    output            cram0_ce0_n,
    output            cram0_ce1_n,
    output            cram0_oe_n,
    output            cram0_we_n,
    output            cram0_ub_n,
    output            cram0_lb_n,

    // CRAM1 pins
    output    [21:16] cram1_a,
    inout      [15:0] cram1_dq,
    input             cram1_wait,
    output            cram1_clk,
    output            cram1_adv_n,
    output            cram1_cre,
    output            cram1_ce0_n,
    output            cram1_ce1_n,
    output            cram1_oe_n,
    output            cram1_we_n,
    output            cram1_ub_n,
    output            cram1_lb_n,

    // Save states: nothing in flight between the mux, its controllers and its clients, so the console can freeze on
    // this clock (docs/2026-11-17-save-states-assessment.md, section 12). Unused, and removed, in a build without them.
    output            ss_idle,
    // The save state engine's way to external memory while the console is frozen, as the mux's own flops hold: the
    // CRAMs' controllers taken straight, the SDRAM and the SRAM as one more client (CD build). ss_bk_chip: 0 CRAM0,
    // 1 CRAM1, 2 SDRAM, 3 SRAM; ss_bk_addr a 16-bit word. ss_bk_req is a level held until ss_bk_ack, as cram_ctrl's
    // req. Tied low, and removed, in a build without save states
    input             ss_bk_req,
    input             ss_bk_we,
    input       [1:0] ss_bk_chip,
    input      [24:0] ss_bk_addr,
    input      [15:0] ss_bk_wdata,
    output     [15:0] ss_bk_rdata,
    output            ss_bk_ack
);

`include "mem_map.svh"

// The cart build gets no CD logic at all. A condition on CD_BUILD goes at elaboration, before FSM extraction and
// mux restructuring; through SYSTEM_CDx, a constant only once the port is looked through, CD paths survive them.
wire cd = CD_BUILD & SYSTEM_CDx;

// ---- Memory controllers ----

reg         c0_req = 0, c0_we = 0;
reg  [23:1] c0_addr = 0;
reg  [15:0] c0_wdata = 0;
reg   [1:0] c0_be = 2'b11;
wire [15:0] c0_rdata;
wire        c0_ack;

wire        ss_c0 = ss_bk_req & (!CD_BUILD | (ss_bk_chip == 2'd0));
wire        ss_c1 = CD_BUILD & ss_bk_req & (ss_bk_chip == 2'd1);
// The save state engine's way to the SDRAM and the SRAM (CD build), see its process below
reg         ss_ack_r = 0, ss_sd_run = 0, ss_sd_rd = 0, ss_sd_wr = 0, ss_fx_run = 0;
reg  [15:0] ss_rd_r = 0;

reg         c1_req = 0, c1_we = 0;
reg  [23:1] c1_addr = 0;
reg  [15:0] c1_wdata = 0;
reg   [1:0] c1_be = 2'b11;
wire [15:0] c1_rdata;
wire        c1_ack;

reg         sd_rd = 0, sd_wr = 0, sd_refresh = 0;
reg  [25:1] sd_addr = 0;
reg  [15:0] sd_din = 0;
reg   [1:0] sd_bs = 2'b11;
wire [15:0] sd_dout;
wire        sd_ready;

// Writes are only the loader and CD: WR_WAIT 7 trades a clock for margin on tCW
cram_ctrl #(.RD_WAIT(RD_WAIT), .WR_WAIT(7)) u_cram0 (
    .clk(CLK), .rst(MEM_INIT),
    .cram_a(cram0_a), .cram_dq(cram0_dq), .cram_wait(cram0_wait), .cram_clk(cram0_clk),
    .cram_adv_n(cram0_adv_n), .cram_cre(cram0_cre), .cram_ce0_n(cram0_ce0_n), .cram_ce1_n(cram0_ce1_n),
    .cram_oe_n(cram0_oe_n), .cram_we_n(cram0_we_n), .cram_ub_n(cram0_ub_n), .cram_lb_n(cram0_lb_n),
    .req(c0_req | ss_c0), .we(ss_c0 ? ss_bk_we : c0_we),
    .addr(ss_c0 ? ss_bk_addr[22:0] : c0_addr), .wdata(ss_c0 ? ss_bk_wdata : c0_wdata),
    .be(ss_c0 ? 2'b11 : c0_be), .rdata(c0_rdata), .ack(c0_ack)
);
assign ss_bk_rdata = !CD_BUILD || ss_bk_chip == 2'd0 ? c0_rdata : ss_bk_chip == 2'd1 ? c1_rdata : ss_rd_r;
assign ss_bk_ack   = !CD_BUILD || ss_bk_chip == 2'd0 ? c0_ack : ss_bk_chip == 2'd1 ? c1_ack : ss_ack_r;

cram_ctrl #(.RD_WAIT(RD_WAIT), .WR_WAIT(7)) u_cram1 (
    .clk(CLK), .rst(MEM_INIT),
    .cram_a(cram1_a), .cram_dq(cram1_dq), .cram_wait(cram1_wait), .cram_clk(cram1_clk),
    .cram_adv_n(cram1_adv_n), .cram_cre(cram1_cre), .cram_ce0_n(cram1_ce0_n), .cram_ce1_n(cram1_ce1_n),
    .cram_oe_n(cram1_oe_n), .cram_we_n(cram1_we_n), .cram_ub_n(cram1_ub_n), .cram_lb_n(cram1_lb_n),
    .req(c1_req | ss_c1), .we(ss_c1 ? ss_bk_we : c1_we), .addr(ss_c1 ? ss_bk_addr[22:0] : c1_addr),
    .wdata(ss_c1 ? ss_bk_wdata : c1_wdata), .be(ss_c1 ? 2'b11 : c1_be), .rdata(c1_rdata), .ack(c1_ack)
);

sdram_ctrl u_sdram (
    .init(MEM_INIT), .clk(CLK),
    .dram_dq(dram_dq), .dram_a(dram_a), .dram_dqm(dram_dqm), .dram_ba(dram_ba), .dram_we_n(dram_we_n),
    .dram_ras_n(dram_ras_n), .dram_cas_n(dram_cas_n), .dram_cke(dram_cke), .dram_clk(dram_clk),
    .addr(ss_sd_run ? ss_bk_addr : sd_addr), .dout(sd_dout), .din(ss_sd_run ? ss_bk_wdata : sd_din),
    .bs(ss_sd_run ? 2'b11 : sd_bs), .wr(sd_wr | ss_sd_wr), .rd(sd_rd | ss_sd_rd),
    .refresh(sd_refresh), .ready(sd_ready)
);

// ---- Loader: file offset to chip address, then a FIFO ----

localparam [1:0] CHIP_C0 = 0, CHIP_C1 = 1, CHIP_SD = 2, CHIP_FX = 3;     // the loader never has CHIP_FX

reg         dl_hit;
reg   [1:0] dl_chip;
reg  [25:1] dl_word;

// Upper bits only: the bases are 1 MB or 512 KB aligned, so the low bits pass through
wire  [6:0] dl_p_mb = DL_ADDR[26:20] + (DL_INDEX == 8'd6 ? 7'(MAP_P2 >> 20) : 7'(MAP_P1 >> 20));
wire  [7:0] dl_v_512k = DL_ADDR[26:19] + (DL_INDEX - 8'd16);

always_comb begin
    dl_hit  = 1;
    dl_chip = CHIP_C0;
    dl_word = 0;
    case (DL_INDEX)
        8'd0:  dl_word = {2'b00, MAP_BIOS[23:19], DL_ADDR[18:1]};
        8'd2:  dl_word = {2'b00, MAP_SFIX[23:17], DL_ADDR[16:1]};
        8'd4,
        8'd6: begin
            dl_word = {2'b00, dl_p_mb[3:0], DL_ADDR[19:1]};
            dl_hit  = dl_p_mb < 7'(MAP_BIOS >> 20);     // a bad file must not reach the BIOS
        end
        8'd5:  dl_word = {2'b00, 5'b00001, DL_ADDR[18:1]};  // P1ROM_B_OFFSET - P1ROM_A_OFFSET
        8'd8:  dl_word = {2'b00, MAP_SROM[23:19], DL_ADDR[18:1]};
        8'd9:  dl_word = {2'b00, MAP_M1[23:19], DL_ADDR[18:1]};
        8'd15: begin
            dl_chip = CHIP_SD;
            dl_word = DL_ADDR[25:1];
            dl_hit  = ~DL_ADDR[26];
        end
        default: begin
            dl_chip = CHIP_C1;
            dl_word = {2'b00, dl_v_512k[4:0], DL_ADDR[18:1]};
            dl_hit  = DL_INDEX >= 8'd16 && DL_INDEX < 8'd64 && dl_v_512k[7:5] == 0;
        end
    endcase
    if (RAW_CRAM0 && DL_INDEX == 8'd14) begin
        dl_hit  = 1;
        dl_chip = CHIP_C0;
        dl_word = {2'b00, DL_ADDR[23:1]};
    end
end

localparam DL_AW = 2;       // 4 words: the bridge sends a 32-bit word per 114 clocks at best

reg  [42:0] dl_fifo [1 << DL_AW];
reg [DL_AW:0] dl_wp = 0, dl_rp = 0;

wire        dl_full  = dl_wp == (dl_rp ^ (1'b1 << DL_AW));
wire [42:0] dl_head  = dl_fifo[dl_rp[DL_AW-1:0]];
wire        dl_valid = dl_wp != dl_rp;
wire  [1:0] dl_head_chip = dl_head[42:41];
wire [25:1] dl_head_word = dl_head[40:16];
wire [15:0] dl_head_data = dl_head[15:0];

wire dl_c0 = dl_valid && dl_head_chip == CHIP_C0;

// The CD build's RAMs, once per load of the core, from the loader's first word (so the chips are up): PROG RAM (2 MB of
// CRAM0), PCM RAM (1 MB of CRAM1) and sprite RAM (4 MB of SDRAM) to 0, so that what a game never wrote is not what the
// last core left there, which a save state carries and cannot compress. The 68K work RAM within PROG RAM, bytes
// 0x100000 to 0x11FFFF, starts as 0xAA, as Main_MiSTer fills it (Double Dragon reads it before writing). FILL_BUSY holds
// the console in reset until the three are done. FIX RAM (SRAM) is left as it is.
reg  [20:0] wfill = 0;          // CRAM0 words, bit 20 done
reg  [19:0] c1fill = 0;         // CRAM1 words, bit 19 done
reg  [21:0] sdfill = 0;         // SDRAM words, bit 21 done
reg         wfill_on = 0;
wire        want_wfill  = CD_BUILD & wfill_on & ~wfill[20];
wire        want_c1fill = CD_BUILD & wfill_on & ~c1fill[19];
wire        want_sdfill = CD_BUILD & wfill_on & ~sdfill[21];
assign FILL_BUSY = want_wfill | want_c1fill | want_sdfill;
wire dl_c1 = dl_valid && dl_head_chip == CHIP_C1;
wire dl_sd = dl_valid && dl_head_chip == CHIP_SD;

// ---- CD write queue ----

localparam CD_WQ_AW = CD_WQ_DEPTH > 2 ? $clog2(CD_WQ_DEPTH) : 1;

(* ramstyle = "logic" *) reg [44:0] cd_wq [1 << CD_WQ_AW];   // registers: 41 bits are wider than an M10K, for 2 words
reg [CD_WQ_AW:0] cd_wq_wp = 0, cd_wq_rp = 0;
reg         cd_wr_sr = 0;

wire [CD_WQ_AW:0] cd_wq_used = cd_wq_wp - cd_wq_rp;
wire        cd_wq_full  = cd_wq_used == CD_WQ_DEPTH;
wire        cd_wq_valid = cd & (cd_wq_wp != cd_wq_rp);
wire [44:0] cd_wq_head  = cd_wq[cd_wq_rp[CD_WQ_AW-1:0]];
wire [25:1] cd_wq_head_word = cd_wq_head[42:18];
wire [15:0] cd_wq_head_data = cd_wq_head[17:2];
wire  [1:0] cd_wq_head_be   = cd_wq_head[1:0];
wire        cd_wq_c0    = cd_wq_valid && cd_wq_head[44:43] == CHIP_C0;
wire        cd_wq_c1    = cd_wq_valid && cd_wq_head[44:43] == CHIP_C1;
wire        cd_wq_sd    = cd_wq_valid && cd_wq_head[44:43] == CHIP_SD;
wire        cd_wq_fx    = cd_wq_valid && cd_wq_head[44:43] == CHIP_FX;

// A write that finds the queue full stays an edge until there is room. The top holds nDTACK for it,
// so the 68K keeps the strobes, the address and the data up.
wire cd_wr_sig  = CD_EXT_WR | CD_TR_WR_SPR | CD_TR_WR_PCM | CD_TR_WR_FIX;
wire cd_wr_edge = cd & nRESET & cd_wr_sig & ~cd_wr_sr;
assign CD_EXT_WR_READY = ~(cd_wr_edge & cd_wq_full);

// In a DMA nLDS and nUDS are both high, and the writes are whole words
wire [20:1] cd_a        = DMA_RUNNING ? DMA_ADDR_OUT[20:1] : M68K_ADDR[20:1];
wire [15:0] cd_d        = DMA_RUNNING ? DMA_DATA_OUT : M68K_DATA;
wire  [1:0] cd_word_be  = DMA_RUNNING ? 2'b11 : {~nUDS, ~nLDS};
wire [15:0] cd_fix_word = {cd_a[17:6], cd_a[3:1], ~cd_a[5]};
wire [25:1] cd_spr_word = {4'b0000, CD_BANK_SPR, cd_a[19:7], cd_a[5:2], ~cd_a[6], ~cd_a[1]};

reg   [1:0] cd_wr_chip;
reg  [25:1] cd_wr_word;
reg  [15:0] cd_wr_data;
reg   [1:0] cd_wr_be;

always_comb begin
    cd_wr_chip = CHIP_C0;
    cd_wr_word = {2'b00, MAP_PROG[23:21], cd_a[20:1]};
    cd_wr_data = cd_d;
    cd_wr_be   = cd_word_be;
    if (CD_TR_WR_SPR) begin
        cd_wr_chip = CHIP_SD;
        cd_wr_word = cd_spr_word;
    end
    // These two are bytes on an 8-bit bus: the low lane of the data, on both lanes of the chip
    if (CD_TR_WR_PCM) begin
        cd_wr_chip = CHIP_C1;
        cd_wr_word = {2'b00, MAP_PCM[23:20], CD_BANK_PCM, cd_a[19:2]};
        cd_wr_data = {2{cd_d[7:0]}};
        cd_wr_be   = {cd_a[1], ~cd_a[1]};
    end
    if (CD_TR_WR_FIX) begin
        cd_wr_chip = CHIP_FX;
        cd_wr_word = {9'd0, cd_fix_word};
        cd_wr_data = {2{cd_d[7:0]}};
        cd_wr_be   = {cd_a[4], ~cd_a[4]};
    end
end

// ---- Request detection, as sdram_mux ----

reg pck1_sr = 1, pck2_sr = 1, m68k_sr = 0, nas_sr = 1;

wire use_cd_fix = cd & CD_USE_FIX;
wire use_cd_spr = cd & CD_USE_SPR;

wire cd_rd_sig = cd & CD_EXT_RD;
wire bk_rd_sig = ROM_SRAM & BK_RD;
wire m68k_sig  = ~&{nSROMOE, nROMOE, nPORTOE} | cd_rd_sig | bk_rd_sig;
wire pck1_fall = pck1_sr & ~PCK1;
wire req_68k   = nRESET & m68k_sig & ~m68k_sr;
wire req_crom  = nRESET & pck1_fall & SPR_EN & ~use_cd_spr & ~REFRESH_EN;
wire req_fix   = nRESET & pck2_sr & ~PCK2 & FIX_EN & ~use_cd_fix & ~REFRESH_EN;

// The 68K's, or the DMA's, reads in the window, that are not PROG RAM's
wire tr_fix_sig = cd & CD_TR_RD_FIX & ~CD_EXT_RD;
wire tr_spr_sig = cd & CD_TR_RD_SPR & ~CD_EXT_RD;
reg  tr_rd_sr = 0;
wire req_tr_rd = nRESET & (tr_fix_sig | tr_spr_sig) & ~tr_rd_sr;

reg  m68k_pend = 0, fix_pend = 0, crom_pend = 0, tr_fix_pend = 0, tr_spr_pend = 0;

localparam [1:0] C0_LOADER = 0, C0_68K = 1, C0_FIX = 2, C0_M1 = 3;
localparam [1:0] C1_LOADER = 0, C1_A = 1, C1_B = 2;
localparam [1:0] FX_VIDEO = 0, FX_RD = 1, FX_WR = 2;

reg  [1:0] c0_owner = C0_LOADER, c1_owner = C1_LOADER;
reg        c0_sv = 0, c0_cp = 0;    // CRAM0's access is the save path's or the copy's: flags, as a fourth owner would be a fourth FSM state
reg  [6:0] z80_wait = 0;

// What the SRAM holds, with ROM_SRAM: see mem_map.svh. CRAM0 keeps both ROMs whole, and SFIX is only there.
reg         s_big = 0;              // the S file passed 128 KB
wire        fix_in_sram  = ROM_SRAM & nSYSTEM_G & ~s_big;
wire        m1_in_sram   = ROM_SRAM & (s_big ? ~m1_addr[18] : m1_addr[18:17] == 2'd0);
wire [16:0] m1_sram_word = s_big ? m1_addr[17:1] : {1'b1, m1_addr[16:1]};

// A toggle request stays different from its ack until the clock after the access ends
wire want_68k = m68k_pend | req_68k;
// A fix with the cache on waits a clock for its lookup: the word is on the RAM's output when fix_pend is up
wire fixc_hit;
wire want_fix = (FIX_CACHE ? fix_pend & ~fixc_hit : fix_pend | req_fix) & ~cd & ~fix_in_sram;
wire        m1c_hit, m1c_seen_w;
wire [15:0] m1c_data;

wire want_m1  = nRESET & (m1_req != m1_ack) & ~(c0_req & c0_owner == C0_M1) & ~m1c_hit & ~m1_in_sram & (z80_wait <= Z80_WINDOW)
                & (~M1_CACHE | m1c_seen_w);
wire want_a   = nRESET & (adpcma_req != adpcma_ack) & ~(c1_req & c1_owner == C1_A);
wire want_b   = nRESET & (adpcmb_req != adpcmb_ack) & ~(c1_req & c1_owner == C1_B);

// ---- Chip addresses of the clients (word addresses) ----

wire [23:1] m68k_word = bk_rd_sig  ? {MAP_BACKUP[23:16], M68K_ADDR[15:1]} :
                        cd_rd_sig  ? {MAP_PROG[23:21], DMA_RUNNING ? DMA_ADDR_IN[20:1] : M68K_ADDR[20:1]} :
                        ~nROMOE    ? {MAP_P1[23:20], M68K_ADDR[19:1]} :
                        ~nPORTOE   ? MAP_P2[23:1] + P2ROM_ADDR[23:1] :
                        cd ? {MAP_BIOS[23:19], M68K_ADDR[18:1]} :
                                     {MAP_BIOS[23:17], M68K_ADDR[16:1]};

// See dev_notes.txt of MiSTer about why one read covers both S2H1 phases
wire [15:0] fix_tile = {S_LATCH[15:4], S_LATCH[2:0], ~S_LATCH[3]};
wire [23:1] fix_word = nSYSTEM_G ? {MAP_SROM[23:19], FIX_BANK, fix_tile} : {MAP_SFIX[23:17], fix_tile};

wire [23:1] m1_word  = {MAP_M1[23:19], m1_addr[18:1]};

wire [23:0] adpcmb_byte = adpcmb_addr[24] ? v2_offset + adpcmb_addr[23:0] : adpcmb_addr[23:0];

assign dbg_c0 = {c0_req, c0_owner, m68k_pend, fix_pend, c0_addr};

// ---- 68K read data ----

reg  [15:0] prom_data_r = 0;
reg         prom_ready_r = 0;
wire        prom_now = READY_COMB & c0_req & c0_ack & (c0_owner == C0_68K);

assign PROM_DATA       = prom_now ? c0_rdata : prom_data_r;
assign PROM_DATA_READY = prom_now | prom_ready_r;

// ---- Read caches. Filled from CRAM0, emptied by the sweep of a reset, which is what any new ROM data comes with ----
// A lookup takes a clock, so a miss starts one later. Reset is over 1 ms long, against 2K clocks for the sweep.

(* ramstyle = "M10K, no_rw_check" *) reg [23:0] m1c  [0:2047];     // {valid, m1_addr[18:12], data}
(* ramstyle = "M10K, no_rw_check" *) reg [25:0] fixc [0:1023];     // {valid, tag, data}

reg  [23:0] m1c_q = 0;
reg  [25:0] fixc_q = 0;
reg         m1c_req_d = 0;
reg  [10:0] cache_clr = 0;

wire  [8:0] fixc_tag   = {nSYSTEM_G, FIX_BANK, fix_tile[15:10]};
wire        m1_pending = m1_req != m1_ack;

assign m1c_seen_w = m1c_req_d == m1_req;      // the request has been up a clock, so m1c_q is for its address
assign m1c_data   = m1c_q[15:0];
assign m1c_hit    = M1_CACHE & ~m1_in_sram & m1_pending & m1c_seen_w & m1c_q[23] & (m1c_q[22:16] == m1_addr[18:12]);
assign fixc_hit   = FIX_CACHE & ~fix_in_sram & fix_pend & fixc_q[25] & (fixc_q[24:16] == fixc_tag);

wire m1c_fill  = nRESET & c0_req & c0_ack & (c0_owner == C0_M1);
wire fixc_fill = nRESET & c0_req & c0_ack & (c0_owner == C0_FIX);

always @(posedge CLK) begin
    cache_clr <= cache_clr + 1'd1;
    if (M1_CACHE) begin
        m1c_q    <= m1c[m1_addr[11:1]];
        m1c_req_d <= m1_req;
        if (!nRESET)       m1c[cache_clr]     <= 24'd0;
        else if (m1c_fill) m1c[m1_addr[11:1]] <= {1'b1, m1_addr[18:12], c0_rdata};
    end
    if (FIX_CACHE) begin
        fixc_q <= fixc[fix_tile[9:0]];
        if (!nRESET)        fixc[cache_clr[9:0]] <= 26'd0;
        else if (fixc_fill) fixc[fix_tile[9:0]]  <= {1'b1, fixc_tag, c0_rdata};
    end
end

// ---- MVS backup RAM, ROM_SRAM ----
// A 68K write is posted: the next one is 32 clocks away at least and the entry leaves when CRAM0 takes it, behind one
// access at most, as it ranks above all but the loader and the save path. Ranking above the 68K, a read cannot overtake it.

reg         bk_wr_sr = 0, bk_wr_pend = 0;
reg  [14:0] bk_wr_addr = 0;
reg  [15:0] bk_wr_data = 0;
reg   [1:0] bk_wr_be = 0;

wire bk_wr_edge = ROM_SRAM & nRESET & (|BK_WR) & ~bk_wr_sr;
wire want_sv    = ROM_SRAM & (bk_req != bk_ack) & ~(c0_req & c0_sv);

// ---- The SRAM's arbiter: sram_port answers on its clock, the related CLK_48M ----

localparam bit FX_USED = CD_BUILD | ROM_SRAM;

reg        fx_run = 0;
reg  [1:0] fx_owner = FX_VIDEO;     // ROM_SRAM: FX_RD is M1 and FX_WR the copy
wire       fx_on   = CD_BUILD ? cd : ROM_SRAM;
wire       fx_done = fx_on & fx_run & (fx_req == fx_ack);

wire want_m1_sram = m1_in_sram & nRESET & (m1_req != m1_ack) & ~(fx_run & fx_owner == FX_RD) & (z80_wait <= Z80_WINDOW);

// ---- The SRAM's copy of S and M1, ROM_SRAM ----
// A write of either file marks it dirty and it runs when the loader is done, CRAM0's lowest client, a word at a time.
// Between slots DL_EN falls, so it may start early: the next slot's write sends it back to the start. Doing it this way the
// loader has no path to the SRAM and the layout can depend on the S file's size, known only at its end.

localparam [2:0] CP_IDLE = 0, CP_RD = 1, CP_RD_WAIT = 2, CP_WR = 3, CP_WR_WAIT = 4;

reg   [2:0] cp_st = CP_IDLE;
reg         cp_dirty = 0;
reg  [16:0] cp_w = 0;
reg  [15:0] cp_data = 0;

wire [23:1] cp_src = s_big    ? {MAP_M1[23:19], 1'b0, cp_w} :
                     cp_w[16] ? {MAP_M1[23:19], 2'b00, cp_w[15:0]} :
                                {MAP_SROM[23:19], 2'b00, cp_w[15:0]};

assign ROM_COPY_BUSY = ROM_SRAM & (cp_dirty | cp_st != CP_IDLE);

reg        spr_rd_run = 0, spr_wr_run = 0;

// The ring's read: issued and waiting for word 0, then words 1 to 3 shifting in. rr_req is compared here as it is, as fx_ack:
// CLK_48M's edges are CLK_96M's, so STA times the CLK_48M to CLK_96M path
reg        rr_run = 0;
reg  [1:0] rr_n = 0;
// Clocks since PCK1 fell; bit 6 is PCK1 stopped, and then the ring may go at any time
reg  [6:0] pck1_since = 0;
wire       ring_slot = pck1_since < 7'(RING_WIN) || pck1_since[6];
wire       rr_want = cd & ring_slot & (rr_req != rr_done) & ~rr_run & (rr_n == 2'd0);
wire       rw_want = cd & ring_slot & rw_valid;

// The save state engine's requests for the SDRAM and the SRAM, only made while the console is frozen. The rest of the
// mux is frozen then, so they have a process of their own, whose flops, with sram_port's, keep running (tools/ss_gen.py
// --free). The SDRAM's controller is not frozen, and the mux's own rd and wr are forced low (--quiet), as its CRAMs'
// requests. sram_port takes the engine on a toggle of its own: fx_req and fx_ack, the console's, are saved and loaded
// with the console, and stay equal through any number of the engine's accesses
wire ss_sd_want = CD_BUILD & ss_bk_req & (ss_bk_chip == 2'd2) & ~ss_sd_run & ~ss_ack_r;
wire ss_fx_want = CD_BUILD & ss_bk_req & (ss_bk_chip == 2'd3) & ~ss_fx_run & ~ss_ack_r;

always @(posedge CLK) if (CD_BUILD) begin
    ss_ack_r <= 0;
    // rd and wr are levels until the request is accepted, which is when ready falls
    if (!sd_ready) begin
        ss_sd_rd <= 0;
        ss_sd_wr <= 0;
    end
    if (ss_sd_run) begin
        if (sd_ready && !ss_sd_rd && !ss_sd_wr) begin   // a read's word 0, or the write accepted
            ss_rd_r   <= sd_dout;
            ss_ack_r  <= 1;
            ss_sd_run <= 0;
        end
    end else if (ss_sd_want && sd_ready && !sd_rd && !sd_wr) begin
        ss_sd_run <= 1;
        ss_sd_rd  <= ~ss_bk_we;
        ss_sd_wr  <= ss_bk_we;
    end
    if (ss_fx_run) begin
        if (ss_fx_ack == ss_fx_req) begin
            ss_rd_r   <= fx_rdata;
            ss_ack_r  <= 1;
            ss_fx_run <= 0;
        end
    end else if (ss_fx_want) begin
        ss_fx_run <= 1;
        ss_fx_req <= ~ss_fx_req;
    end
end

// As sdram_mux. In a DMA only a CD read has owner C0_68K, and a loader word in flight costs one stall. It is up while
// anything is pending or queued (m68k_pend, cd_wq_valid, tr_fix_pend, tr_spr_pend) or a chip runs a write, a CD read
// or a transfer (c0, c1, spr_rd_run, spr_wr_run, fx_run).
// As an OR of those flops it did not make timing into cd.sv's DMA logic on CLK_48M, so it is one flop, loaded with the
// value the OR takes after this edge: cycle for cycle the same (sim/mem checks it). What waits can only stay or move
// into a chip on an edge, so it needs no look at the arbitration; then what arrives, and what a chip keeps or takes
wire c0_free = !c0_req || c0_ack;
wire c1_free = !c1_req || c1_ack;
wire sd_done = sd_ready & !sd_rd & !sd_wr;
wire dma_busy_next =
    m68k_pend | cd_wq_valid | tr_fix_pend | tr_spr_pend |
    req_68k | (cd_wr_edge & ~cd_wq_full) | (CD_BUILD & req_tr_rd) |
    (c0_free ? dl_c0 | want_wfill | (want_sv ? bk_we : ROM_SRAM & bk_wr_pend) : c0_we | c0_owner == C0_68K) |
    (c1_free ? dl_c1 | want_c1fill : c1_we) |
    ((spr_rd_run | spr_wr_run) & ~sd_done) |
    (fx_run & ~(FX_USED & fx_done) & fx_owner != FX_VIDEO);
reg dma_busy = 0;
always @(posedge CLK) dma_busy <= CD_BUILD & dma_busy_next;

assign DMA_SDRAM_BUSY = cd & DMA_RUNNING & dma_busy;

`ifdef NEOGEO_WAIT_COUNTER
// An access in its ack clock is over: the chip goes to the 68K on this edge
always @(posedge CLK) if (req_68k) dbg_at_req <= (!c0_req || c0_ack) ? C0_68K : c0_owner;

// What a DMA does to the memory path, for wait_counter.sv's file: if a CD Speed corrupts, is a DMA's data lost? It
// only watches. A word counts when the queue takes it, by CHIP_*: C0 PROG, C1 PCM, SD SPR, FX FIX. Its stall is the
// CLK_96M with DMA_SDRAM_BUSY up from there on: the queue, then the chip, while the engine holds its strobe.
// Once queued a write is never lost but to a reset, which empties the queue. Before that only one thing can lose it:
// a strobe that falls while the queue is full. The 68K's is held by nDTACK and a DMA's by DMA_SDRAM_BUSY, which
// holds the engine while anything is queued, so both counts should stay 0: they are here to prove it on the Pocket.
reg [3:0][23:0] dbg_n = 0;
reg [3:0][15:0] dbg_stall = 0;
reg [15:0]      dbg_now = 0, dbg_full_cpu = 0, dbg_full_dma = 0, dbg_lost_strobe = 0, dbg_lost_reset = 0;
reg  [1:0]      dbg_chip = 0;
reg             dbg_held = 0, dbg_waited = 0;

wire dbg_taken = cd_wr_edge & ~cd_wq_full & DMA_RUNNING;
wire dbg_wait  = cd_wr_edge & cd_wq_full;

always @(posedge CLK) begin
    if (dbg_taken) begin
        dbg_held <= 1;
        dbg_chip <= cd_wr_chip;
        dbg_now  <= 0;
    end
    else if (dbg_held) begin
        if (!DMA_SDRAM_BUSY) dbg_held <= 0;
        else if (!(&dbg_now)) dbg_now <= dbg_now + 1'd1;
    end
    // As in wait_counter.sv: dbg_n[cd_wr_chip] would make a RAM of it
    for (int i = 0; i < 4; i++) begin
        if (dbg_taken && cd_wr_chip == 2'(i)) dbg_n[i] <= dbg_n[i] + 1'd1;
        if (dbg_held && dbg_chip == 2'(i) && dbg_now > dbg_stall[i]) dbg_stall[i] <= dbg_now;
    end

    dbg_waited <= dbg_wait;
    if (dbg_wait && !dbg_waited) begin
        if (DMA_RUNNING) dbg_full_dma <= dbg_full_dma + 1'd1;
        else             dbg_full_cpu <= dbg_full_cpu + 1'd1;
    end
    if (dbg_waited && !cd_wr_sig && nRESET) dbg_lost_strobe <= dbg_lost_strobe + 1'd1;
    if (!nRESET && cd_wq_used != 0)         dbg_lost_reset  <= dbg_lost_reset + 1'd1;
end

assign dbg_dma = {32'(dbg_n[CHIP_C0]), 32'(dbg_n[CHIP_FX]), 32'(dbg_n[CHIP_SD]), 32'(dbg_n[CHIP_C1]),
                  32'(dbg_stall[CHIP_C0]), 32'(dbg_stall[CHIP_FX]), 32'(dbg_stall[CHIP_SD]), 32'(dbg_stall[CHIP_C1]),
                  32'(dbg_full_cpu), 32'(dbg_full_dma), 32'(dbg_lost_strobe), 32'(dbg_lost_reset)};
`endif

// ---- Refresh watchdog ----

reg [9:0] rfsh_since = 0;
wire rfsh_slot = pck1_fall & REFRESH_EN & ~(CD_BUILD && cd_wq_sd);

// ---- SDRAM burst capture, as sdram_mux ----

reg       crom_run = 0;
reg [1:0] cr_shift = 2'b11;

always @(posedge CLK) begin
    pck1_sr <= PCK1;
    pck2_sr <= PCK2;
    m68k_sr <= m68k_sig & nRESET;
    nas_sr  <= nAS;
    cd_wr_sr <= cd_wr_sig & nRESET & (cd_wr_sr | ~cd_wq_full);
    tr_rd_sr <= (tr_fix_sig | tr_spr_sig) & nRESET;
    z80_wait <= (pck2_sr & ~PCK2) ? 7'd0 : z80_wait + 1'd1;
    bk_wr_sr <= (|BK_WR) & nRESET;

    if (bk_wr_edge) begin
        bk_wr_pend <= 1;
        bk_wr_addr <= M68K_ADDR[15:1];
        bk_wr_data <= M68K_DATA;
        bk_wr_be   <= BK_WR;
    end

    if (ROM_SRAM && DL_EN && DL_WR && (DL_INDEX == 8'd8 || DL_INDEX == 8'd9)) cp_dirty <= 1;
    if (ROM_SRAM && DL_EN && DL_WR && DL_INDEX == 8'd8) begin
        if (|DL_ADDR[18:17])    s_big <= 1;
        else if (DL_ADDR == 0)  s_big <= 0;
    end
    if (ROM_SRAM && cp_st == CP_IDLE && cp_dirty && !DL_EN && !dl_valid) begin
        cp_dirty <= 0;
        cp_w     <= 0;
        cp_st    <= CP_RD;
    end

    if (DL_EN && DL_WR && dl_full) dl_overflow <= 1;
    if (MEM_INIT) dl_overflow <= 0;
    if (dl_valid) wfill_on <= 1;

    if (DL_EN && DL_WR && dl_hit && !dl_full) begin
        dl_fifo[dl_wp[DL_AW-1:0]] <= {dl_chip, dl_word, DL_DATA};
        dl_wp <= dl_wp + 1'd1;
    end

    if (cd_wr_edge && !cd_wq_full) begin
        cd_wq[cd_wq_wp[CD_WQ_AW-1:0]] <= {cd_wr_chip, cd_wr_word, cd_wr_data, cd_wr_be};
        cd_wq_wp <= cd_wq_wp + 1'd1;
    end

    if (req_68k)  m68k_pend <= 1;
    if (req_fix)  fix_pend  <= 1;
    if (fixc_hit) begin
        SROM_DATA <= fixc_q[15:0];
        fix_pend  <= 0;
    end
    if (req_crom) crom_pend <= 1;
    if (CD_BUILD && req_tr_rd) begin
        if (tr_fix_sig) tr_fix_pend <= 1;
        else            tr_spr_pend <= 1;
    end

    // In a DMA nAS stays high, so ready is one clock
    if ((~nas_sr & nAS) | (cd & DMA_RUNNING)) prom_ready_r <= 0;
    if (CD_BUILD && nAS) CD_FIX_DTACK <= 0;

    // ---- CRAM0 ----
    if (c0_req && c0_ack) begin
        c0_req <= 0;
        case (c0_owner)
            C0_68K: begin
                prom_data_r  <= c0_rdata;
                prom_ready_r <= 1;
            end
            C0_FIX: SROM_DATA <= c0_rdata;
            C0_M1: begin
                m1_dout <= m1_addr[0] ? c0_rdata[15:8] : c0_rdata[7:0];
                m1_ack  <= m1_req;
            end
            default: ;
        endcase
        if (ROM_SRAM && c0_sv) begin
            bk_rdata <= c0_rdata;
            bk_ack   <= bk_req;
        end
        if (ROM_SRAM && c0_cp) begin
            cp_data <= c0_rdata;
            cp_st   <= CP_WR;
        end
    end
    if (m1c_hit && m1_req != m1_ack && !(c0_req && c0_owner == C0_M1)) begin
        m1_dout <= m1_addr[0] ? m1c_data[15:8] : m1c_data[7:0];
        m1_ack  <= m1_req;
    end
    // The master changes req on the edge it sees ack: cram_ctrl looks at it again a clock later
    if (!c0_req || c0_ack) begin
        c0_we <= 0;
        c0_be <= 2'b11;
        c0_sv <= 0;
        c0_cp <= 0;
        if (dl_c0) begin
            c0_req   <= 1;
            c0_we    <= 1;
            c0_owner <= C0_LOADER;
            c0_addr  <= dl_head_word[23:1];
            c0_wdata <= dl_head_data;
            dl_rp    <= dl_rp + 1'd1;
        end
        else if (want_wfill) begin
            c0_req   <= 1;
            c0_we    <= 1;
            c0_owner <= C0_LOADER;
            c0_addr  <= {3'b000, wfill[19:0]};
            c0_wdata <= wfill[19:16] == 4'b1000 ? 16'hAAAA : 16'h0000;
            wfill    <= wfill + 1'd1;
        end
        else if (want_sv) begin
            c0_req   <= 1;
            c0_we    <= bk_we;
            c0_owner <= C0_LOADER;
            c0_sv    <= 1;
            c0_addr  <= {MAP_BACKUP[23:16], bk_addr};
            c0_wdata <= bk_wdata;
        end
        else if (ROM_SRAM && bk_wr_pend) begin
            c0_req     <= 1;
            c0_we      <= 1;
            c0_owner   <= C0_LOADER;
            c0_addr    <= {MAP_BACKUP[23:16], bk_wr_addr};
            c0_wdata   <= bk_wr_data;
            c0_be      <= bk_wr_be;
            bk_wr_pend <= 0;
        end
        else if (want_68k) begin
            c0_req    <= 1;
            c0_owner  <= C0_68K;
            c0_addr   <= m68k_word;
            m68k_pend <= 0;
        end
        else if (want_fix) begin
            c0_req   <= 1;
            c0_owner <= C0_FIX;
            c0_addr  <= fix_word;
            fix_pend <= 0;
        end
        else if (cd_wq_c0) begin
            c0_req   <= 1;
            c0_we    <= 1;
            c0_owner <= C0_LOADER;      // a write answers nobody
            c0_addr  <= cd_wq_head_word[23:1];
            c0_wdata <= cd_wq_head_data;
            c0_be    <= cd_wq_head_be;
            cd_wq_rp <= cd_wq_rp + 1'd1;
        end
        else if (want_m1) begin
            c0_req   <= 1;
            c0_owner <= C0_M1;
            c0_addr  <= m1_word;
        end
        else if (ROM_SRAM && cp_st == CP_RD) begin
            c0_req   <= 1;
            c0_owner <= C0_LOADER;
            c0_cp    <= 1;
            c0_addr  <= cp_src;
            cp_st    <= CP_RD_WAIT;
        end
    end

    // ---- CRAM1 ----
    if (c1_req && c1_ack) begin
        c1_req <= 0;
        case (c1_owner)
            C1_A: begin
                adpcma_dout <= adpcma_addr[0] ? c1_rdata[15:8] : c1_rdata[7:0];
                adpcma_ack  <= adpcma_req;
            end
            C1_B: begin
                adpcmb_dout <= adpcmb_byte[0] ? c1_rdata[15:8] : c1_rdata[7:0];
                adpcmb_ack  <= adpcmb_req;
            end
            default: ;
        endcase
    end
    if (!c1_req || c1_ack) begin
        c1_we <= 0;
        c1_be <= 2'b11;
        if (dl_c1) begin
            c1_req   <= 1;
            c1_we    <= 1;
            c1_owner <= C1_LOADER;
            c1_addr  <= dl_head_word[23:1];
            c1_wdata <= dl_head_data;
            dl_rp    <= dl_rp + 1'd1;
        end
        else if (want_c1fill) begin
            c1_req   <= 1;
            c1_we    <= 1;
            c1_owner <= C1_LOADER;
            c1_addr  <= {4'b0000, c1fill[18:0]};
            c1_wdata <= 16'h0000;
            c1fill   <= c1fill + 1'd1;
        end
        else if (CD_BUILD && cd_wq_c1) begin
            c1_req   <= 1;
            c1_we    <= 1;
            c1_owner <= C1_LOADER;      // a write answers nobody
            c1_addr  <= cd_wq_head_word[23:1];
            c1_wdata <= cd_wq_head_data;
            c1_be    <= cd_wq_head_be;
            cd_wq_rp <= cd_wq_rp + 1'd1;
        end
        else if (want_a) begin
            c1_req   <= 1;
            c1_owner <= C1_A;
            c1_addr  <= adpcma_addr[23:1];
        end
        else if (want_b) begin
            c1_req   <= 1;
            c1_owner <= C1_B;
            c1_addr  <= adpcmb_byte[23:1];
        end
    end

    // ---- SDRAM ----
    // rd and wr are levels until the request is accepted, which is when ready falls
    if (!sd_ready) begin
        sd_rd <= 0;
        sd_wr <= 0;
    end
    // Word 0 is in dout on the first clock ready is seen high; the other three follow
    if (~&cr_shift) begin
        CR_DOUBLE[cr_shift*16 +:16] <= sd_dout;
        cr_shift <= cr_shift - 1'd1;
    end
    if (CD_BUILD) rw_take <= 0;
    if (CD_BUILD) pck1_since <= pck1_fall ? 7'd0 : pck1_since + {6'd0, ~pck1_since[6]};
    if (CD_BUILD && rr_n != 0) begin
        rr_data <= {sd_dout, rr_data[63:16]};
        rr_n    <= rr_n + 1'd1;
        if (&rr_n) rr_done <= ~rr_done;     // with word 3, so the whole burst is there when the client sees it
    end
    if (sd_ready && !sd_rd && !sd_wr) begin
        if (crom_run) begin
            CR_DOUBLE[63:48] <= sd_dout;
            crom_run <= 0;
            cr_shift <= 2;
        end
        if (CD_BUILD && spr_rd_run) begin       // word 0 of the burst; the other three pass
            prom_data_r  <= sd_dout;
            prom_ready_r <= 1;
            spr_rd_run   <= 0;
        end
        if (CD_BUILD) spr_wr_run <= 0;
        if (CD_BUILD && rr_run) begin           // word 0; the other three follow on the next clocks
            rr_data <= {sd_dout, rr_data[63:16]};
            rr_run  <= 0;
            rr_n    <= 1;
        end
        if (crom_pend | req_crom) begin
            crom_pend <= 0;
            crom_run  <= 1;
            sd_rd     <= 1;
            sd_addr   <= CROM_ADDR[25:1];
        end
        else if (CD_BUILD && tr_spr_pend) begin
            tr_spr_pend <= 0;
            spr_rd_run  <= 1;
            sd_rd       <= 1;
            sd_addr     <= cd_spr_word;
        end
        else if (dl_sd) begin
            sd_wr   <= 1;
            sd_addr <= dl_head_word;
            sd_din  <= dl_head_data;
            sd_bs   <= 2'b11;
            dl_rp   <= dl_rp + 1'd1;
        end
        else if (want_sdfill) begin
            sd_wr   <= 1;
            sd_addr <= {4'b0000, sdfill[20:0]};
            sd_din  <= 16'h0000;
            sd_bs   <= 2'b11;
            sdfill  <= sdfill + 1'd1;
        end
        else if (CD_BUILD && cd_wq_sd) begin
            spr_wr_run <= 1;
            sd_wr      <= 1;
            sd_addr    <= cd_wq_head_word;
            sd_din     <= cd_wq_head_data;
            sd_bs      <= cd_wq_head_be;
            cd_wq_rp   <= cd_wq_rp + 1'd1;
        end
        else if (CD_BUILD && rr_want) begin
            rr_run  <= 1;
            sd_rd   <= 1;
            sd_addr <= rr_word;
        end
        else if (CD_BUILD && rw_want) begin
            rw_take <= 1;
            sd_wr   <= 1;
            sd_addr <= rw_word;
            sd_din  <= rw_data;
            sd_bs   <= 2'b11;
        end
    end

    // ---- SRAM ----
    if (FX_USED && fx_done) begin
        fx_run <= 0;
        case (fx_owner)
            FX_VIDEO: SROM_DATA <= fx_rdata;
            FX_RD: if (CD_BUILD) begin
                prom_data_r  <= fx_rdata;
                prom_ready_r <= 1;
            end else begin
                m1_dout <= m1_addr[0] ? fx_rdata[15:8] : fx_rdata[7:0];
                m1_ack  <= m1_req;
            end
            default: if (CD_BUILD) CD_FIX_DTACK <= 1;
            else begin
                cp_w  <= cp_w + 1'd1;
                cp_st <= (&cp_w || cp_dirty) ? CP_IDLE : CP_RD;
            end
        endcase
    end
    if (FX_USED && fx_on && (!fx_run || fx_done)) begin
        if ((fix_pend | req_fix) && (CD_BUILD || fix_in_sram)) begin
            fix_pend <= 0;
            fx_run   <= 1;
            fx_req   <= ~fx_req;
            fx_owner <= FX_VIDEO;
            fx_we    <= 0;
            fx_word  <= {1'b0, fix_tile};
        end
        else if (!CD_BUILD && cp_st == CP_WR) begin
            fx_run   <= 1;
            fx_req   <= ~fx_req;
            fx_owner <= FX_WR;
            fx_we    <= 1;
            fx_word  <= cp_w;
            fx_wdata <= cp_data;
            fx_be    <= 2'b11;
            cp_st    <= CP_WR_WAIT;
        end
        else if (!CD_BUILD && want_m1_sram) begin
            fx_run   <= 1;
            fx_req   <= ~fx_req;
            fx_owner <= FX_RD;
            fx_we    <= 0;
            fx_word  <= m1_sram_word;
        end
        else if (CD_BUILD && tr_fix_pend) begin
            tr_fix_pend <= 0;
            fx_run   <= 1;
            fx_req   <= ~fx_req;
            fx_owner <= FX_RD;
            fx_we    <= 0;
            fx_word  <= {1'b0, cd_fix_word};
        end
        else if (CD_BUILD && cd_wq_fx) begin
            fx_run   <= 1;
            fx_req   <= ~fx_req;
            fx_owner <= FX_WR;
            fx_we    <= 1;
            fx_word  <= {1'b0, cd_wq_head_word[16:1]};
            fx_wdata <= cd_wq_head_data;
            fx_be    <= cd_wq_head_be;
            cd_wq_rp <= cd_wq_rp + 1'd1;
        end
    end

    rfsh_since <= rfsh_since + 1'd1;
    if ((rfsh_slot && rfsh_since >= RFSH_MIN) || rfsh_since >= RFSH_MAX) begin
        sd_refresh <= ~sd_refresh;
        rfsh_since <= 0;
    end

    if (!nRESET) begin
        m68k_pend <= 0;
        fix_pend  <= 0;
        crom_pend <= 0;
        tr_fix_pend <= 0;
        tr_spr_pend <= 0;
        prom_ready_r <= 0;
        CD_FIX_DTACK <= 0;
        m1_ack     <= m1_req;
        adpcma_ack <= adpcma_req;
        adpcmb_ack <= adpcmb_req;
        cd_wq_wp <= 0;
        cd_wq_rp <= 0;
    end
end

assign ss_idle = m1_req == m1_ack && adpcma_req == adpcma_ack && adpcmb_req == adpcmb_ack
              && fx_req == fx_ack && !fx_run && !c0_req && !c1_req && !sd_rd && !sd_wr && sd_ready
              && cr_shift == 2'b11 && !crom_run && !m68k_pend && !crom_pend && !fix_pend;

endmodule
