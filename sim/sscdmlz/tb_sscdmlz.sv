// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// rtl/cd/cd_ss_mlz.sv, the CD core's compressed save state, in front of the real save state engine (rtl/ss/ss_engine.sv).
// The scaffolding is sim/ssbk's: two sides A and B, each an engine (IDLE 4,000) on a toy design with three chains and
// three RAMs, and bulk regions on chips 0 (CRAM0's controller with a PSRAM model, at the MVS backup RAM's place), 2 and 3.
// Chip 2 is one sparse array per side that also holds the shim's staging area. Chips 2 and 3 answer after 1 to 40
// CLK_96M clocks, as in sim/ssbk. Each engine has a cd_ss_mlz (IDLE 2,000, PING 500) in front; the Pocket's side of the
// shim is driven as core_bridge_cmd.v and the bridge do. The save cases run on A; the load cases write A's blobs into B,
// one bridge write every 88 clk_74a (1.18 us; the shortest measured on the Pocket is 1.4 us, docs/hw-tests.md).
//
// Save cases, in four saves on A:
//   test_save_blob   save 1: busy until ok; the size; words 0 to 7 as in layout 4 (cd_ss_mlz.sv), the sum recomputed here;
//                    the console frozen at every read of the blob (a release before the last word fails it)
//   test_reread      save 1: words 0 to 299, then 44 to 299 again: the same words
//   test_release     save 1: nothing read after the last word: ss_busy falls within 1,000 CLK_96M clocks of that read
//   test_twice       save 2, the same state: the same blob, word for word
//   test_tail_reads  save 2: the last word, 80 clk_74a later words 100 to 355 and 256 words past the end: the in-blob
//                    words as first read, ss_busy high throughout, released within IDLE + 1,000 CLK_48M of the last read
//   test_abandon     save 3, never read: released within IDLE + 1,000 CLK_48M clocks of the ok
//   test_noise       save 4, every bulk region random: size above the raw size, at most savestate_maxloadsize, complete
// Load cases, on B, which is randomized before each; "nothing changed" is every chain bit, RAM entry and bulk word:
//   test_round_trip     A's save 1, the load command after the last write, then before the first with the staging memory
//                       at its slowest; save 4's (all literals) too. B equals A, entry by entry, ok
//   test_descending     words 0 to 7, then the rest from the last down: B equals A
//   test_layout2, test_layout3, test_bad_magic, test_bad_tag, test_bad_rawsize, test_bad_sum: err, nothing changed
//   test_bad_size       word 2 four bytes more than is written; and word 2 above savestate_maxloadsize, whose later words
//                       must not arm another load: err, nothing changed, nothing written past the staging bound
//   test_past_bound     a write at savestate_maxloadsize: err, nothing changed
//   test_cut            the last 40 words never written: err, nothing changed
//   test_early_words    ss_quiet low for 10 us (one stream word waits for the freeze): ok, B equals A. For 20 us (two
//                       wait): err, nothing changed. Then a load works
//   test_overrun        the staging memory slower than the writes: err, nothing changed
//   test_never_quiet    the freeze never lands (the engine gives up after 44 ms): err, nothing changed
//   test_save_after_load  a save on B right after a load gives A's blob
//   test_load_in_serve  a load while the shim still serves that save, nothing read: ok, B equals A
//   test_busy           every save that compresses to under half: busy at most SAVE_GAPS GAPs of the engine a raw word
//   test_bound          (MAXLOAD_TEST set, a run of its own) save 1 against a bound below its size: err, the console
//                       released, every entry of A unchanged, nothing staged past the bound
// Assertions on for the whole run, counted:
//   test_engine_write   at every engine write the engine is in S_WAIT with nothing pending (S_RUN for a load's word 0),
//                       and during a load no staging access of the shim's is in flight; its staging reads start only with
//                       the engine idle
//   test_frozen_only    nothing goes to ss_bk while the console runs
//   staging time        every stream word's two staging writes end within the 88 clk_74a gap of its bridge write
//   test_sample      at every clock the shim takes e_rd_data, the engine is in S_WAIT, nothing pending, and the word it
//                    delivered is the one asked; the count must be the raw words of each save, plus the tag
//   test_done_order  savestate_size steady for two CLK_48M clocks before ok rises and while ok is up; from 8 CLK_48M
//                    clocks after the start's ack until the ok, busy or ok is up (the toggle's crossing comes first, as
//                    in the engine itself)
//   test_bk_rule     bk_req is 0 on the clock after a bk_ack; e_bk_ack rises only for the engine's own request (its
//                    fields on the port)
// The words the shim reads from the engine on save 1 are recorded and compared with the toy design's real state.
// Plusargs: +raw=FILE and +blob=FILE dump save 1's raw blob and compressed blob (big endian words);
// +mutate=noping drops the shim's keep-alives on their way to the engine (save 1 must fail with an err: the engine
// releases the console while the shim still reads or codes it).
// +mutate=sum adds 1 to word 5 in the +blob dump (tools/check_ss_lz.py must refuse it);
// +mutate=flip flips bit 0 of stream byte 20 in the first blob loaded and fixes word 5 to match: test_round_trip must
// fail, on an err or on B different.
`timescale 1ns/1ps
module tb_sscdmlz #(
    parameter real SAVE_GAPS = 1.30,
    parameter int MAXLOAD_TEST = 0          // nonzero: the shims' savestate_maxloadsize, and only test_bound runs
);
    localparam int N48 = 40, N48N = 7, N96 = 33, NRAM = 3, NBK = 3, C0_AW = 12, SD_AW = 10, TOY = 256;
    localparam int BK_LW   [NBK] = '{C0_AW, SD_AW, 8};
    localparam int BK_CHIP [NBK] = '{0, 2, 3};
    localparam int BK_BASE [NBK] = '{'hD20000 >> 1, 'h1000, 'h200};
    localparam int RAM_AW [NRAM] = '{4, 3, 3};
    localparam int RAM_DW [NRAM] = '{8, 16, 32};
    localparam int MDW = 32;
    localparam logic [31:0] BASE = 32'h9000_0000, TAG = 32'h1234_5678, MAGIC = 32'h4E47_5353;
    localparam logic [7:0]  BK_HI = 8'hD2;
    localparam int STG = 'h0400000;
    localparam int E_IDLE = 4000, S_IDLE = 2000, PING = 500;
    // The raw blob's layout: header, chains (2 + 1 + 2 words), RAMs (4, 4 and 8 words), bulk regions
    localparam int RS0 = 13, RS1 = 17, RS2 = 21, BK0 = 29, BK1 = BK0 + (1 << (C0_AW - 1)), BK2 = BK1 + (1 << (SD_AW - 1));
    localparam int WORDS = BK2 + TOY / 2;
    localparam real T96 = 10.4, T48 = 20.8;

    logic CLK_96M = 0, CLK_48M = 0, clk74 = 0;
    initial forever begin
        #5.2;
        CLK_96M = ~CLK_96M;
        if (CLK_96M) CLK_48M = ~CLK_48M;
    end
    always #6.734 clk74 = ~clk74;
    task automatic tick(input int n); repeat (n) @(posedge clk74); endtask

    logic [31:0] addr [2], wd [2];
    logic        rd [2], wr [2], start [2], load [2];
    wire  [31:0] rdata [2], size [2], maxsz [2];
    wire         s_ack [2], s_busy [2], s_ok [2], s_err [2], l_ack [2], l_busy [2], l_ok [2], l_err [2];
    bit          noping = 0;

    logic [N48-1:0]  c48 [2];
    logic [N48N-1:0] c48n [2];
    logic [N96-1:0]  c96 [2];
    logic [7:0]      r0 [2][16];
    logic [15:0]     r1 [2][8];
    logic [31:0]     r2 [2][8];
    logic [15:0]     toy [2][TOY];              // chip 3's region

    logic        quiet [2] = '{1'b1, 1'b1};
    int          lat [2] = '{0, 0};             // CLK_96M clocks of a staging access; 0: random 1 to 40
    wire         frz_a [2];
    int          n_ewr = 0, n_srd = 0, n_stg = 0;
    realtime     wr_t [int], worst_stg = 0;     // by blob word index: B's bridge writes not yet staged
    bit          timing_on = 0;
    logic [31:0] raw [int];                     // the words the shim took from A's engine, while recording
    bit          recording = 0;
    int          n_sample [2] = '{0, 0}, n_bk [2] = '{0, 0}, n_order [2] = '{0, 0};

    for (genvar k = 0; k < 2; k++) begin : side
        wire frz, rst, sh48, si48, sh48n, si48n, sh96, si96, mwe, mrd;
        wire [4:0]  sel;
        wire [15:0] ma;
        wire [MDW-1:0] mwd;
        // Engine and shim
        wire [31:0] e_addr, e_wd, e_rdata, e_size;
        wire        e_rd, e_wr, e_start, e_load, e_sbusy, e_sok, e_serr, e_lbusy, e_lok, e_lerr, frozen;
        wire        e_bk_req, e_bk_we, e_bk_ack;
        wire  [1:0] e_bk_chip;
        wire [24:0] e_bk_addr;
        wire [15:0] e_bk_wdata;
        // The shim's port stage to the memories
        wire        bk_req, bk_we, bk_ack;
        wire  [1:0] bk_chip;
        wire [24:0] bk_addr;
        wire [15:0] bk_wdata, bk_rdata;
        wire [15:0] c0_rdata;
        wire        c0_ack;
        logic        t_ack = 0;
        logic [15:0] t_rdata = 0;
        int          t_wait = 0;
        logic [15:0] sd [int];                  // chip 2: the region at 'h1000 and the staging area
        assign bk_ack   = bk_chip == 0 ? c0_ack : t_ack;
        assign bk_rdata = bk_chip == 0 ? c0_rdata : t_rdata;
        always @(posedge CLK_96M) begin
            t_ack <= 0;
            if (bk_req && bk_chip != 0 && !t_ack) begin
                if (t_wait == 0) t_wait <= bk_chip == 2 && bk_addr >= STG && lat[k] != 0 ? lat[k] : 1 + $urandom % 40;
                else if (t_wait == 1) begin
                    if (bk_chip == 1) $fatal(1, "side %0d: chip 1 word %h", k, bk_addr);
                    if (bk_chip == 3) begin
                        if (bk_addr < 'h200 || bk_addr >= 'h200 + TOY) $fatal(1, "side %0d: SRAM word %h", k, bk_addr);
                        if (bk_we) toy[k][bk_addr - 'h200] <= bk_wdata;
                        t_rdata <= toy[k][bk_addr - 'h200];
                    end else begin
                        if (!(bk_addr >= 'h1000 && bk_addr < 'h1000 + (1 << SD_AW)) &&
                            !(bk_addr >= STG && bk_addr < STG + int'(maxsz[k]) / 2))
                            $fatal(1, "side %0d: SDRAM word %h outside the region and the staging area", k, bk_addr);
                        if (bk_we) sd[int'(bk_addr)] = bk_wdata;
                        if (k == 1 && timing_on && bk_we && bk_addr >= STG && bk_addr[0]) begin
                            automatic int i = (int'(bk_addr) - STG) / 2 + 8;
                            if (wr_t.exists(i)) begin
                                if ($realtime - wr_t[i] > worst_stg) worst_stg = $realtime - wr_t[i];
                                wr_t.delete(i);
                                n_stg++;
                            end
                        end
                        t_rdata <= sd.exists(int'(bk_addr)) ? sd[int'(bk_addr)] : 16'hDEAD;
                    end
                    t_ack <= 1;
                    t_wait <= 0;
                end else t_wait <= t_wait - 1;
            end
        end
        always @(posedge CLK_96M)
            if (bk_req && bk_chip == 0 && bk_addr[24:15] != 10'({BK_HI, 15'd0} >> 15))
                $fatal(1, "side %0d: CRAM0 word %h outside the backup RAM", k, bk_addr);
        wire [MDW-1:0] mrdata = sel == 0 ? MDW'(r0[k][ma[3:0]]) : sel == 1 ? MDW'(r1[k][ma[2:0]]) : MDW'(r2[k][ma[2:0]]);

        always @(posedge CLK_48M) begin
            if (sh48) c48[k] <= {si48, c48[k][N48-1:1]};
            if (mwe && sel == 0) r0[k][ma[3:0]] <= mwd[7:0];
            if (mwe && sel == 1) r1[k][ma[2:0]] <= mwd[15:0];
            if (mwe && sel == 2) r2[k][ma[2:0]] <= 32'(mwd);
        end
        always @(negedge CLK_48M) if (sh48n) c48n[k] <= {si48n, c48n[k][N48N-1:1]};
        always @(posedge CLK_96M) if (sh96) c96[k] <= {si96, c96[k][N96-1:1]};

        // The engine's bridge clock is CLK_48M, as in the CD build
        ss_engine #(.BASE(BASE), .N48(N48), .N48N(N48N), .N96(N96), .NRAM(NRAM), .RAM_AW(RAM_AW), .RAM_DW(RAM_DW),
                    .TAG(TAG), .MDW(MDW), .NBK(NBK), .BK_LW(BK_LW), .BK_CHIP(BK_CHIP), .BK_BASE(BK_BASE),
                    .IDLE(E_IDLE)) eng (
            .clk_74a(CLK_48M), .CLK_96M(CLK_96M), .CLK_48M(CLK_48M),
            .bridge_addr(e_addr), .bridge_rd(e_rd), .bridge_wr(e_wr && !noping), .bridge_wr_data(e_wd),
            .bridge_rd_data(e_rdata),
            .savestate_addr(), .savestate_size(e_size), .savestate_maxloadsize(),
            .savestate_start(e_start), .savestate_start_ack(), .savestate_start_busy(e_sbusy),
            .savestate_start_ok(e_sok), .savestate_start_err(e_serr),
            .savestate_load(e_load), .savestate_load_ack(), .savestate_load_busy(e_lbusy),
            .savestate_load_ok(e_lok), .savestate_load_err(e_lerr),
            .ss_quiet(quiet[k]), .ss_freeze(frz), .ss_restore(rst), .ss_mem_sel(sel), .ss_mem_addr(ma), .ss_mem_wdata(mwd),
            .ss_mem_we(mwe), .ss_mem_rd(mrd), .ss_mem_rdata(mrdata),
            .ss_shift_CLK_48M(sh48), .ss_si_CLK_48M(si48), .ss_so_CLK_48M(c48[k][0]),
            .ss_shift_CLK_48M_neg(sh48n), .ss_si_CLK_48M_neg(si48n), .ss_so_CLK_48M_neg(c48n[k][0]),
            .ss_shift_CLK_96M(sh96), .ss_si_CLK_96M(si96), .ss_so_CLK_96M(c96[k][0]),
            .ss_bk_req(e_bk_req), .ss_bk_we(e_bk_we), .ss_bk_chip(e_bk_chip), .ss_bk_addr(e_bk_addr),
            .ss_bk_wdata(e_bk_wdata), .ss_bk_rdata(bk_rdata), .ss_bk_ack(e_bk_ack),
            .ss_go(1'b1), .ss_at_go(), .ss_busy(frozen));

        cd_ss_mlz #(.BASE(BASE), .STG_BASE(25'(STG)), .IDLE(S_IDLE), .PING(PING), .MAXLOAD(MAXLOAD_TEST)) shim (
            .clk_74a(clk74), .CLK_96M(CLK_96M), .CLK_48M(CLK_48M),
            .bridge_addr(addr[k]), .bridge_wr_data(wd[k]), .bridge_rd(rd[k]), .bridge_wr(wr[k]),
            .bridge_rd_data(rdata[k]),
            .savestate_addr(), .savestate_size(size[k]), .savestate_maxloadsize(maxsz[k]),
            .savestate_start(start[k]), .savestate_start_ack(s_ack[k]), .savestate_start_busy(s_busy[k]),
            .savestate_start_ok(s_ok[k]), .savestate_start_err(s_err[k]),
            .savestate_load(load[k]), .savestate_load_ack(l_ack[k]), .savestate_load_busy(l_busy[k]),
            .savestate_load_ok(l_ok[k]), .savestate_load_err(l_err[k]),
            .e_addr(e_addr), .e_wr_data(e_wd), .e_rd(e_rd), .e_wr(e_wr), .e_rd_data(e_rdata), .e_size(e_size),
            .e_start(e_start), .e_load(e_load),
            .e_start_busy(e_sbusy), .e_start_ok(e_sok), .e_start_err(e_serr),
            .e_load_busy(e_lbusy), .e_load_ok(e_lok), .e_load_err(e_lerr), .e_frozen(frozen),
            .e_bk_req(e_bk_req), .e_bk_we(e_bk_we), .e_bk_chip(e_bk_chip), .e_bk_addr(e_bk_addr),
            .e_bk_wdata(e_bk_wdata), .e_bk_ack(e_bk_ack),
            .bk_req(bk_req), .bk_we(bk_we), .bk_chip(bk_chip), .bk_addr(bk_addr), .bk_wdata(bk_wdata),
            .bk_rdata(bk_rdata), .bk_ack(bk_ack),
            .z_reset(z_reset), .z_dec(z_dec), .z_in_valid(z_in_valid), .z_in_end(z_in_end), .z_out_ready(z_out_ready),
            .z_length(z_length), .z_in_data(z_in_data), .z_in_ready(z_in_ready), .z_out_valid(z_out_valid),
            .z_done(z_done), .z_out_data(z_out_data));

        // The engine is cd_mlz's, lent while the console is frozen; no disc group here
        wire        z_reset, z_dec, z_in_valid, z_in_end, z_out_ready, z_in_ready, z_out_valid, z_done;
        wire [23:0] z_length;
        wire  [7:0] z_in_data, z_out_data;
        cd_mlz zdec (
            .CLK_48M(CLK_48M), .ss_busy(frozen),
            .zd_req(1'b0), .zd_first(1'b0), .zd_base(19'd0), .zd_done(), .zd_more(), .zd_err(),
            .zb_sel(), .zb_addr(), .zb_q(32'd0), .zw_req(), .zw_word(), .zw_data(), .zw_done(1'b0),
            .s_reset(z_reset), .s_dec(z_dec), .s_in_valid(z_in_valid), .s_in_end(z_in_end), .s_out_ready(z_out_ready),
            .s_length(z_length), .s_in_data(z_in_data), .s_in_ready(z_in_ready), .s_out_valid(z_out_valid),
            .s_done(z_done), .s_out_data(z_out_data));

        wire [21:16] ca;
        wire [15:0] cdq;
        wire        cclk, cadv, ccre, cce0, cce1, coe, cwe, cub, clb;
        cram_ctrl #(.RD_WAIT(8), .WR_WAIT(7)) ctrl (
            .clk(CLK_96M), .rst(1'b0),
            .cram_a(ca), .cram_dq(cdq), .cram_wait(1'b0), .cram_clk(cclk), .cram_adv_n(cadv), .cram_cre(ccre),
            .cram_ce0_n(cce0), .cram_ce1_n(cce1), .cram_oe_n(coe), .cram_we_n(cwe), .cram_ub_n(cub), .cram_lb_n(clb),
            .req(bk_req && bk_chip == 0), .we(bk_we), .addr(bk_addr[22:0]), .wdata(bk_wdata), .be(2'b11),
            .rdata(c0_rdata), .ack(c0_ack));
        psram_model #(.QUIET(1)) mem (
            .a(ca), .dq(cdq), .clk(cclk), .cre(ccre), .adv_n(cadv), .ce0_n(cce0), .ce1_n(cce1), .oe_n(coe),
            .we_n(cwe), .ub_n(cub), .lb_n(clb), .fpga_dq_oe(ctrl.dq_oe));

        // No engine access while the engine still holds another
        always @(posedge CLK_96M) if (eng.br_new && eng.br_pend && eng.st != eng.S_RUN)
            $fatal(1, "side %0d: an engine access came while another was pending", k);

        // test_sample: the shim takes the word only once the engine has delivered it
        always @(posedge CLK_48M) if (shim.take) begin
            n_sample[k]++;
            if (eng.st != eng.S_WAIT || eng.br_pend || int'(eng.cur_idx) != int'(shim.e_idx))
                $fatal(1, "side %0d: word %0d taken with the engine in state %0d, pending %0d, on word %0d", k,
                       shim.e_idx, eng.st, eng.br_pend, eng.cur_idx);
            if (k == 0 && recording) raw[int'(shim.e_idx)] = e_rdata;
        end

        assign frz_a[k] = frozen;

        // test_engine_write
        logic otog_q = 0;
        always @(posedge CLK_48M) if (!noping) begin
            if (e_wr) begin
                n_ewr++;
                if (!((eng.st == eng.S_RUN && e_addr == BASE) || (eng.st == eng.S_WAIT && !eng.br_pend)))
                    $fatal(1, "side %0d: write of engine word %0d with the engine in state %0d, pending %0d", k,
                           (e_addr - BASE) / 4, eng.st, eng.br_pend);
                if (eng.loading && frozen && shim.o_busy)
                    $fatal(1, "side %0d: engine write with a staging access in flight", k);
            end
            otog_q <= shim.o_tog;
            if (otog_q != shim.o_tog && !shim.o_we && eng.loading && frozen) begin
                n_srd++;
                if (eng.st != eng.S_WAIT || eng.br_pend)
                    $fatal(1, "side %0d: staging read with the engine in state %0d, pending %0d", k, eng.st, eng.br_pend);
            end
        end

        // test_frozen_only
        always @(posedge CLK_96M) if (!noping && bk_req && !frozen)
            $fatal(1, "side %0d: ss_bk %s of chip %0d word %h while the console runs", k, bk_we ? "write" : "read",
                   bk_chip, bk_addr);

        // test_bk_rule
        logic ack_q = 0;
        always @(posedge CLK_96M) begin
            ack_q <= bk_ack;
            if (ack_q && bk_req) $fatal(1, "side %0d: bk_req up on the clock after an ack", k);
            if (e_bk_ack && (!e_bk_req || bk_we != e_bk_we || bk_chip != e_bk_chip || bk_addr != e_bk_addr ||
                             (e_bk_we && bk_wdata != e_bk_wdata)))
                $fatal(1, "side %0d: the engine acked for an access that is not its own", k);
            if (bk_ack) n_bk[k]++;
        end

        // test_done_order
        logic [31:0] sz1 = 0, sz2 = 0;
        logic        ok_q = 0, sack_q = 0;
        int          armed = -1;
        always @(posedge CLK_48M) begin
            sz1 <= size[k];
            sz2 <= sz1;
            ok_q <= s_ok[k];
            sack_q <= s_ack[k];
            if (s_ok[k] && !ok_q) begin
                n_order[k]++;
                if (size[k] != sz1 || sz1 != sz2) $fatal(1, "side %0d: size %0d %0d %0d around the ok", k, sz2, sz1, size[k]);
            end
            if (s_ok[k] && ok_q && size[k] != sz1) $fatal(1, "side %0d: size changed after the ok", k);
            if (s_ack[k] && !sack_q) armed <= 0;
            else if (armed >= 0) begin
                armed <= armed + 1;
                if (armed >= 8) begin
                    n_order[k]++;
                    if (s_ok[k] || s_err[k]) armed <= -1;
                    else if (!s_busy[k]) $fatal(1, "side %0d: neither busy nor ok, %0d clocks after the ack", k, armed);
                end
            end
        end
    end

    function automatic logic [22:0] bk_key(input int i);
        return {BK_HI, 15'(i)};
    endfunction

    // The Pocket's bridge: the word is sampled 4 clk_74a after the address, before the read's pulse, so it is the
    // previous read's word. pr(w) reads word w of side rs's blob (w < 0: sample only) and files the word it got under the
    // previous read's index: the first time in rd_ref, later compared with it
    int          gap = 88, prev = -1, n_cmp = 0, rs = 0;
    bit          busy_check = 0;
    realtime     last_rd;
    logic [31:0] rd_ref [int];
    task automatic pr(input int w);
        logic [31:0] d;
        if (w >= 0) addr[rs] = BASE + 32'(w * 4);
        tick(4);
        d = rdata[rs];
        if (busy_check && !frz_a[rs]) $fatal(1, "the console was released while the blob was read (word %0d)", w);
        if (prev >= 0) begin
            if (rd_ref.exists(prev)) begin
                if (rd_ref[prev] !== d) $fatal(1, "word %0d read again: %h, first %h", prev, d, rd_ref[prev]);
                n_cmp++;
            end else rd_ref[prev] = d;
        end
        prev = w;
        if (w >= 0) begin
            rd[rs] = 1;
            last_rd = $realtime;
            tick(1);
            rd[rs] = 0;
            tick(gap - 5);
        end
    endtask

    // Chip 0 and chip 2 sit inside the generate blocks, which take a constant index only
    function automatic logic [15:0] c0_get(input int k, input int i);
        return k == 0 ? side[0].mem.mem[bk_key(i)] : side[1].mem.mem[bk_key(i)];
    endfunction
    function automatic logic [15:0] sd_get(input int k, input int a);
        return k == 0 ? side[0].sd[a] : side[1].sd[a];
    endfunction

    task automatic randomize_side(input int k, input bit noise);
        logic [15:0] v;
        for (int i = 0; i < N48; i++) c48[k][i] = 1'($urandom);
        for (int i = 0; i < N48N; i++) c48n[k][i] = 1'($urandom);
        for (int i = 0; i < N96; i++) c96[k][i] = 1'($urandom);
        for (int i = 0; i < 16; i++) r0[k][i] = 8'($urandom);
        for (int i = 0; i < 8; i++) r1[k][i] = 16'($urandom);
        for (int i = 0; i < 8; i++) r2[k][i] = $urandom;
        // Partly compressible unless noise: zero runs, short periods, repeats and noise
        for (int i = 0; i < (1 << C0_AW); i++) begin
            v = noise ? 16'($urandom) : (i / 256) % 4 == 0 ? 16'd0 : (i / 256) % 4 == 1 ?
                16'($urandom) : (i / 256) % 4 == 2 ? 16'(i % 7) : 16'(i / 16);
            if (k == 0) side[0].mem.mem[bk_key(i)] = v; else side[1].mem.mem[bk_key(i)] = v;
        end
        for (int i = 0; i < (1 << SD_AW); i++) begin
            v = noise ? 16'($urandom) : i < 300 ? 16'(i % 3) : 16'($urandom % 4);
            if (k == 0) side[0].sd['h1000 + i] = v; else side[1].sd['h1000 + i] = v;
        end
        for (int i = 0; i < TOY; i++) toy[k][i] = noise ? 16'($urandom) : 16'(i & 8'hF0);
    endtask

    // Everything a load may change: chain bits, RAM entries, bulk words
    task automatic get_state(input int k, output logic [31:0] q [$]);
        q = {};
        for (int i = 0; i < N48; i++) q.push_back(32'(c48[k][i]));
        for (int i = 0; i < N48N; i++) q.push_back(32'(c48n[k][i]));
        for (int i = 0; i < N96; i++) q.push_back(32'(c96[k][i]));
        for (int i = 0; i < 16; i++) q.push_back(32'(r0[k][i]));
        for (int i = 0; i < 8; i++) q.push_back(32'(r1[k][i]));
        for (int i = 0; i < 8; i++) q.push_back(r2[k][i]);
        for (int i = 0; i < (1 << C0_AW); i++) q.push_back(32'(c0_get(k, i)));
        for (int i = 0; i < (1 << SD_AW); i++) q.push_back(32'(sd_get(k, 'h1000 + i)));
        for (int i = 0; i < TOY; i++) q.push_back(32'(toy[k][i]));
    endtask

    task automatic check_b(input logic [31:0] want_q [$], input string what);
        logic [31:0] q [$];
        get_state(1, q);
        foreach (q[i]) if (q[i] !== want_q[i]) $fatal(1, "%s: B's entry %0d is %h, want %h", what, i, q[i], want_q[i]);
        $display("sscdlz: %s: %0d entries of B compared", what, q.size());
        $fflush;
    endtask

    task automatic junk_staging;               // a stale tail or an unwritten word must not pass for the right one
        for (int i = 0; i < int'(maxsz[0]) / 2; i++) begin
            side[0].sd[STG + i] = 16'($urandom);
            side[1].sd[STG + i] = 16'($urandom);
        end
    endtask

    task automatic save(output int sz);
        realtime t0;
        start[rs] = 1;
        while (!s_ack[rs]) tick(1);
        start[rs] = 0;
        t0 = $realtime;
        tick(10);                               // the last save's ok is cleared when the command crosses
        while (!s_ok[rs]) begin
            if (s_err[rs]) $fatal(1, "save: error");
            if ($realtime - t0 > 50.0e6) $fatal(1, "save: no ok in 50 ms");
            tick(1);
        end
        sz = int'(size[rs]);
        if (sz % 4 != 0 || sz < 36 || sz > int'(maxsz[rs])) $fatal(1, "save: size %0d, at most %0d", sz, maxsz[rs]);
        $display("sscdlz: saved, %0d bytes from %0d raw (%0.1f%%), busy %0.1f us, %0.2f GAPs a raw word", sz,
                 side[0].e_size, 100.0 * sz / side[0].e_size, ($realtime - t0) / 1000, ($realtime - t0) / (57 * T48 * WORDS));
        // test_busy: on data that compresses, a save is bounded too: the Pocket gives up on one that stays busy
        if (2 * sz < side[0].e_size && ($realtime - t0) / (57 * T48 * WORDS) > SAVE_GAPS)
            $fatal(1, "test_busy: more than %0.2f GAPs a raw word", SAVE_GAPS);
    endtask

    // The Pocket's writes of a blob into B, and the load command. Writes are driven on the falling edge, 88 apart; the
    // first of a run must be aligned to it by the caller
    realtime last_wr;
    task automatic bw(input int w, input logic [31:0] d);
        addr[1] = BASE + 32'(w * 4);
        wd[1] = d;
        wr[1] = 1;
        last_wr = $realtime;
        if (w >= 8) wr_t[w] = $realtime;
        @(negedge clk74);
        wr[1] = 0;
        repeat (87) @(negedge clk74);
    endtask

    task automatic load_cmd;
        load[1] = 1;
        while (!l_ack[1]) tick(1);
        load[1] = 0;
        tick(10);
    endtask

    // Within 60 ms: the unpack here takes under 6 ms, the engine's give-up on a freeze 44 ms
    task automatic wait_answer;
        realtime t0 = $realtime;
        while (!l_ok[1] && !l_err[1]) begin
            if (!l_busy[1]) $fatal(1, "load: neither busy nor answered");
            if ($realtime - t0 > 60ms) $fatal(1, "load: not answered");
            tick(1);
        end
    endtask

    // words: how many of the blob's words are written; down: words 8 on from the last one. Returns the answer
    task automatic do_load(input logic [31:0] m [int], input int words, input bit cmd_first, input bit down,
                           output bit ok);
        wr_t.delete();
        junk_staging();
        if (cmd_first) load_cmd();
        @(negedge clk74);
        for (int w = 0; w < 8; w++) bw(w, m[w]);
        if (down) for (int w = words - 1; w >= 8; w--) bw(w, m[w]);
        else      for (int w = 8; w < words; w++) bw(w, m[w]);
        if (!cmd_first) load_cmd();
        wait_answer();
        if (l_ok[1] && l_err[1]) $fatal(1, "load: both ok and err");
        if (l_busy[1]) $fatal(1, "load: answered and still busy");
        ok = l_ok[1];
        if (frz_a[1]) $fatal(1, "load: answered with the console still frozen");
        $display("sscdlz: load answered %s, %0.1f us after the last write", ok ? "ok" : "err",
                 ($realtime - last_wr) / 1000);
    endtask

    task automatic good_load(input logic [31:0] m [int], input logic [31:0] a_state [$], input bit cmd_first,
                             input bit down, input string what);
        bit ok;
        realtime per;
        randomize_side(1, 0);
        do_load(m, int'(m[2]) / 4, cmd_first, down, ok);
        if (!ok) $fatal(1, "%s: answered err", what);
        // The last write to the ok is the unpack: scaled to the CD core's 1,872,500 raw words
        per = ($realtime - last_wr) / WORDS;
        if (!down) $display("sscdlz: %s: %0.2f GAPs a raw word, %0.2f s for the real blob", what, per / (57 * T48),
                            per * 1872500 / 1e9);
        check_b(a_state, what);
    endtask

    task automatic bad_load(input logic [31:0] m [int], input int words, input string what);
        logic [31:0] st_was [$];
        bit ok;
        randomize_side(1, 0);
        get_state(1, st_was);
        do_load(m, words, 0, 0, ok);
        if (ok) $fatal(1, "%s: answered ok", what);
        // A refusal costs the shim's IDLE and the engine's at most, unless the freeze never lands
        if (quiet[1] && $realtime - last_wr > (S_IDLE + 1000) * T48 + E_IDLE * T96)
            $fatal(1, "%s: answered %0.0f ns after the last write", what, $realtime - last_wr);
        check_b(st_was, what);
    endtask

    // Words 0 to 7 of the blob just read, the sum over its stream recomputed
    task automatic check_header(input int sz);
        logic [31:0] sum = 0;
        for (int w = 8; w < sz / 4; w++)
            sum += 32'({rd_ref[w][23:16], rd_ref[w][31:24]}) + 32'({rd_ref[w][7:0], rd_ref[w][15:8]});
        if (rd_ref[0] !== MAGIC || rd_ref[1] !== 4 || rd_ref[2] !== sz || rd_ref[3] !== TAG ||
            rd_ref[4] !== side[0].e_size || rd_ref[5] !== sum || rd_ref[6] !== 0 || rd_ref[7] !== 0)
            $fatal(1, "header %h %h %h %h %h %h %h %h, sum %h", rd_ref[0], rd_ref[1], rd_ref[2], rd_ref[3], rd_ref[4],
                   rd_ref[5], rd_ref[6], rd_ref[7], sum);
    endtask

    task automatic wait_release(input realtime from, input realtime limit, input string what);
        while (frz_a[rs]) begin
            @(posedge CLK_96M);
            if ($realtime - from > limit) $fatal(1, "%s: not released %0.0f ns after", what, limit);
        end
        $display("sscdlz: %s: released %0.0f ns after", what, $realtime - from);
    endtask

    task automatic read_all(input int words);
        prev = -1;
        for (int w = 0; w < words; w++) pr(w);
        pr(-1);
    endtask

    task automatic dump(input string name, input logic [31:0] m [int], input int words, input int bump5);
        int f = $fopen(name, "wb");
        if (f == 0) $fatal(1, "cannot open %s", name);
        for (int w = 0; w < words; w++) begin
            logic [31:0] v = m[w] + (w == 5 ? 32'(bump5) : 0);
            $fwrite(f, "%c%c%c%c", v[31:24], v[23:16], v[15:8], v[7:0]);
        end
        $fclose(f);
    endtask

    logic [N48-1:0]  was48;
    logic [N48N-1:0] was48n;
    logic [N96-1:0]  was96;
    logic [31:0] blob1 [int];
    logic [31:0] want;
    int sz1, sz, n_raw = 0, base_sample;
    string mut = "", name;
    initial begin
        void'($value$plusargs("mutate=%s", mut));
        noping = mut == "noping";
        for (int k = 0; k < 2; k++) begin
            addr[k] = 0; wd[k] = 0; rd[k] = 0; wr[k] = 0; start[k] = 0; load[k] = 0;
        end
        randomize_side(0, 0);
        randomize_side(1, 0);
        tick(20);
        if (MAXLOAD_TEST != 0) begin
            test_bound();
            $display("PASS sscdlz");
            $finish;
        end
        if (side[0].e_size != WORDS * 4) $fatal(1, "the engine's blob is %0d bytes, the bench expects %0d", side[0].e_size, WORDS * 4);
        $display("sscdlz: %0d raw words, at most %0d bytes compressed", WORDS, maxsz[0]);

        // Save 1: test_save_blob, test_reread, test_release; the words the shim takes are recorded
        was48 = c48[0]; was48n = c48n[0]; was96 = c96[0];
        get_state(0, a1);
        junk_staging();
        recording = 1;
        base_sample = n_sample[0];
        save(sz1);
        recording = 0;
        if (n_sample[0] - base_sample != WORDS - 8 + 1) $fatal(1, "save 1: %0d words taken", n_sample[0] - base_sample);
        busy_check = 1;
        prev = -1;
        for (int w = 0; w < 300; w++) pr(w);
        for (int w = 44; w < 300; w++) pr(w);
        for (int w = 300; w < sz1 / 4; w++) pr(w);
        pr(-1);
        busy_check = 0;
        check_header(sz1);
        $display("sscdlz: test_save_blob, test_reread: %0d words read again and equal", n_cmp);
        wait_release(last_rd, 1000 * T96, "test_release");
        blob1 = rd_ref;

        // The recorded engine words against the toy design's state
        for (int i = 0; i < N48; i++) begin if (raw[8 + i / 32][i % 32] !== was48[i]) $fatal(1, "raw: CLK_48M chain bit %0d", i); n_raw++; end
        for (int i = 0; i < N48N; i++) begin if (raw[10][i] !== was48n[i]) $fatal(1, "raw: CLK_48M_neg chain bit %0d", i); n_raw++; end
        for (int i = 0; i < N96; i++) begin if (raw[11 + i / 32][i % 32] !== was96[i]) $fatal(1, "raw: CLK_96M chain bit %0d", i); n_raw++; end
        for (int i = 0; i < 16; i++) begin if (raw[RS0 + i / 4][8 * (i % 4) +: 8] !== r0[0][i]) $fatal(1, "raw: RAM 0 entry %0d", i); n_raw++; end
        for (int i = 0; i < 8; i++) begin if (raw[RS1 + i / 2][16 * (i % 2) +: 16] !== r1[0][i]) $fatal(1, "raw: RAM 1 entry %0d", i); n_raw++; end
        for (int i = 0; i < 8; i++) begin if (raw[RS2 + i] !== r2[0][i]) $fatal(1, "raw: RAM 2 entry %0d", i); n_raw++; end
        for (int i = 0; i < (1 << (C0_AW - 1)); i++) begin
            want = {side[0].mem.mem[bk_key(2 * i + 1)], side[0].mem.mem[bk_key(2 * i)]};
            if (raw[BK0 + i] !== want) $fatal(1, "raw: CRAM0 word %0d: %h, want %h", i, raw[BK0 + i], want);
            n_raw++;
        end
        for (int i = 0; i < (1 << (SD_AW - 1)); i++) begin
            want = {side[0].sd['h1000 + 2 * i + 1], side[0].sd['h1000 + 2 * i]};
            if (raw[BK1 + i] !== want) $fatal(1, "raw: SDRAM word %0d: %h, want %h", i, raw[BK1 + i], want);
            n_raw++;
        end
        for (int i = 0; i < TOY / 2; i++) begin
            if (raw[BK2 + i] !== {toy[0][2 * i + 1], toy[0][2 * i]}) $fatal(1, "raw: SRAM word %0d", i);
            n_raw++;
        end
        $display("sscdlz: %0d raw fields the shim took compared with the design", n_raw);
        raw[0] = MAGIC; raw[1] = 2; raw[2] = WORDS * 4; raw[3] = TAG;
        for (int w = 4; w < 8; w++) raw[w] = 0;
        if ($value$plusargs("raw=%s", name)) dump(name, raw, WORDS, 0);
        if ($value$plusargs("blob=%s", name)) dump(name, blob1, sz1 / 4, mut == "sum" ? 1 : 0);

        // Save 2: test_twice, test_tail_reads
        junk_staging();
        base_sample = n_sample[0];
        save(sz);
        if (n_sample[0] - base_sample != WORDS - 8 + 1) $fatal(1, "save 2: %0d words taken", n_sample[0] - base_sample);
        if (sz != sz1) $fatal(1, "test_twice: %0d bytes, first save %0d", sz, sz1);
        rd_ref = blob1;
        n_cmp = 0;
        busy_check = 1;
        prev = -1;
        for (int w = 0; w < sz / 4 - 1; w++) pr(w);
        gap = 80;
        pr(sz / 4 - 1);
        gap = 88;
        for (int w = 100; w < 356; w++) pr(w);
        for (int w = sz / 4; w < sz / 4 + 256; w++) pr(w);
        pr(-1);
        busy_check = 0;
        if (n_cmp < sz / 4 + 256) $fatal(1, "test_twice: only %0d words compared", n_cmp);
        $display("sscdlz: test_twice, test_tail_reads: %0d words equal to save 1's", n_cmp);
        wait_release(last_rd, (S_IDLE + 1000) * T48, "test_tail_reads");

        // Save 3: test_abandon
        save(sz);
        wait_release($realtime, (S_IDLE + 1000) * T48, "test_abandon");

        load_cases();

        // Save 4: test_noise
        randomize_side(0, 1);
        get_state(0, a4);
        junk_staging();
        base_sample = n_sample[0];
        save(sz);
        if (n_sample[0] - base_sample != WORDS - 8 + 1) $fatal(1, "save 4: %0d words taken", n_sample[0] - base_sample);
        if (sz <= int'(side[0].e_size)) $fatal(1, "test_noise: %0d bytes from %0d raw", sz, side[0].e_size);
        rd_ref.delete();
        busy_check = 1;
        read_all(sz / 4);
        busy_check = 0;
        check_header(sz);
        wait_release(last_rd, 1000 * T96, "test_noise");
        blob4 = rd_ref;
        timing_on = 1;
        good_load(blob4, a4, 0, 0, "test_round_trip, all literals");
        timing_on = 0;

        if (worst_stg > 88 * 13.468 || n_stg == 0)
            $fatal(1, "staging: %0d words, worst %0.0f ns after the write", n_stg, worst_stg);
        $display("sscdlz: staging: %0d stream words, both writes done at most %0.0f ns after the bridge write (gap %0.0f ns)",
                 n_stg, worst_stg, 88 * 13.468);
        $display("sscdlz: test_engine_write %0d writes, %0d staging reads", n_ewr, n_srd);
        if (n_ewr == 0 || n_srd == 0) $fatal(1, "a check counted nothing");
        $display("sscdlz: test_sample %0d words taken, test_bk_rule %0d acks, test_done_order %0d checks",
                 n_sample[0], n_bk[0], n_order[0]);
        if (n_sample[0] == 0 || n_bk[0] == 0 || n_order[0] == 0 || n_raw == 0) $fatal(1, "a check counted nothing");
        $display("PASS sscdlz");
        $finish;
    end

    logic [31:0] a1 [$], a4 [$], blob4 [int];

    task automatic test_bound;
        logic [31:0] st_pre [$], st_post [$];
        logic [15:0] past [64];
        int lim = (MAXLOAD_TEST - 32) / 2;            // stream words staging may take
        realtime t0;
        get_state(0, st_pre);
        junk_staging();
        for (int i = 0; i < 64; i++) past[i] = side[0].sd[STG + lim + i];
        start[0] = 1;
        while (!s_ack[0]) tick(1);
        start[0] = 0;
        tick(10);
        t0 = $realtime;
        while (!s_err[0]) begin
            if (s_ok[0]) $fatal(1, "test_bound: answered ok, %0d bytes against a bound of %0d", size[0], maxsz[0]);
            if ($realtime - t0 > 100ms) $fatal(1, "test_bound: no answer");
            tick(1);
        end
        if (s_busy[0]) $fatal(1, "test_bound: err with busy still up");
        wait_release($realtime, (S_IDLE + 1000) * T48, "test_bound");
        get_state(0, st_post);
        foreach (st_post[i]) if (st_post[i] !== st_pre[i]) $fatal(1, "test_bound: A's entry %0d changed", i);
        for (int i = 0; i < 64; i++)
            if (side[0].sd[STG + lim + i] !== past[i]) $fatal(1, "test_bound: staging word %0d past the bound written", i);
        $display("sscdlz: test_bound: err, released, %0d entries of A unchanged, nothing staged past word %0d", st_post.size(),
                 lim);
    endtask

    task automatic load_cases;
        logic [31:0] bad [int], st_was [$];
        logic [15:0] w, w2;
        bit ok;
        int words = sz1 / 4;

        bad = blob1;
        if (mut == "flip") begin               // stream byte 20 is bits 31-24 of word 13, the low byte of a sum word
            w  = {bad[13][23:16], bad[13][31:24]};
            w2 = w ^ 16'h0001;
            {bad[13][23:16], bad[13][31:24]} = w2;
            bad[5] = bad[5] + 32'(w2) - 32'(w);
        end
        timing_on = 1;
        good_load(bad, a1, 0, 0, "test_round_trip, command after");
        lat[1] = 40;
        good_load(blob1, a1, 1, 0, "test_round_trip, command first, slowest staging");
        lat[1] = 0;
        good_load(blob1, a1, 0, 1, "test_descending");
        timing_on = 0;

        // A raw layout 2 blob, as an earlier build saved it: the engine's own words
        bad = raw;
        bad_load(bad, WORDS, "test_layout2");
        bad = blob1; bad[1] = 3;               bad_load(bad, words, "test_layout3");
        bad = blob1; bad[0] ^= 1;              bad_load(bad, words, "test_bad_magic");
        bad = blob1; bad[3] ^= 1;              bad_load(bad, words, "test_bad_tag");
        bad = blob1; bad[4] += 4;              bad_load(bad, words, "test_bad_rawsize");
        bad = blob1; bad[words / 2] ^= 1;      bad_load(bad, words, "test_bad_sum");
        bad = blob1; bad[2] += 4;              bad_load(bad, words, "test_bad_size, 4 more");
        bad = blob1; bad[2] = maxsz[1] + 4;    bad_load(bad, words, "test_bad_size, above the bound");
        // Index maxsize / 4 is one past the last: the chip 2 model stops on a write past the staging bound
        bad = blob1;
        randomize_side(1, 0);
        get_state(1, st_was);
        @(negedge clk74);
        for (int i = 0; i < 8; i++) bw(i, bad[i]);
        bw(int'(maxsz[1]) / 4, 32'hFFFF_FFFF);
        load_cmd();
        wait_answer();
        if ($realtime - last_wr > E_IDLE * T96 + 20000) $fatal(1, "test_past_bound: late answer");
        if (l_ok[1]) $fatal(1, "test_past_bound: answered ok");
        check_b(st_was, "test_past_bound");
        bad_load(blob1, words - 40, "test_cut");

        // One stream word can wait for the freeze, two cannot
        quiet[1] = 0;
        fork
            begin #10us; quiet[1] = 1; end
            good_load(blob1, a1, 0, 0, "test_early_words, 10 us");
        join
        quiet[1] = 0;
        fork
            begin #20us; quiet[1] = 1; end
            bad_load(blob1, words, "test_early_words, 20 us");
        join
        good_load(blob1, a1, 0, 0, "test_early_words, the next load");

        lat[1] = 200;
        bad_load(blob1, words, "test_overrun");
        lat[1] = 0;

        quiet[1] = 0;
        bad_load(blob1, words, "test_never_quiet");
        quiet[1] = 1;

        // test_save_after_load
        good_load(blob1, a1, 0, 0, "test_save_after_load, the load");
        rs = 1;
        junk_staging();
        save(sz);
        if (sz != sz1) $fatal(1, "test_save_after_load: %0d bytes, A's %0d", sz, sz1);
        rd_ref = blob1;
        n_cmp = 0;
        busy_check = 1;
        read_all(sz / 4);
        busy_check = 0;
        if (n_cmp < sz / 4) $fatal(1, "test_save_after_load: only %0d words compared", n_cmp);
        $display("sscdlz: test_save_after_load: %0d words equal to A's", n_cmp);
        wait_release(last_rd, 1000 * T96, "test_save_after_load");

        // test_load_in_serve: B saves something else, then A's blob is loaded while that save is still served
        randomize_side(1, 0);
        save(sz);
        if (!frz_a[1]) $fatal(1, "test_load_in_serve: not frozen after the save");
        good_load(blob1, a1, 0, 0, "test_load_in_serve");
        rs = 0;
    endtask

    initial begin
        #1s $fatal(1, "timeout");
    end
endmodule
