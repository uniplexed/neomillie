// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// One game, loaded the way +way= says: dark (the five Darksoft files, written to the bridge as the host does), neo or
// mlz (the file of slot 0, read by cart_file). The path is the cartridge core's: cart_file, millielz_apf, apf_loader, the
// ioctl stream through the clocks of neogeo_pocket.sv, the real pocket_mem_mux with its SDRAM, both PSRAMs and the SRAM
// (through sram_port) as chip models. When the load is over and the S and M1 copy to the SRAM is done, every word the
// chips hold is written to dump_*.bin (the ring's window in CRAM0 left out), with the ROM masks, the settings and the
// time in meta.txt. sim/cartload/run.py runs the three ways at once and compares the dumps byte for byte.
`timescale 1ns/1ps
module tb_cartload;
`include "mem_map.svh"

    localparam real PERIOD_96 = 10.344;     // 96.671316 MHz
    localparam real PERIOD_74 = 13.468;     // 74.25 MHz
    localparam int  HOLD      = 2000;       // clk_74a clocks of apf_core_reset, shortened for the bench
    // The ring's window in CRAM0, in words of the chip (cart_file.sv)
    localparam logic [22:0] RING_LO = 23'h6A0000, RING_HI = 23'h7A0000;

    localparam string RN [5] = '{"P", "S", "M", "V1", "C"};
    localparam logic [31:0] RB [5] = '{32'h1000_0000, 32'h10C0_0000, 32'h10F8_0000, 32'h2000_0000, 32'h4000_0000};

    string way = "dark";
    longint max_clk74 = 64'd3_000_000_000;

    logic clk96 = 0, clk48 = 0, clk74 = 0;
    initial forever begin
        #(PERIOD_96 / 2) clk96 = 1;
        clk48 = ~clk48;
        #(PERIOD_96 / 2) clk96 = 0;
    end
    always #(PERIOD_74 / 2) clk74 = ~clk74;

    // ---- Bridge and host ----
    wire [31:0] h_addr, h_wdata, rd_data, cmd_rd_data, ld_rd_data;
    wire        h_wr, bridge_rd;
    wire [31:0] bridge_addr    = h_addr;
    wire        bridge_wr      = h_wr;
    wire [31:0] bridge_wr_data = h_wdata;
    assign rd_data = h_addr[31:24] == 8'hF8 ? cmd_rd_data : ld_rd_data;

    host_bfm #(.POLL_CLKS(200), .LATENCY_CLKS(2000)) host (
        .clk(clk74), .bridge_addr(h_addr), .bridge_wr(h_wr), .bridge_wr_data(h_wdata),
        .bridge_rd(bridge_rd), .bridge_rd_data(rd_data));

    wire        cf_ready, cf_busy, cf_read, t_ack, t_done;
    wire  [2:0] t_err;
    wire [31:0] cf_off, cf_br, cf_len;
    wire        rs_busy, rs_cmd, rs_write;
    wire [31:0] ld_addr, ld_wr_data;
    wire        ld_wr, rg_own, rg_req, rg_we, rg_ack;
    wire [22:0] rg_addr;
    wire [15:0] rg_wdata, rg_rdata;
    wire  [7:0] progress;
    wire [15:0] rs_slot;
    wire [31:0] rs_bridge, rs_length;

    core_bridge_cmd icb (
        .clk(clk74), .reset_n(),
        .bridge_endian_little(1'b0), .bridge_addr(h_addr), .bridge_rd(bridge_rd), .bridge_rd_data(cmd_rd_data),
        .bridge_wr(h_wr), .bridge_wr_data(h_wdata),
        .status_boot_done(1'b1), .status_setup_done(1'b1), .status_running(1'b1),
        .dataslot_requestread(), .dataslot_requestread_id(), .dataslot_requestread_ack(1'b1), .dataslot_requestread_ok(1'b1),
        .dataslot_requestwrite(), .dataslot_requestwrite_id(), .dataslot_requestwrite_size(),
        .dataslot_requestwrite_ack(1'b1), .dataslot_requestwrite_ok(1'b1),
        .dataslot_update(), .dataslot_update_id(), .dataslot_update_size(), .dataslot_allcomplete(),
        .rtc_epoch_seconds(), .rtc_date_bcd(), .rtc_time_bcd(), .rtc_valid(),
        .savestate_supported(1'b0), .savestate_addr(32'd0), .savestate_size(32'd0), .savestate_maxloadsize(32'd0),
        .osnotify_inmenu(),
        .savestate_start(), .savestate_start_ack(1'b0), .savestate_start_busy(1'b0), .savestate_start_ok(1'b0), .savestate_start_err(1'b0),
        .savestate_load(), .savestate_load_ack(1'b0), .savestate_load_busy(1'b0), .savestate_load_ok(1'b0), .savestate_load_err(1'b0),
        .target_dataslot_read(cf_read), .target_dataslot_write(rs_write),
        .target_dataslot_getfile(1'b0), .target_dataslot_openfile(1'b0),
        .target_dataslot_ack(t_ack), .target_dataslot_done(t_done), .target_dataslot_err(t_err),
        .target_dataslot_id(cf_busy ? 16'd0 : rs_slot), .target_dataslot_slotoffset(cf_busy ? cf_off : 32'd0),
        .target_dataslot_bridgeaddr(cf_busy ? cf_br : rs_bridge), .target_dataslot_length(cf_busy ? cf_len : rs_length),
        .target_buffer_param_struct(32'd0), .target_buffer_resp_struct(32'd0),
        .datatable_addr(10'd0), .datatable_wren(1'b0), .datatable_data(32'd0), .datatable_q()
    );

    logic ac = 0;

    // The ring is the mux's backup port, as core_top.v wires it (ss_core's side is not here: nobody else asks)
    wire        ss_idle;
    cart_file cf (
        .clk_74a(clk74), .CLK_96M(clk96), .dataslot_allcomplete(ac), .ready(cf_ready), .busy(cf_busy),
        .target_read(cf_read), .target_offset(cf_off), .target_bridge(cf_br), .target_length(cf_len),
        .target_done(t_done), .target_err(t_err), .other_busy(rs_busy | t_ack), .hold(rs_busy),
        .bridge_addr, .bridge_wr, .bridge_rd, .bridge_wr_data, .ld_addr, .ld_wr, .ld_wr_data,
        .ss_asking(1'b0), .quiet(ss_idle), .bk_own(rg_own), .bk_req(rg_req), .bk_we(rg_we), .bk_addr(rg_addr),
        .bk_wdata(rg_wdata), .bk_ack(rg_ack), .bk_rdata(rg_rdata), .progress
    );

    wire        ioctl_download, ioctl_wr, apf_core_reset;
    wire  [7:0] ioctl_index;
    wire [31:0] cfg;
    wire [63:0] st_w;
    wire [23:0] v2o, v2m;
    wire [26:0] ioctl_addr;
    wire [15:0] ioctl_dout, save_dout;
    wire [14:0] sram_addr;
    wire [11:0] memcard_addr;
    wire        bk_req, bk_we, memcard_wr, bk_ack;
    wire [15:0] sram_q;
    logic [15:0] card_q = 0;

    apf_loader #(.RESET_HOLD_CLKS(HOLD)) dut (
        .clk_74a(clk74), .CLK_96M(clk96),
        .bridge_addr(ld_addr), .bridge_wr(ld_wr), .bridge_wr_data(ld_wr_data), .bridge_rd, .bridge_rd_data(ld_rd_data),
        .reset_n(1'b1), .dataslot_allcomplete(cf_ready), .reconfiguring(1'b0),
        .dataslot_update(1'b0), .dataslot_update_id(16'd0), .dataslot_update_size(32'd0),
        .rtc_valid(1'b0), .rtc_date_bcd(32'd0), .rtc_time_bcd(32'd0),
        .datatable_addr(), .datatable_wren(), .datatable_data(), .datatable_q(32'd0),
        .cont1_key(32'd0), .cont2_key(32'd0), .vblank(1'b0),
        .ioctl_download(ioctl_download), .ioctl_index(ioctl_index), .ioctl_wr(ioctl_wr),
        .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout),
        .apf_core_reset(apf_core_reset), .cfg(cfg), .status(st_w), .v2_offset(v2o), .v2rom_mask(v2m),
        .sram_addr(sram_addr), .bk_req(bk_req), .bk_we(bk_we), .bk_ack(bk_ack), .memcard_addr(memcard_addr), .memcard_wr(memcard_wr),
        .sd_buff_dout(save_dout), .sram_buff_dout(sram_q), .card_buff_dout(card_q),
        .rs_busy(rs_busy), .rs_cmd(rs_cmd), .rs_write(rs_write), .rs_slot(rs_slot), .rs_bridge(rs_bridge), .rs_length(rs_length),
        .rs_host_free(~t_ack & ~cf_busy), .rs_host_done(t_done)
    );

    logic [15:0] card [0:4095];
    always @(posedge clk48) begin
        if (memcard_wr) card[memcard_addr] = save_dout;
        card_q <= card[memcard_addr];
    end

    // ---- As neogeo_pocket.sv from ioctl_* to the mux ----
    logic [7:0] idx48 = 0;
    logic       wr48 = 0, wr_rd = 0, wr_rd1 = 0;
    always @(posedge clk48) begin
        idx48 <= ioctl_index;
        wr48  <= ioctl_wr;
    end
    always @(posedge clk96) begin
        wr_rd  <= wr48;
        wr_rd1 <= wr_rd;
    end
    wire dl_wr = ~wr_rd1 & wr_rd;

    logic mem_init = 1;
    wire  dl_overflow, rom_copy_busy;
    tri   [15:0] dram_dq, c0_dq, c1_dq, s_dq;
    wire  [12:0] dram_a;
    wire   [1:0] dram_ba, dram_dqm;
    wire         dram_clk, dram_cke, dram_ras_n, dram_cas_n, dram_we_n;
    wire [21:16] c0_a, c1_a;
    wire         c0_clk, c0_adv, c0_cre, c0_ce0, c0_ce1, c0_oe, c0_we, c0_ub, c0_lb;
    wire         c1_clk, c1_adv, c1_cre, c1_ce0, c1_ce1, c1_oe, c1_we, c1_ub, c1_lb;
    wire         fx_req, fx_we, fx_ack;
    wire  [16:0] fx_word, s_a;
    wire   [1:0] fx_be;
    wire  [15:0] fx_wdata, fx_rdata;
    wire         s_oe, s_we, s_ub, s_lb;

    pocket_mem_mux #(.ROM_SRAM(1)) mux (
        .CLK(clk96), .MEM_INIT(mem_init), .nRESET(1'b0), .nSYSTEM_G(1'b1), .SYSTEM_CDx(1'b0),
        .M68K_ADDR(20'd0), .M68K_DATA(16'h0), .nAS(1'b1), .nLDS(1'b1), .nUDS(1'b1),
        .nROMOE(1'b1), .nPORTOE(1'b1), .nSROMOE(1'b1), .P2ROM_ADDR(27'd0),
        .PROM_DATA(), .PROM_DATA_READY(),
        .PCK2(1'b1), .S_LATCH(16'd0), .FIX_BANK(2'b00), .FIX_EN(1'b1), .SROM_DATA(),
        .PCK1(1'b1), .CROM_ADDR(27'd0), .SPR_EN(1'b1), .CR_DOUBLE(), .REFRESH_EN(1'b0),
        .DL_EN(ioctl_download & idx48 != 8'd1 & idx48 != 8'd10), .DL_DATA(ioctl_dout), .DL_ADDR(ioctl_addr),
        .DL_WR(dl_wr), .DL_INDEX(idx48), .dl_overflow(dl_overflow), .dbg_c0(),
        .CD_TR_AREA(3'd0), .CD_EXT_WR(1'b0), .CD_EXT_RD(1'b0), .CD_USE_FIX(1'b0),
        .CD_TR_RD_FIX(1'b0), .CD_TR_WR_FIX(1'b0), .CD_BANK_SPR(2'd0),
        .CD_USE_SPR(1'b0), .CD_TR_RD_SPR(1'b0), .CD_TR_WR_SPR(1'b0),
        .CD_TR_WR_PCM(1'b0), .CD_BANK_PCM(1'b0), .CD_FIX_DTACK(),
        .fx_req(fx_req), .fx_we(fx_we), .fx_word(fx_word), .fx_be(fx_be), .fx_wdata(fx_wdata), .fx_ack(fx_ack), .fx_rdata(fx_rdata),
        .DMA_ADDR_OUT(24'h0), .DMA_ADDR_IN(24'h0), .DMA_DATA_OUT(16'h0), .DMA_RUNNING(1'b0), .DMA_SDRAM_BUSY(),
        .adpcma_addr(25'd0), .adpcma_dout(), .adpcma_req(1'b0), .adpcma_ack(),
        .adpcmb_addr(25'd0), .adpcmb_dout(), .adpcmb_req(1'b0), .adpcmb_ack(),
        .v2_offset(v2o),
        .m1_addr(19'd0), .m1_dout(), .m1_req(1'b0), .m1_ack(),
        .BK_RD(1'b0), .BK_WR(2'b00), .bk_req(bk_req), .bk_we(bk_we), .bk_addr(sram_addr), .bk_wdata(save_dout),
        .bk_ack(bk_ack), .bk_rdata(sram_q), .ROM_COPY_BUSY(rom_copy_busy),
        .ss_idle(ss_idle),
        .ss_bk_req(rg_own & rg_req), .ss_bk_we(rg_we), .ss_bk_chip(2'd0), .ss_bk_addr({2'd0, rg_addr}), .ss_bk_wdata(rg_wdata),
        .ss_bk_rdata(rg_rdata), .ss_bk_ack(rg_ack),
        .dram_dq(dram_dq), .dram_a(dram_a), .dram_dqm(dram_dqm), .dram_ba(dram_ba), .dram_we_n(dram_we_n),
        .dram_ras_n(dram_ras_n), .dram_cas_n(dram_cas_n), .dram_cke(dram_cke), .dram_clk(dram_clk),
        .cram0_a(c0_a), .cram0_dq(c0_dq), .cram0_wait(1'b0), .cram0_clk(c0_clk), .cram0_adv_n(c0_adv),
        .cram0_cre(c0_cre), .cram0_ce0_n(c0_ce0), .cram0_ce1_n(c0_ce1), .cram0_oe_n(c0_oe), .cram0_we_n(c0_we),
        .cram0_ub_n(c0_ub), .cram0_lb_n(c0_lb),
        .cram1_a(c1_a), .cram1_dq(c1_dq), .cram1_wait(1'b0), .cram1_clk(c1_clk), .cram1_adv_n(c1_adv),
        .cram1_cre(c1_cre), .cram1_ce0_n(c1_ce0), .cram1_ce1_n(c1_ce1), .cram1_oe_n(c1_oe), .cram1_we_n(c1_we),
        .cram1_ub_n(c1_ub), .cram1_lb_n(c1_lb)
    );

    sdram_model mem_sd (
        .dram_clk(dram_clk), .dram_cke(dram_cke), .dram_ras_n(dram_ras_n), .dram_cas_n(dram_cas_n),
        .dram_we_n(dram_we_n), .dram_a(dram_a), .dram_ba(dram_ba), .dram_dqm(dram_dqm), .dram_dq(dram_dq)
    );
    psram_model #(.POLL_NS(1.0)) mem_c0 (
        .a(c0_a), .dq(c0_dq), .clk(c0_clk), .cre(c0_cre), .adv_n(c0_adv), .ce0_n(c0_ce0), .ce1_n(c0_ce1),
        .oe_n(c0_oe), .we_n(c0_we), .ub_n(c0_ub), .lb_n(c0_lb), .fpga_dq_oe(mux.u_cram0.dq_oe)
    );
    psram_model #(.POLL_NS(1.0)) mem_c1 (
        .a(c1_a), .dq(c1_dq), .clk(c1_clk), .cre(c1_cre), .adv_n(c1_adv), .ce0_n(c1_ce0), .ce1_n(c1_ce1),
        .oe_n(c1_oe), .we_n(c1_we), .ub_n(c1_ub), .lb_n(c1_lb), .fpga_dq_oe(mux.u_cram1.dq_oe)
    );
    sram_port u_sram (
        .clk(clk48), .req(fx_req), .we(fx_we), .word(fx_word), .be(fx_be), .wdata(fx_wdata), .ack(fx_ack), .rdata(fx_rdata),
        .ss_req(1'b0), .ss_we(1'b0), .ss_word(17'd0), .ss_wdata(16'd0), .ss_ack(),
        .sram_a(s_a), .sram_dq(s_dq), .sram_oe_n(s_oe), .sram_we_n(s_we), .sram_ub_n(s_ub), .sram_lb_n(s_lb)
    );
    sram_model #(.POLL_NS(2.0)) mem_s (
        .a(s_a), .dq(s_dq), .oe_n(s_oe), .we_n(s_we), .ub_n(s_ub), .lb_n(s_lb), .fpga_dq_oe(u_sram.dq_oe), .cut_write_ok(1'b0)
    );

    // ---- Monitors ----
    int errors = 0, ring_ops = 0, ioctl_n = 0, max_blocks = 0, excl_hits = 0;
    longint ioctl_sum = 0;
    string test = "load";

    function automatic void fail(input string msg);
        $display("FAIL %s: %s", test, msg);
        errors++;
        if (errors >= 20) $fatal(1, "20 failures, stopping");
    endfunction

    // The words the loader gives, as a set: a count and a sum of a mix of each {index, address, data}
    function automatic longint mixw(input logic [7:0] i, input logic [26:0] a, input logic [15:0] d);
        longint x = {16'd0, i, 5'd0, a, d} ^ 64'h9E3779B97F4A7C15;
        x = x * 64'hBF58476D1CE4E5B9;
        x = x ^ (x >> 29);
        x = x * 64'h94D049BB133111EB;
        return x ^ (x >> 32);
    endfunction
    always @(posedge clk48) if (ioctl_wr) begin
        ioctl_n++;
        ioctl_sum += mixw(ioctl_index, ioctl_addr, ioctl_dout);
        if (!ioctl_download) fail("ioctl_wr with ioctl_download low");
        if (!apf_core_reset) fail("ioctl_wr with the core out of reset");
    end

    // The ROM masks of neogeo_pocket.sv, built by ioctl_wr, smeared while status[0] is high and cleared on its rising edge
    logic [26:0] crom_mask = 0, v1_mask = 0, m_mask = 0, p2_mask = 0;
    logic        old_rst = 0;
    wire  [26:0] p_off = 27'h200000 + ioctl_addr;
    always @(posedge clk48) begin
        old_rst <= st_w[0];
        if (st_w[0]) begin
            crom_mask <= crom_mask | crom_mask[26:1];
            v1_mask   <= v1_mask | v1_mask[26:1];
            m_mask    <= m_mask | m_mask[26:1];
            p2_mask   <= p2_mask | p2_mask[26:1];
        end
        if (ioctl_wr) begin
            if (idx48 == 8'd15) crom_mask <= crom_mask | ioctl_addr;
            else if (idx48 == 8'd16) v1_mask <= v1_mask | ioctl_addr;
            else if (idx48 == 8'd9) m_mask <= m_mask | ioctl_addr;
            else if (idx48 == 8'd4 && p_off >= 27'h300000) p2_mask <= p2_mask | (p_off - 27'h300000);
        end
        if (~old_rst & st_w[0]) begin
            crom_mask <= 0;
            v1_mask   <= 0;
            m_mask    <= 0;
            p2_mask   <= 0;
        end
    end

    // The loader's ring never holds more than three blocks, and the mux's loader FIFO never overflows
    always @(posedge clk96) begin
        int d;
        d = (dut.blocks - dut.blocks_rd) & 4'hF;
        if (d > max_blocks) max_blocks = d;
        if (d > 3) fail($sformatf("the loader's ring holds %0d blocks", d));
        if (dl_overflow) fail("dl_overflow set");
    end

    // The exclusion of the ring on CRAM0: ss_bk_ack is the mux's own client's ack too, so the mux's own request must be
    // low from the clock the ring's request rises to the clock after its ack
    logic rg_ack_d = 0;
    always @(posedge clk96) begin
        rg_ack_d <= rg_ack;
        if (rg_own & rg_req) begin
            if (mux.c0_req) begin excl_hits++; fail("the mux's own CRAM0 request was high during a ring access"); end
        end
        if (rg_ack && !rg_ack_d && rg_own && rg_req) ring_ops++;
        if (rg_req && !rg_own) fail("a ring request without the port");
        if (rg_ack && rg_own && rg_we && (rg_addr < RING_LO || rg_addr >= RING_HI))
            fail($sformatf("a ring write at word %h, outside the window", rg_addr));
    end

    // ---- The game ----
    task automatic setting(input logic [31:0] addr, input logic [31:0] data);
        host.bfm.write32(addr, data);
    endtask

    // The five Darksoft files, each at its window, and the settings the game list would write (sets.txt: address, value)
    task automatic darksoft();
        int fd, n;
        logic [31:0] w, a, v;
        fd = $fopen("sets.txt", "r");
        if (fd != 0) begin
            while ($fscanf(fd, "%h %h\n", a, v) == 2) setting(a, v);
            $fclose(fd);
        end
        for (int r = 0; r < 5; r++) begin
            fd = $fopen($sformatf("d/%s.bin", RN[r]), "rb");
            if (fd == 0) continue;
            for (int i = 0; ; i += 4) begin
                w = 0;
                n = $fread(w, fd);
                if (n == 0) break;
                if (n < 4) w = w << (8 * (4 - n));
                host.bfm.write32(RB[r] + 32'(i), w);
                if (n < 4) break;
            end
            $fclose(fd);
        end
    endtask

    // Every word the chip holds, sorted by its key, as {key, word}: the same words in the same places give the same file
    int n_sd = 0, n_c0 = 0, n_c1 = 0, n_s = 0;
    task automatic dump_all();
        int fd;
        bit [24:0] k25;
        bit [22:0] k23;
        fd = $fopen("dump_sdram.bin", "wb");
        if (mem_sd.mem.first(k25)) do begin
            $fwrite(fd, "%c%c%c%c%c%c", 8'(k25[24:16]), k25[15:8], k25[7:0], 8'd0, mem_sd.mem[k25][15:8], mem_sd.mem[k25][7:0]);
            n_sd++;
        end while (mem_sd.mem.next(k25));
        $fclose(fd);
        fd = $fopen("dump_cram1.bin", "wb");
        if (mem_c1.mem.first(k23)) do begin
            $fwrite(fd, "%c%c%c%c%c%c", 8'(k23[22:16]), k23[15:8], k23[7:0], 8'd0, mem_c1.mem[k23][15:8], mem_c1.mem[k23][7:0]);
            n_c1++;
        end while (mem_c1.mem.next(k23));
        $fclose(fd);
        fd = $fopen("dump_cram0.bin", "wb");
        if (mem_c0.mem.first(k23)) do begin
            if (k23 < RING_LO || k23 >= RING_HI) begin
                $fwrite(fd, "%c%c%c%c%c%c", 8'(k23[22:16]), k23[15:8], k23[7:0], 8'd0, mem_c0.mem[k23][15:8], mem_c0.mem[k23][7:0]);
                n_c0++;
            end
        end while (mem_c0.mem.next(k23));
        $fclose(fd);
        fd = $fopen("dump_sram.bin", "wb");
        for (int i = 0; i < 131072; i++) begin
            $fwrite(fd, "%c%c%c%c%c%c", 8'(i >> 16), 8'(i >> 8), 8'(i), 8'd0, mem_s.mem[i][15:8], mem_s.mem[i][7:0]);
            n_s++;
        end
        $fclose(fd);
    endtask

    realtime t_go, t_out, t_copy;
    initial begin
        int fd; longint n = 0;
        void'($value$plusargs("way=%s", way));
        void'($value$plusargs("maxclk=%d", max_clk74));
        for (int i = 0; i < 4096; i++) card[i] = 0;
        fork host.serve_forever('{}); join_none
        repeat (10) @(posedge clk96);
        mem_init = 0;
        repeat (30000) @(posedge clk96);
        host.slot_file[0] = way == "dark" ? "/t/json.json" : way == "neo" ? "/t/g.neo" : "/t/g.mlz";
        t_go = $realtime;
        if (way == "dark") darksoft();         // the host writes its five slots, then the allcomplete
        ac = 1;
        while (n < max_clk74 && apf_core_reset !== 1'b0) begin @(posedge clk74); n++; end
        if (apf_core_reset !== 1'b0) $fatal(1, "the core did not leave reset in %0d clocks", n);
        t_out = $realtime - t_go;
        n = 0;
        while (n < 4_000_000 && (rom_copy_busy || !mux.ss_idle)) begin @(posedge clk96); n++; end
        if (rom_copy_busy) $fatal(1, "the S and M1 copy did not end");
        repeat (20000) @(posedge clk96);
        t_copy = $realtime - t_go;
        test = "dump";
        dump_all();
        if (ioctl_n == 0 || n_sd + n_c0 + n_c1 == 0) fail("nothing was loaded");
        fd = $fopen("meta.txt", "w");
        $fdisplay(fd, "words %0d sum %h", ioctl_n, ioctl_sum);
        $fdisplay(fd, "masks c %h v1 %h m %h p2 %h", crom_mask, v1_mask, m_mask, p2_mask);
        $fdisplay(fd, "settings cfg %h status %h v2o %h v2m %h", cfg, st_w, v2o, v2m);
        $fdisplay(fd, "keys sdram %0d cram0 %0d cram1 %0d sram %0d", n_sd, n_c0, n_c1, n_s);
        $fclose(fd);
        $display("cartload %s: %0d words, %0d ring accesses, loader ring at most %0d blocks; out of reset %0.2f ms, copy done %0.2f ms; progress %0d",
                 way, ioctl_n, ring_ops, max_blocks, t_out / 1e6, t_copy / 1e6, progress);
        $display("cartload %s: keys sdram %0d cram0 %0d cram1 %0d, sram %0d words", way, n_sd, n_c0, n_c1, n_s);
        if (errors != 0) $fatal(1, "%0d failures", errors);
        if (way == "mlz" && ring_ops == 0) $display("cartload mlz: no stream in this game, the ring was not used");
        $finish;
    end

endmodule
