// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// tools/ss_gen.py --keep-mem: a 2K x 24 memory with a registered read port stays a RAM and joins the save bus. R, the
// source, runs on its own time; A, the generated netlist, is frozen four times at random moments, and each time its chain
// and every word of the memory are read out, both are filled with random data, then written back, and the restore clock
// rebuilds the read register. A must equal R at every time of its own. +mutate=W writes word W back wrong: the bench must
// then fail.
`timescale 1ns/1ps
`include "kmem_ss.svh"
module tb_sskeep;
    localparam int TRANSFERS = 4;
    localparam int N = `KMEM_SS_BITS;

    logic clk = 0;
    always #5 clk = ~clk;

    function automatic logic [31:0] hash(input longint x);
        logic [63:0] h = x * 64'h9E37_79B9_7F4A_7C15;
        return h[63:32] ^ h[31:0];
    endfunction

    typedef struct packed { logic [23:0] q; logic tog; } outs_t;
    outs_t  o [2];
    longint lt [2];
    logic   frz = 0, sft = 0, si = 0, rsr = 0, mwe = 0, mrd = 0;
    logic   [10:0] maddr = 0;
    logic   [23:0] mwdata = 0;
    wire    [23:0] mrdata;
    wire    so;

    for (genvar k = 0; k < 2; k++) begin : cpu
        wire [31:0] h = hash(lt[k]), g = hash(lt[k] + 64'h1234_5678);
        if (k == 0) begin : g0
            kmem dut(.clk(clk), .ra(h[10:0]), .wa(h[21:11]), .wd(g[23:0]), .we(h[31]), .q(o[k].q), .tog(o[k].tog));
        end else begin : g1
            kmem_ss dut(.clk(clk), .ra(h[10:0]), .wa(h[21:11]), .wd(g[23:0]), .we(h[31]), .q(o[k].q), .tog(o[k].tog),
                        .ss_freeze(frz), .ss_restore(rsr), .ss_mem_sel(1'b0), .ss_mem_addr(maddr),
                        .ss_mem_wdata(mwdata), .ss_mem_we(mwe), .ss_mem_rd(mrd), .ss_mem_rdata(mrdata),
                        .ss_shift(sft), .ss_si(si), .ss_so(so));
        end
        always @(posedge clk) if (k == 0 || !frz) lt[k] <= lt[k] + 1;
    end

    int errors = 0, checks = 0;
    outs_t rec [$];
    always @(posedge clk) begin
        rec.push_back(o[0]);
        if (!frz) begin
            checks++;
            if (o[1] !== rec[lt[1]]) begin
                errors++;
                if (errors < 10) $display("time %0d: netlist %h differs from source %h", lt[1], o[1], rec[lt[1]]);
            end
        end
    end

    task automatic step; @(posedge clk); #1; endtask
    int mutate = -1;
    logic [23:0] words [2048];
    logic chain [N];
    initial begin
        void'($value$plusargs("mutate=%d", mutate));
        lt[0] = 0; lt[1] = 0;
        for (int t = 0; t < TRANSFERS; t++) begin
            repeat ($urandom_range(20_000, 5_000)) step;
            frz = 1;
            step;
            if ($test$plusargs("dbg")) $display("freeze at time %0d: q %h shadow %h ra %h", lt[1], o[1].q, cpu[1].g1.dut.ss_shadow_cache_r0_9_0, cpu[1].h[10:0]);
            sft = 1;                                  // the chain out, random in
            for (int i = 0; i < N; i++) begin chain[i] = so; si = 1'($urandom); step; end
            sft = 0;
            for (int a = 0; a < 2048; a++) begin      // the memory out, random in; two clocks a word
                maddr = 11'(a); mrd = 1; step; step; mrd = 0; words[a] = mrdata;
                mwdata = 24'($urandom); mwe = 1; step; mwe = 0;
            end
            for (int a = 0; a < 2048; a++) begin      // back
                maddr = 11'(a); mwdata = words[a] ^ (a == mutate ? 24'h1 : 24'h0); mwe = 1; step; mwe = 0;
            end
            sft = 1;
            for (int i = 0; i < N; i++) begin si = chain[i]; step; end
            sft = 0;
            rsr = 1; step; rsr = 0;
            repeat ($urandom_range(3, 1)) step;   // frozen clocks after the restore change nothing
            if ($test$plusargs("dbg")) $display("restored at time %0d: q %h, R had %h then %h", lt[1], o[1].q, rec[lt[1]-1], rec[lt[1]]);
            frz = 0;
        end
        repeat (20_000) step;
        if (checks < 40_000) errors++;
        $display("%0d transfers of %0d chain bits and 2048 words, %0d clocks compared, %0d errors", TRANSFERS, N, checks,
                 errors);
        if (errors) $fatal(1, "FAIL");
        $finish;
    end
endmodule
