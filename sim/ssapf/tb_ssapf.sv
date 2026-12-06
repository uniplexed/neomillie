// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// A save and a load through the save state engine (rtl/ss/ss_engine.sv), as the Pocket makes them. sim/top's bench runs
// unchanged; bound into its neogeo_pocket are two save state netlists, as in sim/ssxfer: A in step with the source, B
// frozen from power on. Each has its own engine, driven by a model of the Pocket's bridge:
//   at +xferat=MS (275 by default) the save command goes to A's engine, which freezes A at a quiet clock and shifts
//   its chains into its buffer; the model polls for done and reads the blob word by word, 1.18 us apart, each word
//   sampled 4 clk_74a clocks after its address as the Pocket's bridge does, all but the last;
//   the model writes the blob into B's engine, then sends the load command; B's engine takes the words, shifts the
//   chains in and waits;
//   the model reads A's last word, so A's engine ends the save and waits.
// Then, as sim/ssxfer does, B's chips take A's contents, and the LO ROM (out of the blob), and the refresh phase is made
// one (the accepted difference); the MVS backup RAM travels in the blob, A's made random at the freeze and B's another,
// and ss_go releases both engines on one clock: restore, then release. From then B must equal A on every edge until
// the end of sim/top's bench. +apfmutate=K flips bit 0 of blob word K on its way into B: B must then differ.
`timescale 1ns/1ps
`include "neogeo_pocket_ss.svh"
module tb_ssapf;
    tb_top top();

    `define A top.dut.neogeo.shadow
    `define B top.dut.neogeo.shadowB

    localparam int N48 = `NEOGEO_POCKET_SS_BITS_CLK_48M, N48N = `NEOGEO_POCKET_SS_BITS_CLK_48M_NEG,
                   N96 = `NEOGEO_POCKET_SS_BITS_CLK_96M, NRAM = `NEOGEO_POCKET_SS_RAMS;
    localparam int RAM_AW [NRAM] = `NEOGEO_POCKET_SS_RAM_AW;
    localparam int RAM_DW [NRAM] = `NEOGEO_POCKET_SS_RAM_DW;
    localparam logic [31:0] BASE = 32'h9000_0000;
    localparam int BK_LW [1] = '{15}, BK_CHIP [1] = '{0}, BK_BASE [1] = '{'hD20000 >> 1};   // the MVS backup RAM

    wire clk74 = top.clk74;
    wire CLK_96M = `A.CLK_96M, CLK_48M = `A.CLK_48M;

    // ---- The two engines ----
    logic [31:0] a_addr = 0, b_addr = 0, a_wd = 0, b_wd = 0;
    logic        a_rd = 0, a_wr = 0, b_rd = 0, b_wr = 0, a_start = 0, a_load = 0, b_start = 0, b_load = 0;
    wire  [31:0] a_rdata, b_rdata, a_size;
    logic        go = 0, b_hold = 1;
    wire         a_at_go, b_at_go;
    wire         a_ack, a_busy, a_ok, a_err, al_ack, al_busy, al_ok, al_err;
    wire         b_ack, b_busy, b_ok, b_err, bl_ack, bl_busy, bl_ok, bl_err;
    wire         a_frz, a_rst, a_we, a_rd_m, a_sh48, a_si48, a_sh48n, a_si48n, a_sh96, a_si96;
    wire         b_frz, b_rst, b_we, b_rd_m, b_sh48, b_si48, b_sh48n, b_si48n, b_sh96, b_si96;
    wire  [4:0]  a_sel, b_sel;
    wire [15:0]  a_ma, b_ma;
    wire [25:0]  a_mwd, b_mwd;
    wire         a_bkreq, a_bkwe, b_bkreq, b_bkwe;
    wire  [1:0]  a_bkc, b_bkc;
    wire [24:0]  a_bka, b_bka;
    wire [15:0]  a_bkwd, b_bkwd;

    ss_engine #(.BASE(BASE), .N48(N48), .N48N(N48N), .N96(N96), .NRAM(NRAM), .RAM_AW(RAM_AW), .RAM_DW(RAM_DW),
                .RAM_SAVE(`NEOGEO_POCKET_SS_RAM_SAVE), .TAG(`NEOGEO_POCKET_SS_HASH), .NBK(1), .BK_LW(BK_LW), .BK_CHIP(BK_CHIP),
                .BK_BASE(BK_BASE)) ea (
        .clk_74a(clk74), .CLK_96M(CLK_96M), .CLK_48M(CLK_48M),
        .bridge_addr(a_addr), .bridge_rd(a_rd), .bridge_wr(a_wr), .bridge_wr_data(a_wd), .bridge_rd_data(a_rdata),
        .savestate_addr(), .savestate_size(a_size), .savestate_maxloadsize(),
        .savestate_start(a_start), .savestate_start_ack(a_ack), .savestate_start_busy(a_busy),
        .savestate_start_ok(a_ok), .savestate_start_err(a_err),
        .savestate_load(a_load), .savestate_load_ack(al_ack), .savestate_load_busy(al_busy),
        .savestate_load_ok(al_ok), .savestate_load_err(al_err),
        .ss_quiet(`A.save_quiet_s), .ss_freeze(a_frz), .ss_restore(a_rst), .ss_mem_sel(a_sel), .ss_mem_addr(a_ma),
        .ss_mem_wdata(a_mwd), .ss_mem_we(a_we), .ss_mem_rd(a_rd_m), .ss_mem_rdata(`A.ss_mem_rdata),
        .ss_shift_CLK_48M(a_sh48), .ss_si_CLK_48M(a_si48), .ss_so_CLK_48M(`A.ss_so_CLK_48M),
        .ss_shift_CLK_48M_neg(a_sh48n), .ss_si_CLK_48M_neg(a_si48n), .ss_so_CLK_48M_neg(`A.ss_so_CLK_48M_neg),
        .ss_shift_CLK_96M(a_sh96), .ss_si_CLK_96M(a_si96), .ss_so_CLK_96M(`A.ss_so_CLK_96M),
        .ss_bk_req(a_bkreq), .ss_bk_we(a_bkwe), .ss_bk_chip(a_bkc), .ss_bk_addr(a_bka), .ss_bk_wdata(a_bkwd),
        .ss_bk_rdata(`A.ss_bk_rdata), .ss_bk_ack(`A.ss_bk_ack),
        .ss_go(go), .ss_at_go(a_at_go), .ss_busy());

    // B never ran: its engine is told it is quiet, and B stays frozen until its engine holds the freeze
    ss_engine #(.BASE(BASE), .N48(N48), .N48N(N48N), .N96(N96), .NRAM(NRAM), .RAM_AW(RAM_AW), .RAM_DW(RAM_DW),
                .RAM_SAVE(`NEOGEO_POCKET_SS_RAM_SAVE), .TAG(`NEOGEO_POCKET_SS_HASH), .NBK(1), .BK_LW(BK_LW), .BK_CHIP(BK_CHIP),
                .BK_BASE(BK_BASE)) eb (
        .clk_74a(clk74), .CLK_96M(CLK_96M), .CLK_48M(CLK_48M),
        .bridge_addr(b_addr), .bridge_rd(b_rd), .bridge_wr(b_wr), .bridge_wr_data(b_wd), .bridge_rd_data(b_rdata),
        .savestate_addr(), .savestate_size(), .savestate_maxloadsize(),
        .savestate_start(b_start), .savestate_start_ack(b_ack), .savestate_start_busy(b_busy),
        .savestate_start_ok(b_ok), .savestate_start_err(b_err),
        .savestate_load(b_load), .savestate_load_ack(bl_ack), .savestate_load_busy(bl_busy),
        .savestate_load_ok(bl_ok), .savestate_load_err(bl_err),
        .ss_quiet(1'b1), .ss_freeze(b_frz), .ss_restore(b_rst), .ss_mem_sel(b_sel), .ss_mem_addr(b_ma),
        .ss_mem_wdata(b_mwd), .ss_mem_we(b_we), .ss_mem_rd(b_rd_m), .ss_mem_rdata(`B.ss_mem_rdata),
        .ss_shift_CLK_48M(b_sh48), .ss_si_CLK_48M(b_si48), .ss_so_CLK_48M(`B.ss_so_CLK_48M),
        .ss_shift_CLK_48M_neg(b_sh48n), .ss_si_CLK_48M_neg(b_si48n), .ss_so_CLK_48M_neg(`B.ss_so_CLK_48M_neg),
        .ss_shift_CLK_96M(b_sh96), .ss_si_CLK_96M(b_si96), .ss_so_CLK_96M(`B.ss_so_CLK_96M),
        .ss_bk_req(b_bkreq), .ss_bk_we(b_bkwe), .ss_bk_chip(b_bkc), .ss_bk_addr(b_bka), .ss_bk_wdata(b_bkwd),
        .ss_bk_rdata(`B.ss_bk_rdata), .ss_bk_ack(`B.ss_bk_ack),
        .ss_go(go), .ss_at_go(b_at_go), .ss_busy());

    // While own is set (both frozen and loaded, before ss_go) the bench drives the save ports itself to compare A and B
    bit own = 0;
    logic t_sh48 = 0, t_sh48n = 0, t_sh96 = 0, t_rd = 0;
    logic [4:0] t_sel = 0;
    logic [15:0] t_ma = 0;
    always @* if (own) begin
        `A.ss_shift_CLK_48M = t_sh48;  `A.ss_si_CLK_48M = `A.ss_so_CLK_48M;
        `A.ss_shift_CLK_48M_neg = t_sh48n;  `A.ss_si_CLK_48M_neg = `A.ss_so_CLK_48M_neg;
        `A.ss_shift_CLK_96M = t_sh96;  `A.ss_si_CLK_96M = `A.ss_so_CLK_96M;
        `B.ss_shift_CLK_48M = t_sh48;  `B.ss_si_CLK_48M = `B.ss_so_CLK_48M;
        `B.ss_shift_CLK_48M_neg = t_sh48n;  `B.ss_si_CLK_48M_neg = `B.ss_so_CLK_48M_neg;
        `B.ss_shift_CLK_96M = t_sh96;  `B.ss_si_CLK_96M = `B.ss_so_CLK_96M;
        `A.ss_mem_sel = t_sel;  `A.ss_mem_addr = t_ma;  `A.ss_mem_rd = t_rd;  `A.ss_mem_we = 0;
        `B.ss_mem_sel = t_sel;  `B.ss_mem_addr = t_ma;  `B.ss_mem_rd = t_rd;  `B.ss_mem_we = 0;
        `A.ss_freeze = 1;  `B.ss_freeze = 1;  `A.ss_restore = 0;  `B.ss_restore = 0;
        `A.ss_bk_req = 0;  `B.ss_bk_req = 0;
    end else begin
        `A.ss_bk_req = a_bkreq;  `A.ss_bk_we = a_bkwe;  `A.ss_bk_chip = a_bkc;  `A.ss_bk_addr = a_bka;  `A.ss_bk_wdata = a_bkwd;
        `B.ss_bk_req = b_bkreq;  `B.ss_bk_we = b_bkwe;  `B.ss_bk_chip = b_bkc;  `B.ss_bk_addr = b_bka;  `B.ss_bk_wdata = b_bkwd;
        `A.ss_freeze = a_frz;  `A.ss_restore = a_rst;  `A.ss_mem_sel = a_sel;  `A.ss_mem_addr = a_ma;
        `A.ss_mem_wdata = a_mwd;  `A.ss_mem_we = a_we;  `A.ss_mem_rd = a_rd_m;
        `A.ss_shift_CLK_48M = a_sh48;  `A.ss_si_CLK_48M = a_si48;  `A.ss_shift_CLK_48M_neg = a_sh48n;
        `A.ss_si_CLK_48M_neg = a_si48n;  `A.ss_shift_CLK_96M = a_sh96;  `A.ss_si_CLK_96M = a_si96;
        `B.ss_freeze = b_frz | b_hold;  `B.ss_restore = b_rst;  `B.ss_mem_sel = b_sel;  `B.ss_mem_addr = b_ma;
        `B.ss_mem_wdata = b_mwd;  `B.ss_mem_we = b_we;  `B.ss_mem_rd = b_rd_m;
        `B.ss_shift_CLK_48M = b_sh48;  `B.ss_si_CLK_48M = b_si48;  `B.ss_shift_CLK_48M_neg = b_sh48n;
        `B.ss_si_CLK_48M_neg = b_si48n;  `B.ss_shift_CLK_96M = b_sh96;  `B.ss_si_CLK_96M = b_si96;
    end
    always @(posedge CLK_96M) if (b_frz) b_hold <= 0;
    // No bridge access while an engine still holds another: on the Pocket a second one would overwrite the first
    always @(posedge CLK_96M) if ((ea.br_new && ea.br_pend && ea.st != ea.S_RUN) || (eb.br_new && eb.br_pend && eb.st != eb.S_RUN))
        $fatal(1, "ssapf: a bridge access came while another was pending (A st %0d, B st %0d bk_req %b)", ea.st, eb.st, eb.ss_bk_req);

    // The MVS backup RAM in each PSRAM model (MAP_BACKUP, mem_map.svh), read as the model reads it
    localparam int BKW = 1 << 15;
    function automatic logic [22:0] bk_key(input int i);
        return {8'hD2, 15'(i)};
    endfunction
    function automatic logic [15:0] bk_a(input int i);
        return `A.mem_c0.mem.exists(bk_key(i)) ? `A.mem_c0.mem[bk_key(i)] : 16'h0;
    endfunction
    function automatic logic [15:0] bk_b(input int i);
        return `B.mem_c0.mem.exists(bk_key(i)) ? `B.mem_c0.mem[bk_key(i)] : 16'h0;
    endfunction

    // ---- The Pocket's bridge: one access per 88 clk_74a clocks (1.18 us); a read's word sampled 4 clocks after ----
    task automatic tick(int n); repeat (n) @(posedge clk74); #1; endtask

    // +apfgap=N spaces the accesses N clk_74a clocks apart instead of 88, for a quicker run
    int gap = 88;
    // A read as the Pocket's bridge makes it (io_bridge_peripheral.v): the word is sampled 4 clk_74a after the address,
    // before the read's bridge_rd pulse, so d is the word the previous read asked for. rd_a(-1) samples with no read,
    // as the access after the last one does
    task automatic rd_a(input int w, output logic [31:0] d);
        if (w >= 0) a_addr = BASE + 32'(w * 4);
        tick(4); d = a_rdata;
        if (w >= 0) begin a_rd = 1; tick(1); a_rd = 0; tick(gap - 5); end
    endtask
    task automatic wr_b(input int w, input logic [31:0] d);
        b_addr = BASE + 32'(w * 4); b_wd = d; b_wr = 1; tick(1); b_wr = 0; tick(gap - 1);
    endtask

    // +apfcheck: with both frozen and loaded, compare A and B flop by flop (each chain shifted round) and word by word
    // (every RAM over the save bus), and report the first differences by chain bit (names in neogeo_pocket_ss.map)
    int mutate = -1;
    task automatic compare_ab();
        int bad = 0;
        own = 1;
        @(posedge CLK_48M); #1;
        t_sh48 = 1;
        for (int i = 0; i < N48; i++) begin
            if (`A.ss_so_CLK_48M !== `B.ss_so_CLK_48M && bad++ < 20) $display("ssapf: CLK_48M chain bit %0d differs", i);
            @(posedge CLK_48M); #1;
        end
        t_sh48 = 0;
        t_sh48n = 1;
        for (int i = 0; i < N48N; i++) begin
            if (`A.ss_so_CLK_48M_neg !== `B.ss_so_CLK_48M_neg && bad++ < 20) $display("ssapf: CLK_48M_neg chain bit %0d differs", i);
            @(negedge CLK_48M); #1;
        end
        t_sh48n = 0;
        @(posedge CLK_96M); #1;
        t_sh96 = 1;
        for (int i = 0; i < N96; i++) begin
            if (`A.ss_so_CLK_96M !== `B.ss_so_CLK_96M && bad++ < 20) $display("ssapf: CLK_96M chain bit %0d differs", i);
            @(posedge CLK_96M); #1;
        end
        t_sh96 = 0;
        @(posedge CLK_48M); #1;
        for (int r = 0; r < NRAM; r++) begin
            t_sel = 5'(r);
            for (int a = 0; a < (1 << RAM_AW[r]); a++) begin
                t_ma = 16'(a); t_rd = 1;
                @(posedge CLK_48M); @(posedge CLK_48M); #1;
                t_rd = 0;
                if (`A.ss_mem_rdata !== `B.ss_mem_rdata && bad++ < 40)
                    $display("ssapf: RAM %0d entry %0d differs: A %h, B %h", r, a, `A.ss_mem_rdata, `B.ss_mem_rdata);
                @(posedge CLK_48M); #1;
            end
        end
        for (int i = 0; i < BKW; i++)
            if (bk_a(i) !== bk_b(i) && bad++ < 60) $display("ssapf: backup word %0d differs: A %h, B %h", i, bk_a(i), bk_b(i));
        own = 0;
        $display("ssapf: A and B compared before the release, %0d differences", bad);
        // A plain load must match; a +apfmutate load must not, or the compare is blind
        if ((mutate < 0) != (bad == 0)) $fatal(1, "ssapf: %0d differences with +apfmutate=%0d", bad, mutate);
    endtask

    real xfer_at = 275.0;
    logic [31:0] blob [];
    bit a_frozen_seen = 0;
    bit xfer_done = 0;                             // tb_top holds test_relock until then
    initial begin
        int words;
        void'($value$plusargs("apfmutate=%d", mutate));
        void'($value$plusargs("xferat=%f", xfer_at));
        void'($value$plusargs("apfgap=%d", gap));
        #(xfer_at * 1e6);
        tick(1);
        words = int'(a_size) / 4;
        blob = new[words];
        // The backup RAM: A's made random at its freeze (below), B's another, so only the load can make them equal
        for (int i = 0; i < BKW; i++) `B.mem_c0.mem[bk_key(i)] = 16'($urandom);
        // Save
        a_start = 1;
        while (!a_ack) tick(1);
        a_start = 0;
        while (!a_ok) begin
            if (a_err) $fatal(1, "save: error");
            tick(1);
        end
        $display("ssapf: A saved at %0.3f ms, %0d words", $realtime / 1e6, words);
        rd_a(0, blob[0]);                              // a word from before the save: dropped, as the Pocket does
        for (int w = 1; w < words - 1; w++) rd_a(w, blob[w - 1]);
        if (blob[0] != 32'h4E47_5353 || blob[2] != a_size || blob[3] != `NEOGEO_POCKET_SS_HASH)
            $fatal(1, "save: header %h %h %h %h", blob[0], blob[1], blob[2], blob[3]);
        // Load into B: every word but A's last two, which are read after (the last read releases A)
        for (int w = 0; w < words - 2; w++) wr_b(w, blob[w] ^ 32'(w == mutate));
        rd_a(words - 1, blob[words - 2]);
        rd_a(-1, blob[words - 1]);
        for (int w = words - 2; w < words; w++) wr_b(w, blob[w] ^ 32'(w == mutate));
        b_load = 1;
        while (!bl_ack) tick(1);
        b_load = 0;
        $display("ssapf: blob read from A and written into B at %0.3f ms", $realtime / 1e6);
        // Both engines at the restore
        while (!(a_at_go && b_at_go)) @(posedge CLK_96M);
        // The chips: the Pocket keeps the ROMs loaded; what the core writes there travels in the blob
        `B.mem_sd.mem = `A.mem_sd.mem;
        begin                                       // all of CRAM0 but the backup RAM, which the load wrote
            logic [15:0] bk [BKW];
            for (int i = 0; i < BKW; i++) bk[i] = bk_b(i);
            `B.mem_c0.mem = `A.mem_c0.mem;
            for (int i = 0; i < BKW; i++) `B.mem_c0.mem[bk_key(i)] = bk[i];
        end
        `B.mem_c1.mem = `A.mem_c1.mem;
        `B.mem_s.mem = `A.mem_s.mem;
        // and the LO ROM, which the loader writes and the blob leaves out (ss_gen.py --rom): B, frozen from power on,
        // never took the loader's writes, where on the Pocket the core that loads a state has loaded the game
        `B.ss.LO.altsyncram_component.mem = `A.ss.LO.altsyncram_component.mem;
        do @(posedge CLK_96M); while (!(`A.ss.SDRAM_MUX_sd_ready && `B.ss.SDRAM_MUX_sd_ready));
        #1 `B.ss.SDRAM_MUX_rfsh_since = `A.ss.SDRAM_MUX_rfsh_since;
        `B.ss.SDRAM_MUX_u_sdram.dram_a = `A.ss.SDRAM_MUX_u_sdram.dram_a;
        `B.ss.SDRAM_MUX_u_sdram.dram_ba = `A.ss.SDRAM_MUX_u_sdram.dram_ba;
        `B.ss.SDRAM_MUX_u_sdram.dout = `A.ss.SDRAM_MUX_u_sdram.dout;
        `B.ss.SDRAM_MUX_u_cram0.cram_a = `A.ss.SDRAM_MUX_u_cram0.cram_a;
        `B.ss.SDRAM_MUX_u_cram0.dq_out = `A.ss.SDRAM_MUX_u_cram0.dq_out;
        `B.ss.SDRAM_MUX_u_cram0.dq_in = `A.ss.SDRAM_MUX_u_cram0.dq_in;
        `B.ss.SDRAM_MUX_u_cram1.cram_a = `A.ss.SDRAM_MUX_u_cram1.cram_a;
        `B.ss.SDRAM_MUX_u_cram1.dq_out = `A.ss.SDRAM_MUX_u_cram1.dq_out;
        `B.ss.SDRAM_MUX_u_cram1.dq_in = `A.ss.SDRAM_MUX_u_cram1.dq_in;
        if ($test$plusargs("apfcheck")) compare_ab();
        @(posedge CLK_96M); #1 go = 1;
        while (a_frz) @(posedge CLK_96M);
        #1 `B.cmp_peer = 1;
        if (b_frz) $fatal(1, "A and B were not released together");
        $display("ssapf: A and B released at %0.3f ms", $realtime / 1e6);
        tick(10);
        if (!bl_ok || bl_err) $fatal(1, "load: not answered done (ok %0d, error %0d)", bl_ok, bl_err);
        xfer_done = 1;
    end

    // +endms=N ends the run cleanly at N ms of simulated time: a compiler profile is written only on a clean exit
    initial begin
        real end_at;
        if ($value$plusargs("endms=%f", end_at)) begin
            #(end_at * 1e6);
            $finish;
        end
    end

    // +apfwd: the watchdog counter of A and B whenever it changes while frozen (debug)
    always @(posedge CLK_96M) if ($test$plusargs("apfwd")) begin
        static logic [3:0] a_q = 0, b_q = 0;
        automatic logic [3:0] a_n = {`A.ss.B1_WD_WDCNT_3, `A.ss.B1_WD_WDCNT_2_0};
        automatic logic [3:0] b_n = {`B.ss.B1_WD_WDCNT_3, `B.ss.B1_WD_WDCNT_2_0};
        if (a_n != a_q && $realtime > 274e6)
            $display("ssapf %0.4f us: A WDCNT %h -> %h freeze %b shift %b restore %b st %0d WDRESET %b", $realtime / 1e3,
                     a_q, a_n, `A.ss_freeze, `A.ss_shift_CLK_48M, `A.ss_restore, ea.st, `A.ss.B1_WD_WDRESET);
        if (b_n != b_q && `B.ss_freeze && !`B.ss_shift_CLK_48M && !b_hold)
            $display("ssapf %0.4f us: B WDCNT %h -> %h frozen, restore %b", $realtime / 1e3, b_q, b_n, `B.ss_restore);
        a_q = a_n; b_q = b_n;
    end

    // The idle terms of A and B, each CLK_96M edge from ss_go to a few clocks past the release (a load that differs
    // shows here first)
    function automatic string idle_terms(input bit b);
        if (!b) return $sformatf("ASn %b m1 %b%b a %b%b b %b%b fx %b%b run %b c0 %b c1 %b rd %b wr %b rdy %b crs %b crun %b pend %b%b%b frz %b",
            `A.ss.M68KCPU_FX68K_ASn, `A.ss.SDRAM_MUX_m1_req, `A.ss.SDRAM_MUX_m1_ack, `A.ss.ADPCMA_READ_REQ,
            `A.ss.SDRAM_MUX_adpcma_ack, `A.ss.ADPCMB_READ_REQ, `A.ss.SDRAM_MUX_adpcmb_ack, `A.ss.SDRAM_MUX_fx_req,
            `A.ss.SDRAM_MUX_fx_ack, `A.ss.SDRAM_MUX_fx_run, `A.ss.SDRAM_MUX_c0_req, `A.ss.SDRAM_MUX_c1_req,
            `A.ss.SDRAM_MUX_sd_rd, `A.ss.SDRAM_MUX_sd_wr, `A.ss.SDRAM_MUX_sd_ready, `A.ss.SDRAM_MUX_cr_shift,
            `A.ss.SDRAM_MUX_crom_run, `A.ss.SDRAM_MUX_m68k_pend, `A.ss.SDRAM_MUX_crom_pend, `A.ss.SDRAM_MUX_fix_pend, a_frz);
        return $sformatf("ASn %b m1 %b%b a %b%b b %b%b fx %b%b run %b c0 %b c1 %b rd %b wr %b rdy %b crs %b crun %b pend %b%b%b frz %b",
            `B.ss.M68KCPU_FX68K_ASn, `B.ss.SDRAM_MUX_m1_req, `B.ss.SDRAM_MUX_m1_ack, `B.ss.ADPCMA_READ_REQ,
            `B.ss.SDRAM_MUX_adpcma_ack, `B.ss.ADPCMB_READ_REQ, `B.ss.SDRAM_MUX_adpcmb_ack, `B.ss.SDRAM_MUX_fx_req,
            `B.ss.SDRAM_MUX_fx_ack, `B.ss.SDRAM_MUX_fx_run, `B.ss.SDRAM_MUX_c0_req, `B.ss.SDRAM_MUX_c1_req,
            `B.ss.SDRAM_MUX_sd_rd, `B.ss.SDRAM_MUX_sd_wr, `B.ss.SDRAM_MUX_sd_ready, `B.ss.SDRAM_MUX_cr_shift,
            `B.ss.SDRAM_MUX_crom_run, `B.ss.SDRAM_MUX_m68k_pend, `B.ss.SDRAM_MUX_crom_pend, `B.ss.SDRAM_MUX_fix_pend, b_frz);
    endfunction
    initial begin
        wait (go);
        repeat (14) begin
            @(posedge CLK_96M); #2;
            $display("ssapf %0.4f us A: %s", $realtime / 1e3, idle_terms(0));
            $display("ssapf %0.4f us B: %s", $realtime / 1e3, idle_terms(1));
        end
    end

    // A is compared with the source until its engine freezes it (the compare on that edge sees A before the freeze)
    always @(a_frz) if (a_frz && !a_frozen_seen) begin
        a_frozen_seen = 1;
        for (int i = 0; i < BKW; i++) `A.mem_c0.mem[bk_key(i)] = 16'($urandom);
        `A.cmp_source = 0;
        $display("ssapf: A frozen at %0.3f ms", $realtime / 1e6);
    end
endmodule

bind neogeo_pocket neogeo_pocket_shadow #(.ROLE(0)) shadow(.*);
bind neogeo_pocket neogeo_pocket_shadow #(.ROLE(1)) shadowB(.*);
