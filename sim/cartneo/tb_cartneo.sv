// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// cart_file against the real apf_loader, core_bridge_cmd.v and the host of sim/cd, which answers the target
// commands through the bridge at its real rate. Wired as core_top.v wires them for the cartridge: cart_file owns
// the target read, its words reach the loader through ld_*, and the loader's Reset Core saves wait for it. The ring of a
// stream is a model of the mux's backup port. The bench records the loader's ioctl stream. A game loaded as a .neo or an
// .mlz has to give the same words (the same {index, address, data}, in the order of the regions) and the same settings as
// the same game loaded as Darksoft slots, which the bench writes to the bridge as the host does. Synthetic games only
// (prepare.py): no ROM is read.
`timescale 1ns/1ps
module tb_cartneo;

    localparam real PERIOD_96 = 10.344;     // 96.671316 MHz
    localparam real PERIOD_74 = 13.468;     // 74.25 MHz
    // Reset Core's saves give up after 8 of these, and the bench's host reads each save back through the bridge
    localparam int  HOLD      = 300000;
    localparam logic [31:0] REG_CORE_RESET_ADDR = 32'hF000_0100;   // apf_regs.svh REG_CORE_RESET

    localparam int SETREGS [10] = '{'h30C, 'h310, 'h314, 'h400, 'h404, 'h408, 'h40C, 'h410, 'h500, 'h504};
    localparam string RN [5] = '{"P", "S", "M", "V1", "C"};
    localparam logic [31:0] RB [5] = '{32'h1000_0000, 32'h10C0_0000, 32'h10F8_0000, 32'h2000_0000, 32'h4000_0000};

    logic clk96 = 0, clk48 = 0, clk74 = 0;
    initial forever begin
        #(PERIOD_96 / 2) clk96 = 1;
        clk48 = ~clk48;
        #(PERIOD_96 / 2) clk96 = 0;
    end
    always #(PERIOD_74 / 2) clk74 = ~clk74;

    // ---- Bridge: the host's, and one word of the bench's own (Reset Core) between its words ----
    wire [31:0] h_addr, h_wdata, rd_data, cmd_rd_data, ld_rd_data;
    wire        h_wr, bridge_rd;
    logic        ov = 0;
    logic [31:0] ov_addr = 0, ov_data = 0;
    wire  [31:0] bridge_addr    = ov ? ov_addr : h_addr;
    wire         bridge_wr      = ov | h_wr;
    wire  [31:0] bridge_wr_data = ov ? ov_data : h_wdata;
    assign rd_data = h_addr[31:24] == 8'hF8 ? cmd_rd_data : ld_rd_data;

    host_bfm #(.POLL_CLKS(200), .LATENCY_CLKS(2000)) host (
        .clk(clk74), .bridge_addr(h_addr), .bridge_wr(h_wr), .bridge_wr_data(h_wdata),
        .bridge_rd(bridge_rd), .bridge_rd_data(rd_data));

    // ---- core_bridge_cmd.v, with the target ports as core_top.v muxes them ----
    wire        cf_ready, cf_busy, cf_read, t_ack, t_done;
    wire  [2:0] t_err;
    wire [31:0] cf_off, cf_br, cf_len;
    wire        rs_busy, rs_cmd, rs_write;
    wire [31:0] ld_addr, ld_wr_data;
    wire        ld_wr, rg_own, rg_req, rg_we;
    wire [22:0] rg_addr;
    wire [15:0] rg_wdata;
    wire  [7:0] progress;
    logic       ss_asking = 0, rg_ack = 0;
    logic [15:0] rg_rdata = 0;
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

    // ---- DUTs ----
    logic ac = 0;       // dataslot_allcomplete of core_bridge_cmd.v, driven by the bench

    localparam int TO = 300000;     // the header's time limit, in clocks of clk_74a, in place of the 2 s
    cart_file #(.HDR_TIMEOUT(TO)) cf (
        .clk_74a(clk74), .CLK_96M(clk96), .dataslot_allcomplete(ac), .ready(cf_ready), .busy(cf_busy),
        .target_read(cf_read), .target_offset(cf_off), .target_bridge(cf_br), .target_length(cf_len),
        .target_done(t_done), .target_err(t_err), .other_busy(rs_busy | t_ack), .hold(rs_busy),
        .bridge_addr, .bridge_wr, .bridge_rd, .bridge_wr_data, .ld_addr, .ld_wr, .ld_wr_data,
        .ss_asking(ss_asking), .quiet(1'b1), .bk_own(rg_own), .bk_req(rg_req), .bk_we(rg_we), .bk_addr(rg_addr), .bk_wdata(rg_wdata), .bk_ack(rg_ack), .bk_rdata(rg_rdata),
        .progress
    );
    // The default, for the one check that the limit is 2 s or less
    cart_file cf_default (.clk_74a(1'b0), .CLK_96M(1'b0), .dataslot_allcomplete(1'b0), .target_done(1'b1), .target_err(3'd0),
        .other_busy(1'b0), .hold(1'b0), .bridge_addr(32'd0), .bridge_wr(1'b0), .bridge_rd(1'b0), .bridge_wr_data(32'd0),
        .ss_asking(1'b0), .quiet(1'b1), .bk_ack(1'b0), .bk_rdata(16'd0));

    wire        ioctl_download, ioctl_wr, apf_core_reset;
    wire  [7:0] ioctl_index;
    wire [31:0] cfg;
    wire [63:0] st_w;
    wire [23:0] v2o, v2m;
    wire [26:0] ioctl_addr;
    wire [15:0] ioctl_dout, save_dout;
    wire [14:0] sram_addr;
    wire [11:0] memcard_addr;
    wire        bk_req, bk_we, memcard_wr;
    logic       bk_ack = 0;
    logic [15:0] sram_q = 0, card_q = 0;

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

    // The saves the loader reads back: the mux's handshake to CRAM0 at the worst of 40 clocks, and port B of memcard.v
    logic [15:0] bak [0:32767];
    logic [15:0] card [0:4095];
    int          bk_t = 0;
    always @(posedge clk96) begin
        bk_t <= bk_req != bk_ack ? bk_t + 1 : 0;
        if (bk_req != bk_ack && bk_t == 39) begin
            if (bk_we) bak[sram_addr] = save_dout;
            sram_q <= bak[sram_addr];
            bk_ack <= bk_req;
        end
    end
    always @(posedge clk48) begin
        if (memcard_wr) card[memcard_addr] = save_dout;
        card_q <= card[memcard_addr];
    end

    // ---- Records and monitors ----
    typedef struct packed { logic [7:0] idx; logic [26:0] addr; logic [15:0] data; } wr_t;
    typedef struct packed { logic [31:0] cfg; logic [63:0] status; logic [23:0] v2o, v2m; } set_t;
    wr_t  rec[$], rec_ref[$], rec_small[$], rec_k[$];
    set_t set_ref;
    int   errors = 0, tests = 0, checks = 0, max_blocks = 0, ring_ops = 0;
    string test = "";

    function automatic void fail(input string msg);
        $display("FAIL %s: %s", test, msg);
        errors++;
        if (errors >= 40) $fatal(1, "40 failures, stopping");
    endfunction

    function automatic void check(input bit ok, input string msg);
        checks++;
        if (!ok) fail(msg);
    endfunction

    always @(posedge clk48) if (ioctl_wr) rec.push_back('{ioctl_index, ioctl_addr, ioctl_dout});

    // The loader's ring never holds more than three blocks: the pace of cart_file is one it can always drain
    always @(posedge clk96) begin
        int d;
        d = (dut.blocks - dut.blocks_rd) & 4'hF;
        if (d > max_blocks) max_blocks = d;
        if (d > 3) fail($sformatf("the loader's ring holds %0d blocks", d));
    end

    // The two owners of the target commands never overlap, whoever the host serves first
    logic cf_read_d = 0, rs_write_d = 0;
    int   rs_writes = 0;
    always @(posedge clk74) begin
        cf_read_d  <= cf_read;
        rs_write_d <= rs_write;
        if (cf_read & ~cf_read_d & rs_cmd) fail("a read command started while Reset Core's save held the ports");
        if (rs_write & ~rs_write_d) begin
            rs_writes++;
            if (cf_busy) fail("Reset Core's save started while cart_file held the ports");
        end
        if (ac && cf_ready && cf_busy) fail("ready with a command in flight");
    end

    realtime t_ready_rise = 0;
    always @(posedge cf_ready) t_ready_rise = $realtime;

    // ---- The ring in CRAM0, as the mux's backup port gives it ----
    logic [15:0] psram [int];
    int  rg_t = 0, rg_gap = 0;
    bit  rg_busy = 0;
    logic rg_own_d = 0;
    always @(posedge clk96) begin
        rg_ack  <= 0;
        rg_own_d <= rg_own;
        if (rg_own && !rg_own_d && ss_asking) fail("the port was taken while ss_core was asking");
        if (rg_req && !rg_own) fail("a request without the port");
        if (rg_gap > 0) begin
            rg_gap--;
            if (rg_gap == 0 && rg_req) fail("rg_req still high the second clock after the ack");
        end else if (rg_busy) begin
            if (!rg_req) begin fail("rg_req dropped before the ack"); rg_busy = 0; end
            else if (rg_t == 0) begin
                ring_ops++;
                if (rg_addr < 23'h6A0000 || rg_addr >= 23'h7A0000) fail($sformatf("ring access at word %h, outside the free area", rg_addr));
                if (rg_we) psram[rg_addr] = rg_wdata;
                else begin
                    if (!psram.exists(rg_addr)) fail($sformatf("ring word %h read before it was written", rg_addr));
                    else rg_rdata <= psram[rg_addr];
                end
                rg_ack <= 1;
                rg_busy = 0;
                rg_gap = 2;
            end else rg_t--;
        end else if (rg_req) begin
            rg_busy = 1;
            rg_t = 4 + $urandom % 30;
        end
        // The ring is the loader's chip while P is written: no access while the loader emits, and none while Reset Core's
        // save runs unless a piece is in flight (its words still have to reach the ring)
        if (rg_req && cf.stage == 4'd2 && dut.st != 2'd0) fail("a ring access while the loader was writing P");
    end
    // No new ring operation starts during Reset Core's save, but for the pieces the host is still answering
    logic mreq_d = 0, rsb_d = 0, infl_d = 0;
    always @(posedge clk74) begin
        mreq_d <= cf.mz_mreq;
        rsb_d  <= rs_busy;
        infl_d <= cf.mz.inflight;
        if (cf.mz_mreq && !mreq_d && rs_busy && rsb_d && !infl_d) fail("a ring access started during Reset Core's save");
    end

    // ---- Helpers ----
    task automatic begin_test(input string name);
        test = name;
        tests++;
    endtask

    task automatic read_bin(input string path, output logic [7:0] q[$]);
        int fd = $fopen(path, "rb");
        int c;
        q = {};
        if (fd == 0) return;    // a region the game does not have
        while ((c = $fgetc(fd)) != -1) q.push_back(8'(c));
        $fclose(fd);
    endtask

    // A game loaded as Darksoft slots: each region's file at its window of the bridge, as the host writes it, and the
    // settings the game list would write
    task automatic darksoft(input string dir, input bit sets = 0);
        logic [7:0] q[$];
        if (sets) begin
            host.bfm.write32(32'hF000_030C, 1);
            host.bfm.write32(32'hF000_0310, 32'h200000);
            host.bfm.write32(32'hF000_0314, 32'h1FFFFF);
            host.bfm.write32(32'hF000_0400, 1);
            host.bfm.write32(32'hF000_0408, 1);
        end
        for (int r = 0; r < 5; r++) begin
            read_bin($sformatf("%s/%s.bin", dir, RN[r]), q);
            for (int i = 0; i < q.size(); i += 4)
                host.bfm.write32(RB[r] + 32'(i), {q[i], q[i + 1], q[i + 2], q[i + 3]});
        end
    endtask

    function automatic int region_size(input string dir, input int r);
        int fd = $fopen($sformatf("%s/%s.bin", dir, RN[r]), "rb");
        int n = 0;
        if (fd == 0) return 0;
        void'($fseek(fd, 0, 2));
        n = $ftell(fd);
        $fclose(fd);
        return n;
    endfunction

    function automatic int words_of(input string dir);
        int n = 0;
        for (int r = 0; r < 5; r++) n += region_size(dir, r) / 2;
        return n;
    endfunction

    // The host drops allcomplete, names slot 0's file, and the bench starts a new record
    task automatic restart(input string slot0);
        // The settings a game list entry writes go back to zero, so that a load shows its own
        foreach (SETREGS[i]) host.bfm.write32(32'hF000_0000 + 32'(SETREGS[i]), 0);
        ac = 0;
        ss_asking = 0;
        repeat (60) @(posedge clk74);
        repeat (20) @(posedge clk96);
        rec = {};
        host.slot_file[0] = slot0;
        host.fail_next = 0;
    endtask

    realtime t_go, t_load;
    // Allcomplete up, and the core out of reset within max_clk (0 if it stays in); a tail for the last words
    task automatic go(input int max_clk, output bit out);
        int n = 0;
        out = 0;
        check(apf_core_reset === 1'b1, "the core was not in reset before the load");
        t_go = $realtime;
        ac = 1;
        while (n < max_clk && !out) begin
            @(posedge clk74);
            n++;
            out = !apf_core_reset;
        end
        t_load = $realtime - t_go;
        if (out) repeat (10000) @(posedge clk96);
    endtask

    function automatic set_t settings();
        return '{cfg, st_w, v2o, v2m};
    endfunction

    // The words of two loads are the same set: the regions come in another order
    task automatic compare(input wr_t a[$], input wr_t b[$], input string what);
        int bad = 0;
        wr_t x[$], y[$];
        x = a; y = b;
        x.sort();
        y.sort();
        check(x.size() == y.size() && x.size() > 0, $sformatf("%s: %0d words against %0d", what, x.size(), y.size()));
        for (int i = 0; i < x.size() && i < y.size() && bad < 3; i++)
            if (x[i] !== y[i]) begin
                bad++;
                fail($sformatf("%s: word %0d is idx %0d addr %h data %h, expected idx %0d addr %h data %h", what, i,
                               x[i].idx, x[i].addr, x[i].data, y[i].idx, y[i].addr, y[i].data));
            end
        checks++;
    endtask

    // The header's bytes of a file of the bench, and the commands a good load of it must make: the header, then the
    // regions P, V1, V2, C, S, M, a stream in pieces of 512 KB to the window, a raw region in one read
    logic [7:0] hb [0:1023];
    function automatic int le32(input int at);
        return {hb[at + 3], hb[at + 2], hb[at + 1], hb[at]};
    endfunction

    task automatic read_hdr(input string path);
        int fd = $fopen({".", path}, "rb");
        check(fd != 0, {"cannot open ", path});
        void'($fread(hb, fd));
        $fclose(fd);
    endtask

    typedef struct { int off, addr, len; } exp_t;
    exp_t plan[$];
    task automatic make_plan(input string path);
        int sz[6], stv[6], off[6], pos = 4096, base[6] = '{32'h1000_0000, 32'h10C0_0000, 32'h10F8_0000, 32'h2000_0000, 0, 32'h4000_0000};
        int ord[6] = '{0, 3, 4, 5, 1, 2};
        bit mlz, merged;
        exp_t e;
        read_hdr(path);
        mlz = hb[0] == "M";
        for (int i = 0; i < 6; i++) begin
            sz[i] = le32(4 + 4 * i);
            stv[i] = mlz ? le32(520 + 4 * i) : sz[i];
            off[i] = pos;
            pos += mlz ? (stv[i] + 511) / 512 * 512 : sz[i];
        end
        base[4] = base[3] + sz[3];
        merged = mlz && !(stv[3] == sz[3] && stv[4] == sz[4]);
        plan = {};
        e.off = 0; e.addr = 32'h8000_0000; e.len = 1024;
        plan.push_back(e);
        foreach (ord[k]) begin
            int i = ord[k];
            if (i == 4 && merged) continue;
            if (sz[i] == 0 && !(i == 3 && merged && sz[4] != 0)) continue;
            if (mlz && (i == 3 ? merged : stv[i] != sz[i])) begin
                int t = (stv[i] + 511) / 512 * 512;
                for (int a = 0; a < t; a += 512 * 1024) begin
                    e.off = off[i] + a; e.addr = 32'h3000_0000 + (a % (2 * 1024 * 1024)); e.len = t - a < 512 * 1024 ? t - a : 512 * 1024;
                    plan.push_back(e);
                end
            end else begin
                e.off = off[i]; e.addr = base[i]; e.len = sz[i];
                plan.push_back(e);
            end
        end
    endtask

    // The commands of one load of a file, from the log's entry n0 on: the plan's, nothing else but Reset Core's saves
    task automatic check_plan(input int n0, input string path, input int saves = 0);
        host_bfm_pkg::cmd_t c;
        int n = n0, ns = 0;
        make_plan(path);
        foreach (plan[i]) begin
            while (n < host.log_q.size() && host.log_q[n].cmd == 16'h0184) begin n++; ns++; end
            check(n < host.log_q.size(), $sformatf("%s: command %0d missing", path, i));
            if (n < host.log_q.size()) begin
                c = host.log_q[n];
                check(c.cmd == 16'h0180 && c.id == 0 && c.offset == plan[i].off && c.addr == plan[i].addr && c.len == plan[i].len && c.err == 0,
                      $sformatf("%s: command %0d is cmd %h offset %0d addr %h len %0d err %0d, expected offset %0d addr %h len %0d", path, i,
                                c.cmd, c.offset, c.addr, c.len, c.err, plan[i].off, plan[i].addr, plan[i].len));
            end
            n++;
        end
        while (n < host.log_q.size() && host.log_q[n].cmd == 16'h0184) begin n++; ns++; end
        check(n == host.log_q.size(), $sformatf("%s: %0d commands, %0d expected", path, host.log_q.size() - n0, plan.size()));
        check(ns == saves, $sformatf("%s: %0d saves, %0d expected", path, ns, saves));
    endtask

    // Commands one at a time, in the order of the log
    task automatic check_serial(input int n0);
        for (int i = n0 + 1; i < host.log_q.size(); i++)
            check(host.log_q[i].t_busy >= host.log_q[i - 1].t_done,
                  $sformatf("command %0d (%h) began before command %0d ended", i, host.log_q[i].cmd, i - 1));
    endtask

    // ---- Tests ----

    // A game as its Darksoft slots, as a .neo and as an .mlz ends in the same words and the same settings
    task automatic test_three_ways(input string name, input string dir, input string neo, input string mlz, input bit sets,
                                   input bit streams);
        int n0, ops0;
        bit out;
        realtime t_ds, t_neo, t_mlz;
        begin_test({"test_three_ways ", name});
        restart("/t/json.json");
        darksoft(dir, sets);
        go(3 * HOLD, out);
        t_ds = t_load;
        check(out, "the Darksoft load did not leave reset");
        rec_ref = rec;
        set_ref = settings();
        check(rec_ref.size() == words_of(dir) && rec_ref.size() > 0, $sformatf("%0d words in the Darksoft stream, %0d expected", rec_ref.size(), words_of(dir)));
        if (sets) check(set_ref.v2o == 24'h200000 && set_ref.v2m == 24'h1FFFFF, "the settings of the Darksoft run did not take");

        restart(neo);
        n0 = host.log_q.size();
        go(90_000_000, out);
        t_neo = t_load;
        check(out, "the .neo load did not leave reset");
        compare(rec, rec_ref, {name, ".neo against its Darksoft slots"});
        if (sets) check(settings() === set_ref, ".neo: settings are not the Darksoft run's");
        check_plan(n0, neo);
        check_serial(n0);

        restart(mlz);
        n0 = host.log_q.size();
        ops0 = ring_ops;
        go(90_000_000, out);
        t_mlz = t_load;
        check(out, "the .mlz load did not leave reset");
        compare(rec, rec_ref, {name, ".mlz against its Darksoft slots"});
        if (sets) check(settings() === set_ref, ".mlz: settings are not the Darksoft run's");
        check_plan(n0, mlz);
        check_serial(n0);
        if (streams) check(ring_ops > ops0 && rg_own === 1'b0, "no stream went through the ring, or the port was not given back");
        $display("cartneo: %s: %0d words; load time Darksoft %0.1f ms, .neo %0.1f ms, .mlz %0.1f ms; progress %0d",
                 name, rec_ref.size(), t_ds / 1e6, t_neo / 1e6, t_mlz / 1e6, progress);
        check(progress == 255, "progress did not reach 255");
    endtask

    // A JSON in slot 0 (the Darksoft way, and a header that cannot be read): one command, the slots as loaded, no swap
    task automatic test_json();
        int n0;
        bit out;
        begin_test("test_json");
        restart("/t/small.neo");
        go(3_000_000, out);
        check(out, "small.neo did not leave reset");
        rec_small = rec;

        restart("/t/json.json");
        n0 = host.log_q.size();
        darksoft("s");
        go(3 * HOLD, out);
        check(out, "a JSON in slot 0 did not leave reset");
        check(host.log_q.size() == n0 + 1 && host.log_q[n0].len == 1024 && host.log_q[n0].addr == 32'h8000_0000,
              $sformatf("%0d commands for a JSON", host.log_q.size() - n0));
        compare(rec, rec_small, "JSON in slot 0, the Darksoft slots as loaded");

        restart("/t/small.neo");
        host.fail_next = 1;
        n0 = host.log_q.size();
        darksoft("s");
        go(3 * HOLD, out);
        check(out && host.log_q.size() == n0 + 1 && host.log_q[n0].err == 1, "a header read that fails did not leave the core to start as before");
        compare(rec, rec_small, "the Darksoft slots after a header that fails");
    endtask

    // A host that never answers the header: the Darksoft slots start, within the time limit and not before it
    task automatic test_no_answer();
        int n0, n = 0;
        bit out;
        begin_test("test_no_answer");
        check(cf_default.HDR_TIMEOUT <= 150_000_000, $sformatf("the default limit is %0d clocks", cf_default.HDR_TIMEOUT));
        restart("/t/json.json");
        darksoft("s");
        host.latency_clks = 5_000_000;
        n0 = host.log_q.size();
        t_go = $realtime;
        ac = 1;
        while (n < 2 * TO + 200_000 && apf_core_reset !== 1'b0) begin @(posedge clk74); n++; end
        host.latency_clks = 2000;
        check(apf_core_reset === 1'b0, "the core did not start without an answer to the header");
        check(n > TO, "the core started before the time limit");
        compare(rec, rec_small, "the Darksoft slots after a header with no answer");
        // let the host finish the late answer before the next test
        while (host.log_q.size() == n0) @(posedge clk74);
        repeat (1000) @(posedge clk74);
    endtask

    // A game with no M, no P or no C stays in reset
    task automatic test_missing();
        int n0;
        bit out;
        begin_test("test_missing");
        restart("/t/json.json");
        darksoft("s");
        go(3 * HOLD, out);
        check(out, "a complete Darksoft game did not start");
        foreach (RN[r]) begin
            if (RN[r] != "P" && RN[r] != "M" && RN[r] != "C") continue;
            restart("/t/json.json");
            for (int q = 0; q < 5; q++) if (q != r) begin
                logic [7:0] d[$];
                read_bin($sformatf("s/%s.bin", RN[q]), d);
                for (int i = 0; i < d.size(); i += 4) host.bfm.write32(RB[q] + 32'(i), {d[i], d[i + 1], d[i + 2], d[i + 3]});
            end
            ac = 1;
            repeat (3 * HOLD) @(posedge clk74);
            check(apf_core_reset === 1'b1 && !cf_ready, $sformatf("a game without %s left reset", RN[r]));
        end
    endtask

    // P of 9 MB is one command, with the right length and address (the host does not send the data); with nothing else
    // loaded, the core stays in reset
    task automatic test_large_p();
        int n0;
        begin_test("test_large_p");
        restart("/t/p9.neo");
        host.no_data = 1;
        n0 = host.log_q.size();
        ac = 1;
        repeat (3 * HOLD) @(posedge clk74);
        host.no_data = 0;
        check(host.log_q.size() == n0 + 2, $sformatf("%0d commands", host.log_q.size() - n0));
        if (host.log_q.size() == n0 + 2)
            check(host.log_q[n0 + 1].addr == 32'h1000_0000 && host.log_q[n0 + 1].len == 9 * 1024 * 1024 && host.log_q[n0 + 1].offset == 4096
                  && host.log_q[n0 + 1].err == 0,
                  $sformatf("P: addr %h len %0d offset %0d", host.log_q[n0 + 1].addr, host.log_q[n0 + 1].len, host.log_q[n0 + 1].offset));
        check(apf_core_reset === 1'b1 && !cf_ready, "a game with a P and nothing else left reset");
    endtask

    // The console stays in reset, with no more commands than the failure itself
    task automatic expect_refused(input string what, input int n0, input int ncmd);
        repeat (3 * HOLD) @(posedge clk74);
        check(host.log_q.size() == n0 + ncmd, $sformatf("%s: %0d commands, %0d expected", what, host.log_q.size() - n0, ncmd));
        check(!cf_ready && apf_core_reset === 1'b1, $sformatf("%s: the console left reset", what));
    endtask

    task automatic test_refused();
        int n0;
        bit out;
        string lim [8] = '{"limp.neo", "lims.neo", "limm.neo", "limv1.neo", "limv2.neo", "limc.neo", "limv12.neo", "limv12.mlz"};
        begin_test("test_refused");
        foreach (lim[i]) begin
            restart($sformatf("/t/%s", lim[i]));
            n0 = host.log_q.size();
            ac = 1;
            expect_refused(lim[i], n0, 1);
        end
        // A read that answers an error, in each region, of a .neo and of an .mlz (a piece of a stream is a read too)
        foreach (RN[k]) begin
            restart("/t/small.neo");
            n0 = host.log_q.size();
            ac = 1;
            while (host.log_q.size() < n0 + k + 1) @(posedge clk74);
            host.fail_next = 1;
            expect_refused($sformatf("error on region %0d", k), n0, k + 2);
            host.fail_next = 0;
        end
        for (int k = 1; k <= 5; k++) begin
            restart("/t/k.mlz");
            n0 = host.log_q.size();
            ac = 1;
            while (host.log_q.size() < n0 + k) @(posedge clk74);
            host.fail_next = 1;
            expect_refused($sformatf("k.mlz, error on command %0d", k), n0, k + 1);
            host.fail_next = 0;
        end
        // A file cut short, inside a region: C is the third read
        restart("/t/cut.neo");
        n0 = host.log_q.size();
        ac = 1;
        expect_refused("cut.neo", n0, 4);
        restart("/t/cutk.mlz");
        n0 = host.log_q.size();
        ac = 1;
        repeat (3 * HOLD) @(posedge clk74);
        check(!cf_ready && apf_core_reset === 1'b1, "cutk.mlz: the console left reset");
        // A stream that is not LZMA, a file with no block, a stored size that cannot be
        restart("/t/junkk.mlz");
        n0 = host.log_q.size();
        ac = 1;
        repeat (3 * HOLD) @(posedge clk74);
        check(!cf_ready && apf_core_reset === 1'b1, "junkk.mlz: the console left reset");
        restart("/t/nob.mlz");
        n0 = host.log_q.size();
        ac = 1;
        expect_refused("nob.mlz", n0, 1);
        // A reload takes the core out of a refusal
        restart("/t/small.neo");
        go(3_000_000, out);
        check(out, "a good file after a refusal did not leave reset");
        compare(rec, rec_small, "small.neo after refusals");
    endtask

    // A region of size 0 is skipped
    task automatic test_zero_region();
        int n0;
        bit out;
        begin_test("test_zero_region");
        restart("/t/json.json");
        darksoft("z");
        go(3 * HOLD, out);
        check(out && rec.size() == words_of("z") && rec.size() > 0, $sformatf("Darksoft z: %0d words", rec.size()));
        rec_ref = rec;
        restart("/t/zero.neo");
        n0 = host.log_q.size();
        go(3_000_000, out);
        check(out, "zero.neo did not leave reset");
        compare(rec, rec_ref, "zero.neo against its Darksoft slots");
        check_plan(n0, "/t/zero.neo");
    endtask

    // Reset Core pressed in the menu in the middle of a region and while the next is wanted. want: a sign that the
    // region is in; for a stream, the first piece of the stream of its stage
    task automatic test_reset_core(input string file, input string dir, input int stage, input bit raw);
        int n0, w0;
        bit out;
        restart(file);
        n0 = host.log_q.size();
        w0 = rs_writes;
        ac = 1;
        while (!(cf_busy && cf.stage == 4'(stage) && (raw ? cf_br[31:28] != 4'h3 : cf_br[31:28] == 4'h3))) @(posedge clk74);
        repeat (20_000) @(posedge clk74);
        // one clock of the bench's own word, right after the host's last strobe
        @(posedge clk74 iff h_wr);
        @(posedge clk74);
        #1 ov = 1; ov_addr = REG_CORE_RESET_ADDR; ov_data = 1;
        @(posedge clk74);
        #1 ov = 0;
        out = 0;
        for (int n = 0; n < 40_000_000 && !out; n++) begin
            @(posedge clk74);
            out = !apf_core_reset && rs_writes != w0;
        end
        check(out, $sformatf("%s, stage %0d: the core did not leave reset after Reset Core", file, stage));
        repeat (10000) @(posedge clk96);
        check(rs_writes - w0 == 2, $sformatf("%s, stage %0d: %0d saves written", file, stage, rs_writes - w0));
        compare(rec, rec_k, $sformatf("Reset Core during stage %0d of %s", stage, file));
        check_plan(n0, file, 2);
        check_serial(n0);
    endtask

    task automatic test_reset_core_all();
        bit out;
        begin_test("test_reset_core");
        restart("/t/k.neo");
        go(30_000_000, out);
        check(out, "k.neo did not leave reset");
        rec_k = rec;
        test_reset_core("/t/k.neo", "k", 2, 1);     // P
        test_reset_core("/t/k.neo", "k", 5, 1);     // C
        test_reset_core("/t/k.mlz", "k", 2, 0);     // the stream of P, the loader's own chip
        test_reset_core("/t/k.mlz", "k", 5, 0);     // the stream of C
    endtask

    // allcomplete and done are high from the load before: neither is an answer to the next command
    task automatic test_done_stale();
        int n0;
        bit out;
        begin_test("test_done_stale");
        restart("/t/small.neo");
        n0 = host.log_q.size();
        check(t_done === 1'b1, "done is not high between loads: this test sees nothing");
        go(3_000_000, out);
        check(out, "no load");
        compare(rec, rec_small, "second load, done high at the start");
        check_plan(n0, "/t/small.neo");
        check_serial(n0);
        check(t_ready_rise >= host.log_q[host.log_q.size() - 1].t_done, "ready rose before the last command ended");
    endtask

    // A save written by the host while a .neo is loaded is not byte swapped on its way to the loader; C is
    task automatic test_save_window();
        bit out;
        begin_test("test_save_window");
        restart("/t/small.neo");
        go(3_000_000, out);
        check(out, "small.neo did not leave reset");
        #1 ov = 1; ov_addr = 32'h6000_0010; ov_data = 32'h1122_3344;
        #1 check(ld_wr_data === 32'h1122_3344 && ld_wr && ld_addr == 32'h6000_0010, "a save word was changed on its way to the loader");
        @(posedge clk74);
        #1 ov_addr = 32'h4000_0010;
        #1 check(ld_wr_data === 32'h1133_2244, "a word of C was not swapped");
        @(posedge clk74);
        #1 ov = 0;
    endtask

    // ss_core asks for the port while a stream starts: the stream waits, and goes on when it is free
    task automatic test_ss_asking();
        int n0;
        bit out;
        begin_test("test_ss_asking");
        restart("/t/k.mlz");
        ss_asking = 1;
        n0 = host.log_q.size();
        ac = 1;
        repeat (2_000_000) @(posedge clk74);
        check(!rg_own && !rg_req, "the port was taken while ss_core was asking");
        check(apf_core_reset === 1'b1, "left reset while the port was not free");
        ss_asking = 0;
        out = 0;
        for (int n = 0; n < 30_000_000 && !out; n++) begin @(posedge clk74); out = !apf_core_reset; end
        check(out, "the stream did not go on once ss_core stopped asking");
        repeat (10000) @(posedge clk96);
        compare(rec, rec_k, "k.mlz after ss_core held the port");
        check(!rg_own, "the port was not given back");
    endtask

    // A .neo with no block: the settings come from its header, as q.txt says (prepare.py). The files are headers alone,
    // so the first region's read fails and the core stays in reset: the settings are written before it
    task automatic test_header_settings();
        int fd, n, code, rows;
        int unsigned reg_, val;
        int unsigned regs[$], vals[$];
        string file;
        set_t want, got;
        begin_test("test_header_settings");
        fd = $fopen("q.txt", "r");
        rows = 0;
        while ($fscanf(fd, "%s %d", file, n) == 2) begin
            regs = {}; vals = {};
            for (int i = 0; i < n; i++) begin
                code = $fscanf(fd, "%h %h", reg_, val);
                regs.push_back(reg_); vals.push_back(val);
            end
            restart(file);
            foreach (regs[i]) host.bfm.write32(32'hF000_0000 + regs[i], vals[i]);
            repeat (20) @(posedge clk96);
            want = settings();
            restart(file);
            ac = 1;
            repeat (3 * HOLD) @(posedge clk74);
            // Bits 0 and 14 of status are load and reset state, not settings: this run loads the file, the want run does not
            got = settings();
            got.status[14] = want.status[14];
            got.status[0] = want.status[0];
            check(got === want, $sformatf("%s: cfg %h v2 %h/%h, expected %h %h/%h", file, cfg, v2o, v2m,
                                                 want.cfg, want.v2o, want.v2m));
            rows++;
        end
        $fclose(fd);
        check(rows > 25, "q.txt was not read");
    endtask

    // ---- Sequence ----
    initial begin
        for (int i = 0; i < 32768; i++) bak[i] = 0;
        for (int i = 0; i < 4096; i++) card[i] = 0;
        fork host.serve_forever('{}); join_none
        repeat (100) @(posedge clk96);

        test_three_ways("g", "g", "/t/big.neo", "/t/big.mlz", 0, 0);
        test_three_ways("k", "k", "/t/k.neo", "/t/k.mlz", 1, 1);
        test_three_ways("w", "w", "/t/w.neo", "/t/w.mlz", 1, 1);
        test_three_ways("m", "m", "/t/m.neo", "/t/m.mlz", 1, 1);
        test_json();
        test_no_answer();
        test_missing();
        test_large_p();
        test_zero_region();
        test_refused();
        test_reset_core_all();
        test_done_stale();
        test_save_window();
        test_ss_asking();
        test_header_settings();

        if (errors != 0) $fatal(1, "%0d failures in %0d tests", errors, tests);
        $display("cartneo: %0d tests passed, %0d checks, at most %0d blocks in the loader's ring, %0d ring accesses", tests, checks, max_blocks, ring_ops);
        $finish;
    end

    initial begin
        #60s;
        $fatal(1, "timeout");
    end

endmodule
