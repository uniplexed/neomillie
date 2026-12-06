// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// jt10's ADPCM-B fetch (rtl/jt12/jt10_adpcm_drvB.v, jotego's jt12 524c074 + dc9be7c) against the drvB of NeoGeo_MiSTer
// it replaced. One jt10 is driven as neogeo_pocket.sv drives it: an 8 MHz cen held by adpcm_en while a ROM read is
// late, reads served after a latency that depends only on the read's index, and the ack counter that decides when a
// late read stalls cen. The expected hashes are those of NeoGeo_MiSTer's drvB with the divider and slot counter of
// jt12 aad286d: the new drvB changes no sample. aad286d's restart on reset release lines the timers' slot-zero flag
// up with the slot counter; with cen held in reset that flag is the only difference from the old divider.
//   (none)            reads on time                                  8e3a4c1b ff971930
//   STRESS            one B read in eight late, stalling cen          2f5eab8b fa9d4059
//   STRESS LONG       the same, much later                            01107ffb c10aeb9f
//   STRESS NOSTALL    late B reads, no stall: still in time           8e3a4c1b ff971930
//   STRESS NOSTALL LONG  no stall, too late: stale data is played     6190c7cf 46a3aef1
// The last case differs from the first, which shows the hashes see when B data lands.
`timescale 1ns/1ps
module tb_jt10_drvb;
    logic clk = 0, rst = 1, cs_n = 1, wr_n = 1;
    logic [7:0] din = 0;
    logic [1:0] addr = 0;
    always #10.4 clk = ~clk;                        // CLK_48M

    int div = 0;
    logic cen8 = 0;                                 // CLK_EN_4M_P | CLK_EN_4M_N: 8 MHz
    always @(posedge clk) begin div <= (div + 1) % 6; cen8 <= div == 0; end

    wire [7:0]  dout, psg_a, psg_b, psg_c;
    wire [19:0] a_addr;
    wire [4:0]  a_bank;
    wire [23:0] b_addr;
    wire        irq_n, a_roe_n, b_roe_n, sample;
    wire [9:0]  psg_snd;
    wire signed [15:0] fm_snd, snd_l, snd_r;
    logic [7:0] a_d = 0, b_d = 0;                   // adpcma_d / adpcmb_d of neogeo_pocket.sv
    logic adpcm_en = 1, en = 1;

    jt10 dut (.rst, .clk, .cen(cen8 & adpcm_en), .din, .addr, .cs_n, .wr_n, .dout, .irq_n,
        .adpcma_addr(a_addr), .adpcma_bank(a_bank), .adpcma_roe_n(a_roe_n), .adpcma_data(a_d),
        .adpcmb_addr(b_addr), .adpcmb_roe_n(b_roe_n), .adpcmb_data(b_d),
        .psg_A(psg_a), .psg_B(psg_b), .psg_C(psg_c), .fm_snd(fm_snd), .psg_snd(psg_snd),
        .snd_right(snd_r), .snd_left(snd_l), .snd_sample(sample), .snd_enable(4'hF), .ch_enable(6'h3F));

    function automatic bit [31:0] mix(input bit [31:0] x);
        x = (x ^ (x >> 16)) * 32'h7feb352d;
        x = (x ^ (x >> 15)) * 32'h846ca68b;
        return x ^ (x >> 16);
    endfunction

    // The memory side: a read starts on the falling edge of roe_n, its data lands after a latency that depends only
    // on the read's index, and the ack counter (1580 at 96 MHz = 790 here) says when late data must stall cen.
    logic a_oe = 1, b_oe = 1, a_pend = 0, b_pend = 0;
    logic [7:0] a_mem = 0, b_mem = 0;
    int a_lat = 0, b_lat = 0, a_cnt = 0, b_cnt = 0;
    int unsigned a_n = 0, b_n = 0;
    logic [24:0] a_lt; logic [23:0] b_lt;
    longint stalls = 0;
    always @(posedge clk) begin
        a_oe <= a_roe_n; b_oe <= b_roe_n;
        if (a_cnt) a_cnt <= a_cnt - 1;
        if (b_cnt) b_cnt <= b_cnt - 1;
        if (a_oe & ~a_roe_n) begin
            a_pend <= 1; a_lt <= {a_bank, a_addr}; a_cnt <= 64; a_lat <= 3 + mix(a_n) % 40; a_n <= a_n + 1;
        end else if (a_pend) begin
            if (a_lat) a_lat <= a_lat - 1; else begin a_pend <= 0; a_mem <= 8'(mix({7'd0, a_lt})); end
        end
        if (b_oe & ~b_roe_n) begin
            b_pend <= 1; b_lt <= b_addr; b_cnt <= 790; b_n <= b_n + 1;
`ifdef STRESS
            b_lat <= mix(b_n ^ 32'hB0B0) % 8 == 0 ? `ifdef LONG 790 + mix(b_n) % 6000 `else 790 + mix(b_n) % 600 `endif : 3 + mix(b_n) % 60;
`else
            b_lat <= 3 + mix(b_n ^ 32'hB0B0) % 60;
`endif
        end else if (b_pend) begin
            if (b_lat) b_lat <= b_lat - 1; else begin b_pend <= 0; b_mem <= 8'(mix({8'd1, b_lt})); end
        end
