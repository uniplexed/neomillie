// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// The save state engine's SDRAM and SRAM accesses through the CD core's mux and SRAM port as the save state NETLIST has
// them (kbulk.sv, gen.sh), where sim/mem has the source, never frozen, and sim/ssbk a stand-in for both chips.
// Frozen, as the engine does it: the chains go round into a copy, then words are written and read back on both chips.
// Released, the console's fix fetch reads one of them. Frozen again, the first copy of the chains is loaded after the
// accesses and a fetch have moved on: released, nothing may touch a chip on its own, the fetch must still work, and
// every word must be where it was left.
`timescale 1ns/1ps
`include "kbulk_ss.svh"
module tb_ssbulk;
    localparam int N48 = `KBULK_SS_BITS_CLK_48M, N96 = `KBULK_SS_BITS_CLK_96M, WORDS = 24;

    // Both clocks from one process, as sim/top/pll_pocket_model.sv
    logic CLK_96M = 0, CLK_48M = 0;
    initial forever begin
        #5.172;
        CLK_96M = ~CLK_96M;
        if (CLK_96M) CLK_48M = ~CLK_48M;
    end

    logic        mem_init = 1, nRESET = 0, PCK2 = 0;
    logic [15:0] S_LATCH = 0;
    wire  [15:0] SROM_DATA;
    wire         ss_idle;
    logic        req = 0, we = 0;
    logic  [1:0] chip = 0;
    logic [24:0] addr = 0;
    logic [15:0] wd = 0;
    wire  [15:0] rd;
    wire         ack;
    logic        frz = 0, sh48 = 0, sh96 = 0, load = 0, li48 = 0, li96 = 0;
    wire         so48, so96;

    wire [15:0] dram_dq, sram_dq;
    wire [12:0] dram_a;
    wire  [1:0] dram_dqm, dram_ba;
    wire        dram_we_n, dram_ras_n, dram_cas_n, dram_cke, dram_clk;
    wire [16:0] sram_a;
    wire        sram_oe_n, sram_we_n, sram_ub_n, sram_lb_n;

    kbulk_ss dut (
        .CLK_96M(CLK_96M), .CLK_48M(CLK_48M), .MEM_INIT(mem_init), .nRESET(nRESET), .PCK2(PCK2), .S_LATCH(S_LATCH),
        .SROM_DATA(SROM_DATA), .ss_idle(ss_idle), .ss_bk_req(req), .ss_bk_we(we), .ss_bk_chip(chip), .ss_bk_addr(addr),
        .ss_bk_wdata(wd), .ss_bk_rdata(rd), .ss_bk_ack(ack),
        .dram_dq(dram_dq), .dram_a(dram_a), .dram_dqm(dram_dqm), .dram_ba(dram_ba), .dram_we_n(dram_we_n),
        .dram_ras_n(dram_ras_n), .dram_cas_n(dram_cas_n), .dram_cke(dram_cke), .dram_clk(dram_clk),
        .sram_a(sram_a), .sram_dq(sram_dq), .sram_oe_n(sram_oe_n), .sram_we_n(sram_we_n), .sram_ub_n(sram_ub_n),
        .sram_lb_n(sram_lb_n),
        .ss_freeze(frz), .ss_restore(1'b0),
        .ss_shift_CLK_48M(sh48), .ss_si_CLK_48M(load ? li48 : so48), .ss_so_CLK_48M(so48),
        .ss_shift_CLK_96M(sh96), .ss_si_CLK_96M(load ? li96 : so96), .ss_so_CLK_96M(so96));

    sdram_model #(.CLK_NS(10.344)) mem_sd (
        .dram_clk(dram_clk), .dram_cke(dram_cke), .dram_ras_n(dram_ras_n), .dram_cas_n(dram_cas_n),
        .dram_we_n(dram_we_n), .dram_a(dram_a), .dram_ba(dram_ba), .dram_dqm(dram_dqm), .dram_dq(dram_dq));
    sram_model mem_s (
        .a(sram_a), .dq(sram_dq), .oe_n(sram_oe_n), .we_n(sram_we_n), .ub_n(sram_ub_n), .lb_n(sram_lb_n),
        .fpga_dq_oe({2{dut.SRAM_PORT_dq_oe_1}}), .cut_write_ok(1'b0));

    int sram_writes = 0;
    always @(negedge sram_we_n) sram_writes++;

    initial begin
        #5_000_000;
        $fatal(1, "timeout");
    end

    task automatic edges48(input int n); repeat (n) @(posedge CLK_48M); #1; endtask

    // As the engine: frozen on a CLK_48M edge, from a quiet clock; released the same way
    task automatic freeze();
        edges48(1);
        while (!ss_idle) edges48(1);
        @(posedge CLK_48M) frz <= 1;
        edges48(4);
    endtask
    task automatic release_it();
        @(posedge CLK_48M) frz <= 0;
        edges48(40);
    endtask

    logic [N48-1:0] copy48;
    logic [N96-1:0] copy96;
    // A save (to_load 0) sends the chains round into the copy; a load shifts the copy in
    task automatic chains(input bit to_load);
        load = to_load;
        edges48(1);
        for (int i = 0; i < N48; i++) begin
            if (to_load) li48 = copy48[i]; else copy48[i] = so48;
            sh48 = 1;
            edges48(1);
        end
        sh48 = 0;
        @(posedge CLK_96M); #1;
        for (int i = 0; i < N96; i++) begin
            if (to_load) li96 = copy96[i]; else copy96[i] = so96;
            sh96 = 1;
            @(posedge CLK_96M); #1;
        end
        sh96 = 0;
        load = 0;
        edges48(4);
    endtask

    task automatic bulk(input logic [1:0] c, input bit w, input logic [24:0] a, input logic [15:0] d,
                        output logic [15:0] q);
        int n = 0;
        @(posedge CLK_96M); #1;
        chip = c; we = w; addr = a; wd = d; req = 1;
        do begin
            @(posedge CLK_96M);
            if (++n > 2000) $fatal(1, "no answer from chip %0d, a %s while frozen", c, w ? "write" : "read");
        end while (!ack);
        q = rd;
        #1 req = 0;
        repeat (2) @(posedge CLK_96M);
    endtask

    // The word the fix fetch reads for S_LATCH l (pocket_mem_mux.sv's fix_tile)
    function automatic logic [16:0] tile_of(input logic [15:0] l);
        return {1'b0, l[15:4], l[2:0], ~l[3]};
    endfunction
    function automatic logic [24:0] word_of(input logic [1:0] c, input int i);
        return c == 3 ? 25'(tile_of(16'h1230 + 16'(i))) : 25'h4_0000 + 25'(i * 3);
    endfunction

    logic [15:0] want [4][WORDS];

    task automatic fill_and_read();
        logic [15:0] q;
        for (int c = 3; c >= 2; c--) begin
            for (int i = 0; i < WORDS; i++) begin
                want[c][i] = 16'($urandom);
                bulk(2'(c), 1, word_of(2'(c), i), want[c][i], q);
            end
            read_back(2'(c));
        end
    endtask
    task automatic read_back(input logic [1:0] c);
        logic [15:0] q;
        for (int i = 0; i < WORDS; i++) begin
            bulk(c, 0, word_of(c, i), 16'd0, q);
            if (q !== want[c][i]) $fatal(1, "chip %0d word %0d: read %h, wrote %h", c, i, q, want[c][i]);
        end
    endtask

    task automatic fetch(input int i);
        @(posedge CLK_96M); #1;
        S_LATCH = 16'h1230 + 16'(i);
        PCK2 = 1;
        repeat (6) @(posedge CLK_96M);
        #1 PCK2 = 0;
        repeat (40) @(posedge CLK_96M);
        if (SROM_DATA !== want[3][i]) $fatal(1, "fix fetch %0d: %h, in the SRAM %h", i, SROM_DATA, want[3][i]);
    endtask

    initial begin
        int writes;
        repeat (100) @(posedge CLK_96M);
        mem_init = 0;
        #150_000;
        nRESET = 1;
        edges48(100);

        freeze();
        chains(0);
        fill_and_read();
        release_it();
        fetch(5);
        $display("ssbulk: both chips written and read while frozen, the fetch reads it after");

        // The state from before that fetch, loaded after an odd number of the engine's SRAM accesses
        freeze();
        begin
            logic [15:0] q;
            bulk(3, 0, word_of(3, 0), 16'd0, q);
        end
        chains(1);
        writes = sram_writes;
        release_it();
        edges48(200);
        if (sram_writes != writes) $fatal(1, "released: the SRAM was written with nothing asked for");
        fetch(7);
        fetch(8);
        freeze();
        read_back(3);
        read_back(2);
        release_it();
        fetch(9);
        if (mem_s.error_count != 0) $fatal(1, "%0d SRAM timing errors", mem_s.error_count);
        $display("PASS ssbulk");
        $finish;
    end
endmodule
