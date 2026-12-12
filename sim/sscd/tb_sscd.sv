// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// The CD core's save state as synth/neogeocd builds the core: core_top with the save state netlist, rtl/ss/ss_engine.sv
// and the compressor shim rtl/cd/cd_ss_mlz.sv. No ROM is loaded, so the console stays in reset. The chips' models are
// filled with a pattern first and a save is started as core_bridge_cmd starts it. Checked: the ok comes after the whole
// compression (a busy of over 1 s of simulated time); the Pocket's header (layout 4, a blob smaller than the raw size);
// words of every bulk region, as the shim takes them from the engine, hold their chip's pattern; every word is taken
// only once the engine has delivered it; the console is released after the blob's last word. The Pocket's reads are
// made as its bridge makes them (each sampled 4 clk_74a after its address, the previous read's word).
// The save is about 2.3 s of simulated time. SIM_ARGS=+roundtrip also reads the whole blob, changes a word of each
// chip, loads the blob back and compares. +pausems=N stops the Pocket's reads for N ms, as an SD card write can.
`timescale 1ns/1ps
module tb_sscd;
    logic clk74 = 0;
    always #6.734 clk74 = ~clk74;

    logic [31:0] bridge_addr = 0, bridge_wr_data = 0;
    logic        bridge_rd = 0, bridge_wr = 0;
    wire  [31:0] bridge_rd_data;

    wire [21:16] c0_a, c1_a;
    wire [15:0] c0_dq, c1_dq, s_dq, dram_dq;
    wire        c0_clk, c0_adv, c0_cre, c0_ce0, c0_ce1, c0_oe, c0_we, c0_ub, c0_lb;
    wire        c1_clk, c1_adv, c1_cre, c1_ce0, c1_ce1, c1_oe, c1_we, c1_ub, c1_lb;
    wire [12:0] dram_a;
    wire  [1:0] dram_dqm, dram_ba;
    wire        dram_we_n, dram_ras_n, dram_cas_n, dram_cke, dram_clk;
    wire [16:0] s_a;
    wire        s_oe, s_we, s_ub, s_lb;

    core_top #(.RESET_HOLD_CLKS(1000)) dut (
        .clk_74a(clk74), .clk_74b(clk74),
        .cram0_a(c0_a), .cram0_dq(c0_dq), .cram0_wait(1'b0), .cram0_clk(c0_clk), .cram0_adv_n(c0_adv),
        .cram0_cre(c0_cre), .cram0_ce0_n(c0_ce0), .cram0_ce1_n(c0_ce1), .cram0_oe_n(c0_oe), .cram0_we_n(c0_we),
        .cram0_ub_n(c0_ub), .cram0_lb_n(c0_lb),
        .cram1_a(c1_a), .cram1_dq(c1_dq), .cram1_wait(1'b0), .cram1_clk(c1_clk), .cram1_adv_n(c1_adv),
        .cram1_cre(c1_cre), .cram1_ce0_n(c1_ce0), .cram1_ce1_n(c1_ce1), .cram1_oe_n(c1_oe), .cram1_we_n(c1_we),
        .cram1_ub_n(c1_ub), .cram1_lb_n(c1_lb),
        .dram_dq(dram_dq), .dram_a(dram_a), .dram_dqm(dram_dqm), .dram_ba(dram_ba), .dram_we_n(dram_we_n),
        .dram_ras_n(dram_ras_n), .dram_cas_n(dram_cas_n), .dram_cke(dram_cke), .dram_clk(dram_clk),
        .sram_a(s_a), .sram_dq(s_dq), .sram_oe_n(s_oe), .sram_we_n(s_we), .sram_ub_n(s_ub), .sram_lb_n(s_lb),
        .vblank(1'b0), .dbg_rx(1'b1), .user2(1'b0), .port_ir_rx(1'b1),
        .video_rgb(), .video_rgb_clock(), .video_rgb_clock_90(), .video_de(), .video_skip(), .video_vs(), .video_hs(),
        .audio_mclk(), .audio_adc(1'b0), .audio_dac(), .audio_lrck(),
        .bridge_endian_little(), .bridge_addr(bridge_addr), .bridge_rd(bridge_rd), .bridge_rd_data(bridge_rd_data),
        .bridge_wr(bridge_wr), .bridge_wr_data(bridge_wr_data),
        .cont1_key(32'd0), .cont2_key(32'd0), .cont3_key(32'd0), .cont4_key(32'd0),
        .cont1_joy(32'd0), .cont2_joy(32'd0), .cont3_joy(32'd0), .cont4_joy(32'd0),
        .cont1_trig(16'd0), .cont2_trig(16'd0), .cont3_trig(16'd0), .cont4_trig(16'd0)
    );

    sdram_model mem_sd (
        .dram_clk(dram_clk), .dram_cke(dram_cke), .dram_ras_n(dram_ras_n), .dram_cas_n(dram_cas_n),
        .dram_we_n(dram_we_n), .dram_a(dram_a), .dram_ba(dram_ba), .dram_dqm(dram_dqm), .dram_dq(dram_dq));
    psram_model #(.POLL_NS(1.0)) mem_c0 (
        .a(c0_a), .dq(c0_dq), .clk(c0_clk), .cre(c0_cre), .adv_n(c0_adv), .ce0_n(c0_ce0), .ce1_n(c0_ce1),
        .oe_n(c0_oe), .we_n(c0_we), .ub_n(c0_ub), .lb_n(c0_lb), .fpga_dq_oe(dut.neogeo.SDRAM_MUX_u_cram0.dq_oe));
    psram_model #(.POLL_NS(1.0)) mem_c1 (
        .a(c1_a), .dq(c1_dq), .clk(c1_clk), .cre(c1_cre), .adv_n(c1_adv), .ce0_n(c1_ce0), .ce1_n(c1_ce1),
        .oe_n(c1_oe), .we_n(c1_we), .ub_n(c1_ub), .lb_n(c1_lb), .fpga_dq_oe(dut.neogeo.SDRAM_MUX_u_cram1.dq_oe));
    sram_model #(.POLL_NS(2.0)) mem_s (
        .a(s_a), .dq(s_dq), .oe_n(s_oe), .we_n(s_we), .ub_n(s_ub), .lb_n(s_lb),
        .fpga_dq_oe({2{dut.neogeo.SRAM_PORT_dq_oe[0]}}), .cut_write_ok(1'b0));

    // The engine's layout: ss_core.sv's bulk regions after the header, chains and RAMs
    wire [31:0] words = dut.ss_core.engine.WORDS;
    localparam int NBK = 4;
    localparam int BK_LW [NBK] = '{20, 19, 21, 16};
    localparam string NAME [NBK] = '{"PROG", "PCM", "SPR", "FIX"};
    function automatic int bstart(input int b);
        return dut.ss_core.engine.bstart(b);
    endfunction

    // A chip word's pattern, by chip and word
    function automatic logic [15:0] pat(input int chip, input int w);
        return 16'(w * 40503 + chip * 7919 + 16'h3A5C);
    endfunction
    // The model's key of chip word w of region b (ss_core.sv's BK_BASE)
    task automatic fill(input int b, input int w);
        case (b)
        0: mem_c0.mem[23'(w)] = pat(0, w);
        1: mem_c1.mem[23'(w)] = pat(1, w);
        2: mem_sd.mem[{2'(w >> 22), 13'(w >> 9), 1'b0, 9'(w)}] = pat(2, w);   // sdram_model's {bank, row, column}
        3: mem_s.mem[17'(w)] = pat(3, w);
        endcase
    endtask
    function automatic logic [15:0] want(input int b, input int w);
        return pat(b, w);
    endfunction

    task automatic tick(int n); repeat (n) @(posedge clk74); #1; endtask
    // The Pocket's read: d is the word of the read before
    task automatic rd(input int w, output logic [31:0] d);
        if (w >= 0) bridge_addr = 32'h9000_0000 + 32'(w * 4);
        tick(4); d = bridge_rd_data;
        if (w >= 0) begin bridge_rd = 1; tick(1); bridge_rd = 0; tick(83); end
    endtask

    int errors = 0, n_checked = 0;
    real pause;
    int idx [$];                                   // the blob words read
    int reg_of [$];                                // and their regions

    // The Pocket's write
    task automatic wr(input int w, input logic [31:0] d);
        bridge_addr = 32'h9000_0000 + 32'(w * 4);
        bridge_wr_data = d;
        tick(4); bridge_wr = 1; tick(1); bridge_wr = 0; tick(83);
    endtask

    function automatic logic [15:0] peek(input int b, input int w);
        case (b)
        0: return mem_c0.mem[23'(w)];
        1: return mem_c1.mem[23'(w)];
        2: return mem_sd.mem[{2'(w >> 22), 13'(w >> 9), 1'b0, 9'(w)}];
        default: return mem_s.mem[17'(w)];
        endcase
    endfunction
    task automatic poke(input int b, input int w, input logic [15:0] v);
        case (b)
        0: mem_c0.mem[23'(w)] = v;
        1: mem_c1.mem[23'(w)] = v;
        2: mem_sd.mem[{2'(w >> 22), 13'(w >> 9), 1'b0, 9'(w)}] = v;
        3: mem_s.mem[17'(w)] = v;
        endcase
    endtask

    localparam int SPARE = 100;                    // a chip word outside the list

    task automatic restored(input int b, input int w, input logic [15:0] e);
        if (peek(b, w) !== e) begin
            errors++; $display("sscd: %s word %0d not restored: %h, want %h", NAME[b], w, peek(b, w), e);
        end
    endtask

    task automatic released(input string after);
        #100_000;
        if (dut.ss_busy) begin errors++; $display("sscd: the console is still frozen after %s", after); end
        // The ring's writer is between bridge words and its FIFO empty, and cd_mlz has no leg and no word out
        if (dut.cd_ring_wr.half !== 1'b0 || dut.cd_ring_wr.fifo_ne !== 1'b0) begin
            errors++;
            $display("sscd: cd_ring_wr after %s: half %b, FIFO not empty %b", after, dut.cd_ring_wr.half, dut.cd_ring_wr.fifo_ne);
        end
        if (dut.cd_mlz.go !== 1'b0 || dut.cd_mlz.job !== 1'b0 || dut.cd_mlz.zw_req !== dut.cd_mlz.zw_done) begin
            errors++;
            $display("sscd: cd_mlz after %s: go %b, job %b, zw_req %b, zw_done %b", after, dut.cd_mlz.go, dut.cd_mlz.job,
                     dut.cd_mlz.zw_req, dut.cd_mlz.zw_done);
        end
    endtask

    task automatic check(input int i, input logic [31:0] d);
        int b = reg_of[i];
        int w = 2 * (idx[i] - bstart(b));
        logic [31:0] e = {want(b, w + 1), want(b, w)};
        if (d !== e) begin
            errors++;
            $display("sscd: %s word %0d (blob word %0d): read %h, want %h", NAME[b], w, idx[i], d, e);
        end else $display("sscd: %s word %0d right", NAME[b], w);
    endtask

    // The shim takes an engine word only once the engine has delivered it, and the bulk words of the list are checked
    // there: the Pocket sees them compressed
    always @(posedge dut.cd_ss_mlz.CLK_48M) if (dut.cd_ss_mlz.take) begin
        if (dut.ss_core.engine.st != dut.ss_core.engine.S_WAIT || dut.ss_core.engine.br_pend ||
            int'(dut.ss_core.engine.cur_idx) != int'(dut.cd_ss_mlz.e_idx))
            $fatal(1, "sscd: word %0d taken with the engine in state %0d, pending %0d, on word %0d", dut.cd_ss_mlz.e_idx,
                   dut.ss_core.engine.st, dut.ss_core.engine.br_pend, dut.ss_core.engine.cur_idx);
        foreach (idx[i]) if (int'(dut.cd_ss_mlz.e_idx) == idx[i]) begin
            check(i, dut.cd_ss_mlz.e_rd_data);
            n_checked++;
        end
    end

    // An access that reaches the engine while the one before is still pending is lost without a word, in either direction
    always @(posedge dut.ss_core.engine.CLK_96M)
        if (dut.ss_core.engine.br_new && dut.ss_core.engine.br_pend && dut.ss_core.engine.st != dut.ss_core.engine.S_RUN)
            $fatal(1, "sscd: an engine access came while another was pending");

    initial begin
        #(20.0e9);
        $fatal(1, "sscd: timeout");
    end
    initial begin
        int n;
        logic [31:0] d, hdr [8], blob [];
        real t0, busy_ms;
        logic [15:0] spare [NBK];
        // Of every region: its first word, its last and a few between, each two chip words
        for (int b = 0; b < NBK; b++) begin
            n = 1 << (BK_LW[b] - 1);
            for (int k = 0; k < 6; k++) begin
                automatic int i = k == 5 ? n - 1 : k * 7919 % n;
                idx.push_back(bstart(b) + i);
                reg_of.push_back(b);
                fill(b, 2 * i);
                fill(b, 2 * i + 1);
            end
        end
        for (int b = 0; b < NBK; b++) spare[b] = peek(b, SPARE);
        // The SDRAM's start up is 100 us
        #300_000;
        $display("sscd: quiet %b, %0d words in the blob", dut.save_quiet, words);
        force dut.icb.savestate_start = 1;
        t0 = $realtime / 1e6;
        tick(20);
        release dut.icb.savestate_start;
        while (!dut.savestate_start_ok) begin
            if (dut.savestate_start_err) $fatal(1, "sscd: save error");
            tick(1);
        end
        busy_ms = $realtime / 1e6 - t0;
        $display("sscd: saved after %0.3f ms busy", busy_ms);
        // The header: word k is read by the read after it
        rd(0, d);
        for (int k = 1; k <= 8; k++) begin
            rd(k, d);
            hdr[k - 1] = d;
        end
        if (hdr[0] !== 32'h4E47_5353) begin errors++; $display("sscd: word 0 reads %h", hdr[0]); end
        if (hdr[1] !== 32'd4)         begin errors++; $display("sscd: word 1 reads %0d, want 4", hdr[1]); end
        if (hdr[4] !== words * 4)     begin errors++; $display("sscd: word 4 reads %0d, the raw size is %0d", hdr[4], words * 4); end
        if (hdr[2] >= hdr[4] || hdr[2] !== dut.savestate_size || hdr[2][1:0] != 0) begin
            errors++; $display("sscd: word 2 reads %0d, savestate_size %0d", hdr[2], dut.savestate_size);
        end
        if (busy_ms < 1000.0) begin errors++; $display("sscd: ok after %0.3f ms, before the blob was compressed", busy_ms); end
        if (errors) $fatal(1, "sscd: %0d wrong", errors);
        if (n_checked != idx.size()) $fatal(1, "sscd: %0d of %0d bulk words seen", n_checked, idx.size());
        $display("sscd: blob of %0d bytes", hdr[2]);

        n = hdr[2] / 4;
        if (!$test$plusargs("roundtrip")) begin
            for (int k = 9; k < 8 + 64; k++) rd(k, d);
            if ($value$plusargs("pausems=%f", pause)) begin
                $display("sscd: a pause of %0.1f ms in the reads", pause);
                #(pause * 1e6);
            end
            rd(n - 1, d);
            released("the last word's read");
        end else begin
            // The whole blob, in order
            blob = new[n];
            rd(0, d);
            for (int k = 1; k < n; k++) begin rd(k, d); blob[k - 1] = d; end
            rd(-1, d);
            blob[n - 1] = d;
            released("the whole blob's reads");
            // Change the first and last word of every region and one that was never filled
            for (int b = 0; b < NBK; b++) begin
                poke(b, 0, ~pat(b, 0));
                poke(b, (1 << BK_LW[b]) - 1, ~pat(b, (1 << BK_LW[b]) - 1));
                poke(b, SPARE, ~spare[b]);
            end
            force dut.icb.savestate_load = 1;
            tick(20);
            release dut.icb.savestate_load;
            for (int k = 0; k < n; k++) wr(k, blob[k]);
            t0 = $realtime / 1e6;
            while (!dut.savestate_load_ok) begin
                if (dut.savestate_load_err) $fatal(1, "sscd: load error");
                tick(1);
            end
            $display("sscd: loaded, ok %0.3f ms after the last write", $realtime / 1e6 - t0);
            foreach (idx[i]) begin
                automatic int b = reg_of[i], w = 2 * (idx[i] - bstart(reg_of[i]));
                restored(b, w, pat(b, w));
                restored(b, w + 1, pat(b, w + 1));
            end
            for (int b = 0; b < NBK; b++) restored(b, SPARE, spare[b]);
            released("the load");
        end
        if (errors) $fatal(1, "sscd: %0d wrong", errors);
        $display("PASS sscd");
        $finish;
    end
endmodule