`ifdef NOSTALL
        en <= ~(a_pend & a_cnt == 0);
`else
        en <= ~((a_pend & a_cnt == 0) | (b_pend & b_cnt == 0));
`endif
        adpcm_en <= en;
        if (!adpcm_en) stalls++;
        a_d <= a_mem; b_d <= b_mem;
    end

`ifdef NOSTALL
  `ifdef LONG
    localparam bit [31:0] EXP_H = 32'h6190c7cf, EXP_HB = 32'h46a3aef1;
  `else
    localparam bit [31:0] EXP_H = 32'h8e3a4c1b, EXP_HB = 32'hff971930;
  `endif
`elsif LONG
    localparam bit [31:0] EXP_H = 32'h01107ffb, EXP_HB = 32'hc10aeb9f;
`elsif STRESS
    localparam bit [31:0] EXP_H = 32'h2f5eab8b, EXP_HB = 32'hfa9d4059;
`else
    localparam bit [31:0] EXP_H = 32'h8e3a4c1b, EXP_HB = 32'hff971930;
`endif
    int unsigned h = 32'h811C9DC5, hb = 32'h811C9DC5;
    longint ns = 0, bloud = 0;
    logic signed [15:0] pb = 0;
    wire signed [15:0] pcmb = dut.u_jt12.gen_adpcm.u_adpcm_b.pcm55_l;
    always @(posedge clk) begin
        if (sample) begin
            h = (h ^ {snd_l, snd_r}) * 32'd16777619;
            ns++;
            if (ns % 50000 == 0) $display("samples %0d hash %08x b_reads %0d", ns, h, b_n);
        end
        if (pcmb != pb) begin
            hb = (hb ^ {16'd0, pcmb}) * 32'd16777619;
            if (pcmb > 256 || pcmb < -256) bloud++;
        end
        pb <= pcmb;
    end

    task automatic wr(input bit port, input bit [7:0] r, input bit [7:0] v);
        addr = {port, 1'b0}; din = r; cs_n = 0; wr_n = 0;
        repeat (36) @(posedge clk); #1;
        cs_n = 1; wr_n = 1;
        repeat (120) @(posedge clk); #1;
        addr = {port, 1'b1}; din = v; cs_n = 0; wr_n = 0;
        repeat (36) @(posedge clk); #1;
        cs_n = 1; wr_n = 1;
        repeat (120) @(posedge clk); #1;
    endtask

    int unsigned s = 32'd2026;
    function automatic bit [31:0] next();
        s = s * 32'd1664525 + 32'd1013904223;
        return s ^ (s >> 13);
    endfunction

    initial begin
        repeat (200) @(posedge clk); #1;
        rst = 0;
        repeat (200) @(posedge clk); #1;
        for (int k = 0; k < 40; k++) begin
            automatic bit [31:0] x = next();
            automatic bit [15:0] st = 16'(x[11:0]);
            // ADPCM-B: a sample of 1 to 16 blocks of 256 bytes, a random rate, both sides, full level
            wr(0, 8'h10, 8'h01);                                // reset
            wr(0, 8'h11, 8'hC0);
            wr(0, 8'h12, st[7:0]); wr(0, 8'h13, st[15:8]);
            wr(0, 8'h14, 8'(st + x[15:12])); wr(0, 8'h15, 8'((st + x[15:12]) >> 8));
            wr(0, 8'h19, x[23:16]); wr(0, 8'h1A, 8'h20 + 8'(x[29:24] % 8'h60));
            wr(0, 8'h1B, 8'hFF);
            wr(0, 8'h10, x[30] ? 8'h90 : 8'h80);               // start, sometimes repeating
            // ADPCM-A channel 1 on, so the A reads share the stall
            wr(1, 8'h01, 8'h3F); wr(1, 8'h08, 8'hDF);
            wr(1, 8'h10, 8'(x[7:0])); wr(1, 8'h18, 8'h00); wr(1, 8'h20, 8'(x[7:0]) + 8'h04); wr(1, 8'h28, 8'h00);
            wr(1, 8'h00, 8'h01);
            for (int i = 0; i < 400; i++) begin                 // play, with random FM and PSG traffic
                automatic bit [31:0] y = next();
                if (y[2:0] == 0) wr(0, 8'h30 + 8'(y[23:16] % 8'h70), y[15:8]);
                else if (y[2:0] == 1) wr(0, 8'h00 + 8'(y[19:16] % 8'h0E), y[15:8]);
                else repeat (300) @(posedge clk);
            end
        end
        $display("final samples %0d hash %08x bhash %08x b_reads %0d a_reads %0d b_loud %0d stalls %0d",
                 ns, h, hb, b_n, a_n, bloud, stalls);
        if (b_n < 1000 || bloud == 0) $fatal(1, "ADPCM-B hardly played");
        if (h != EXP_H || hb != EXP_HB) $fatal(1, "hashes differ from NeoGeo_MiSTer's drvB: %08x %08x", EXP_H, EXP_HB);
        $display("PASS tb_jt10_drvb");
        $finish;
    end
endmodule
