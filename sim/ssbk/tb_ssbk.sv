// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// The save state engine (rtl/ss/ss_engine.sv) on its own, in seconds where sim/ssapf takes hours: two engines A and B,
// each on a toy design (three short chains, three RAMs on the save bus) and on three bulk regions: the MVS backup RAM on
// CRAM0's controller with a PSRAM model, at its place in mem_map.svh, and two small ones on other chips, answered after
// a random wait. A's state is random, B's another; a save on A read as the Pocket's bridge
// does, written into B with a load. B's chains, RAMs and backup RAM must then equal A's. Before that:
//   a blob with layout 1 (from before the backup RAM) must be refused, with no RAM written;
//   +bkmutate=K flips bit 0 of blob word K on its way into B, and B must then differ.
`timescale 1ns/1ps
module tb_ssbk;
    localparam int N48 = 40, N48N = 7, N96 = 33, NRAM = 3, BK_AW = 15, NBK = 3, TOY = 256;
    localparam int BK_LW   [NBK] = '{BK_AW, 8, 8};
    localparam int BK_CHIP [NBK] = '{0, 2, 3};
    localparam int BK_BASE [NBK] = '{'hD20000 >> 1, 'h1000, 'h200};
    localparam int RAM_AW [NRAM] = '{4, 3, 3};
    localparam int RAM_DW [NRAM] = '{8, 16, 32};     // 32: the CD audio buffer's width
    localparam int MDW = 32;
    localparam logic [31:0] BASE = 32'h9000_0000, TAG = 32'h1234_5678;
    localparam logic [7:0]  BK_HI = 8'hD2;          // MAP_BACKUP[23:16]

    // Clocks: CLK_48M's rising edges on CLK_96M's, clk_74a apart
    logic CLK_96M = 0, CLK_48M = 0, clk74 = 0;
    // Both from one process, with no delta between their edges, as from one VCO (sim/top/pll_pocket_model.sv)
    initial forever begin
        #5.2;
        CLK_96M = ~CLK_96M;
        if (CLK_96M) CLK_48M = ~CLK_48M;
    end
    always #6.734 clk74 = ~clk74;
    task automatic tick(input int n); repeat (n) @(posedge clk74); endtask

    logic [31:0] addr [2], wd [2];
    logic        rd [2], wr [2], start [2], load [2];
    wire  [31:0] rdata [2], size [2];
    wire         s_ack [2], s_ok [2], s_err [2], l_ack [2], l_ok [2], l_err [2];

    // A toy design per side: chains that move when shifted and hold otherwise, RAMs on the save bus
    logic [N48-1:0]  c48 [2];
    logic [N48N-1:0] c48n [2];
    logic [N96-1:0]  c96 [2];
    logic [7:0]      r0 [2][16];
    logic [15:0]     r1 [2][8];
    logic [31:0]     r2 [2][8];
    logic [15:0]     toy [2][2][TOY];           // side, region 1 or 2

    for (genvar k = 0; k < 2; k++) begin : side
        wire frz, rst, sh48, si48, sh48n, si48n, sh96, si96, mwe, mrd, bk_req, bk_we, bk_ack;
        wire [4:0]  sel;
        wire [15:0] ma, bk_wdata, bk_rdata;
        wire [MDW-1:0] mwd;
        wire [24:0] bk_addr;
        wire  [1:0] bk_chip;
        wire [15:0] c0_rdata;
        wire        c0_ack;
        logic        t_ack = 0;
        logic [15:0] t_rdata = 0;
        int          t_wait = 0;
        wire         t_reg = bk_chip == 3;
        wire  [24:0] t_off = bk_addr - 25'(BK_BASE[t_reg ? 2 : 1]);
        assign bk_ack   = bk_chip == 0 ? c0_ack : t_ack;
        assign bk_rdata = bk_chip == 0 ? c0_rdata : t_rdata;
        always @(posedge CLK_96M) begin
            t_ack <= 0;
            if (bk_req && bk_chip != 0 && !t_ack) begin
                if (t_wait == 0) t_wait <= 1 + $urandom % 40;
                else if (t_wait == 1) begin
                    if (bk_chip == 1 || t_off >= TOY) $fatal(1, "side %0d: chip %0d word %h", k, bk_chip, bk_addr);
                    if (bk_we) toy[k][t_reg][t_off[7:0]] <= bk_wdata;
                    t_rdata <= toy[k][t_reg][t_off[7:0]];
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

        ss_engine #(.BASE(BASE), .N48(N48), .N48N(N48N), .N96(N96), .NRAM(NRAM), .RAM_AW(RAM_AW), .RAM_DW(RAM_DW),
                    .TAG(TAG), .MDW(MDW), .NBK(NBK), .BK_LW(BK_LW), .BK_CHIP(BK_CHIP), .BK_BASE(BK_BASE),
                    .IDLE(1 << 14)) eng (
            .clk_74a(clk74), .CLK_96M(CLK_96M), .CLK_48M(CLK_48M),
            .bridge_addr(addr[k]), .bridge_rd(rd[k]), .bridge_wr(wr[k]), .bridge_wr_data(wd[k]),
            .bridge_rd_data(rdata[k]),
            .savestate_addr(), .savestate_size(size[k]), .savestate_maxloadsize(),
            .savestate_start(start[k]), .savestate_start_ack(s_ack[k]), .savestate_start_busy(),
            .savestate_start_ok(s_ok[k]), .savestate_start_err(s_err[k]),
            .savestate_load(load[k]), .savestate_load_ack(l_ack[k]), .savestate_load_busy(),
            .savestate_load_ok(l_ok[k]), .savestate_load_err(l_err[k]),
            .ss_quiet(1'b1), .ss_freeze(frz), .ss_restore(rst), .ss_mem_sel(sel), .ss_mem_addr(ma), .ss_mem_wdata(mwd),
            .ss_mem_we(mwe), .ss_mem_rd(mrd), .ss_mem_rdata(mrdata),
            .ss_shift_CLK_48M(sh48), .ss_si_CLK_48M(si48), .ss_so_CLK_48M(c48[k][0]),
            .ss_shift_CLK_48M_neg(sh48n), .ss_si_CLK_48M_neg(si48n), .ss_so_CLK_48M_neg(c48n[k][0]),
            .ss_shift_CLK_96M(sh96), .ss_si_CLK_96M(si96), .ss_so_CLK_96M(c96[k][0]),
            .ss_bk_req(bk_req), .ss_bk_we(bk_we), .ss_bk_chip(bk_chip), .ss_bk_addr(bk_addr), .ss_bk_wdata(bk_wdata),
            .ss_bk_rdata(bk_rdata), .ss_bk_ack(bk_ack),
            .ss_go(1'b1), .ss_at_go(), .ss_busy());

        wire [21:16] ca;
        wire [15:0]  cdq;
        wire         cclk, cadv, ccre, cce0, cce1, coe, cwe, cub, clb;
        cram_ctrl #(.RD_WAIT(8), .WR_WAIT(7)) ctrl (
            .clk(CLK_96M), .rst(1'b0),
            .cram_a(ca), .cram_dq(cdq), .cram_wait(1'b0), .cram_clk(cclk), .cram_adv_n(cadv), .cram_cre(ccre),
            .cram_ce0_n(cce0), .cram_ce1_n(cce1), .cram_oe_n(coe), .cram_we_n(cwe), .cram_ub_n(cub), .cram_lb_n(clb),
            .req(bk_req && bk_chip == 0), .we(bk_we), .addr(bk_addr[22:0]), .wdata(bk_wdata), .be(2'b11),
            .rdata(c0_rdata), .ack(c0_ack));
        psram_model #(.QUIET(1)) mem (
            .a(ca), .dq(cdq), .clk(cclk), .cre(ccre), .adv_n(cadv), .ce0_n(cce0), .ce1_n(cce1), .oe_n(coe),
            .we_n(cwe), .ub_n(cub), .lb_n(clb), .fpga_dq_oe(ctrl.dq_oe));
        // No bridge access while the engine still holds another: on the Pocket a second one would overwrite the first
        always @(posedge CLK_96M) if (eng.br_new && eng.br_pend && eng.st != eng.S_RUN)
            $fatal(1, "side %0d: a bridge access came while another was pending", k);
    end

    function automatic logic [22:0] bk_key(input int i);
        return {BK_HI, 15'(i)};
    endfunction

    int gap = 88;
    // As the Pocket's bridge: the word is sampled 4 clk_74a after the address, before the read's pulse, so d is the
    // previous read's word; w < 0 samples with no read
    task automatic rd_w(input int k, input int w, output logic [31:0] d);
        if (w >= 0) addr[k] = BASE + 32'(w * 4);
        tick(4); d = rdata[k];
        if (w >= 0) begin rd[k] = 1; tick(1); rd[k] = 0; tick(gap - 5); end
    endtask
    task automatic wr_w(input int k, input int w, input logic [31:0] d);
        addr[k] = BASE + 32'(w * 4); wd[k] = d; wr[k] = 1; tick(1); wr[k] = 0; tick(gap - 1);
    endtask

    task automatic randomize_side(input int k);
        for (int i = 0; i < N48; i++) c48[k][i] = 1'($urandom);
        for (int i = 0; i < N48N; i++) c48n[k][i] = 1'($urandom);
        for (int i = 0; i < N96; i++) c96[k][i] = 1'($urandom);
        for (int i = 0; i < 16; i++) r0[k][i] = 8'($urandom);
        for (int i = 0; i < 8; i++) r1[k][i] = 16'($urandom);
        for (int i = 0; i < 8; i++) r2[k][i] = $urandom;
        for (int i = 0; i < (1 << BK_AW); i++)
            if (k == 0) side[0].mem.mem[bk_key(i)] = 16'($urandom);
            else        side[1].mem.mem[bk_key(i)] = 16'($urandom);
        for (int i = 0; i < TOY; i++) begin
            toy[k][0][i] = 16'($urandom);
            toy[k][1][i] = 16'($urandom);
        end
    endtask

    function automatic int differences();
        int bad = 0;
        if (c48[0] !== c48[1]) begin bad++; $display("ssbk: CLK_48M chain differs"); end
        if (c48n[0] !== c48n[1]) begin bad++; $display("ssbk: CLK_48M_neg chain differs"); end
        if (c96[0] !== c96[1]) begin bad++; $display("ssbk: CLK_96M chain differs"); end
        for (int i = 0; i < 16; i++) if (r0[0][i] !== r0[1][i]) begin bad++; $display("ssbk: RAM 0 entry %0d differs", i); end
        for (int i = 0; i < 8; i++) if (r1[0][i] !== r1[1][i]) begin bad++; $display("ssbk: RAM 1 entry %0d differs", i); end
        for (int i = 0; i < 8; i++) if (r2[0][i] !== r2[1][i]) begin bad++; $display("ssbk: RAM 2 entry %0d differs: A %h B %h", i, r2[0][i], r2[1][i]); end
        for (int i = 0; i < (1 << BK_AW); i++)
            if (side[0].mem.mem[bk_key(i)] !== side[1].mem.mem[bk_key(i)] && bad++ < 20)
                $display("ssbk: backup word %0d differs: A %h B %h", i, side[0].mem.mem[bk_key(i)],
                         side[1].mem.mem[bk_key(i)]);
        for (int r = 0; r < 2; r++) for (int i = 0; i < TOY; i++)
            if (toy[0][r][i] !== toy[1][r][i] && bad++ < 20) $display("ssbk: bulk region %0d word %0d differs", r + 1, i);
        return bad;
    endfunction

    logic [N48-1:0]  was48;
    logic [N48N-1:0] was48n;
    logic [N96-1:0]  was96;
    logic [31:0] blob [];
    int words, mutate = -1, bad;
    logic [15:0] bk_before;
    logic [7:0]  r_before;
    initial begin
        void'($value$plusargs("bkmutate=%d", mutate));
        for (int k = 0; k < 2; k++) begin
            addr[k] = 0; wd[k] = 0; rd[k] = 0; wr[k] = 0; start[k] = 0; load[k] = 0;
        end
        randomize_side(0);
        randomize_side(1);
        tick(20);
        words = int'(size[0]) / 4;
        blob = new[words];
        $display("ssbk: %0d words", words);

        // Save A
        was48 = c48[0]; was48n = c48n[0]; was96 = c96[0];
        start[0] = 1;
        while (!s_ack[0]) tick(1);
        start[0] = 0;
        while (!s_ok[0]) begin
            if (s_err[0]) $fatal(1, "save: error");
            tick(1);
        end
        rd_w(0, 0, blob[0]);                        // a word from before the save: dropped, as the Pocket does
        for (int w = 1; w < words; w++) rd_w(0, w, blob[w - 1]);
        rd_w(0, -1, blob[words - 1]);
        if (blob[0] != 32'h4E47_5353 || blob[1] != 2 || blob[2] != size[0] || blob[3] != TAG)
            $fatal(1, "save: header %h %h %h %h", blob[0], blob[1], blob[2], blob[3]);

        // A's chains went round into the blob, bit 0 first, and are back as they were: a shift an edge early or late
        // would rotate both A and B alike, which the comparison of the two below does not see
        for (int i = 0; i < N48; i++)
            if (blob[8 + i / 32][i % 32] !== was48[i]) $fatal(1, "save: CLK_48M chain bit %0d is not in place", i);
        if (c48[0] !== was48 || c48n[0] !== was48n || c96[0] !== was96) $fatal(1, "save: A's chains changed");

        // A layout 1 blob (otherwise A's, with every word past the header changed) is refused and writes nothing
        bk_before = side[1].mem.mem[bk_key(5)];
        r_before = r0[1][3];
        for (int w = 0; w < words; w++) wr_w(1, w, w == 1 ? 32'd1 : blob[w] ^ 32'(w >= 8));
        load[1] = 1;
        while (!l_ack[1]) tick(1);
        load[1] = 0;
        tick(4);                                    // the last load's answer is cleared when the command crosses
        while (!(l_ok[1] || l_err[1])) tick(1);
        if (!l_err[1]) $fatal(1, "a layout 1 blob was taken");
        if (side[1].mem.mem[bk_key(5)] !== bk_before || r0[1][3] !== r_before) $fatal(1, "a refused blob wrote a RAM");
        $display("ssbk: layout 1 refused, nothing written");
        tick(100);

        // Load A's blob into B
        for (int w = 0; w < words; w++) wr_w(1, w, blob[w] ^ 32'(w == mutate));
        load[1] = 1;
        while (!l_ack[1]) tick(1);
        load[1] = 0;
        tick(4);                                    // the last load's answer is cleared when the command crosses
        while (!(l_ok[1] || l_err[1])) tick(1);
        if (l_err[1]) $fatal(1, "load: error");
        tick(100);
        bad = differences();
        $display("ssbk: A and B after the load, %0d differences", bad);
        if ((mutate < 0) != (bad == 0)) $fatal(1, "ssbk: %0d differences with +bkmutate=%0d", bad, mutate);
        $display("PASS ssbk");
        $finish;
    end
endmodule
