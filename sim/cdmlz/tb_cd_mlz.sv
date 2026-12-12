// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// cd_host, cd_mlz, cd_pick, cd_fetch and cd_ring (with cd_ring_wr and tb_cd_ring.sv's SDRAM model) on a compressed disc
// (cz high), wired as neogeo_pocket.sv and core_top.v wire them. prepare.py's discs come from mlz/plain.bin, which this
// bench reads to know every sector: disc.mlcd (data 0-519 in groups of 16: groups 4 and 5 stored raw, group 6 an LZMA
// stream of two legs, the rest LZMA of one leg; audio 520-546 with zero, sine-coded and raw sectors), d513.mlcd (a data
// track of 513 sectors) and bad.mlcd (the streams of groups 2 and 3 damaged). Each request's 1,176 streamed words are compared: an
// audio sector word for word; a data sector's words 6 to 1,031 with plain.bin's, and its other words with 0 in an LZMA
// group or with plain.bin's in a raw one. Data always comes from the ring and audio from cd_fetch, each stream's source
// checked.
//
// Fast Loading off:
// test_sequential        every sector in order, across the index's block boundary at 512, to the last
// test_random_seeks      300 sectors at random, so the index block changes back and forth
// test_reset_mid_decode  nRESET while cd_host decodes an audio sector: the next request still gets the right words
// Fast Loading on:
// test_turbo_sequential  every sector in order: 520 from the ring, then 27 from cd_fetch
// test_turbo_switches    40 runs of 6 data then 3 audio sectors, then 200 sectors at random; then 15 runs and 60 with
//                        Fast Loading off. A leg overwrites the bank's sector slots: cd_fetch must not stream what it held
// test_turbo_data_end    the data track's last sectors, whose group is short, and back from audio
// test_data_end_513      d513.mlcd: the last three data sectors, the last a group alone, the first audio sector, back
// test_bad_group         bad.mlcd: a request in group 2 (a distance before the start) gets fetch_err, again when asked
//                        again, and so does one in group 3 (a stream that wants a third leg); the groups around read right
// test_freeze_mid_group  a save state during the two-leg group, three times: ss_busy rising while cd_mlz writes the
//                        chunk, while a leg is at the host, and the release on the very clock fr_done answers. The
//                        bench plays the save as core_top.v and the netlist do: s_reset falls 3,000 clocks before
//                        ss_busy; from ss_busy the clock of cd_ring, cd_pick and cd_fetch stops, fr_req is held and
//                        the SDRAM takes no write; one clock of resync after the release. The waiting request then
//                        streams the right words, fetch_err never rises and req_done toggles once. cd_host must end
//                        the dropped read with fr_err low: the ring forgets the read on the release's clock, so an
//                        error there would not reach fetch_err in this model, and the bench checks fr_err itself
// The bench prints the worst time from a group's fr_req to its fr_done, which must be 35 ms at most.
// +only=NAME runs one test alone (the mutation checks use it: the whole bench takes hours).
`timescale 1ns/1ps
module tb_cd_mlz;
    import host_bfm_pkg::*;

    localparam real PERIOD_74 = 13.468;
    localparam real PERIOD_48 = 20.689;
    localparam int  SECTOR = 2352;
    localparam string DIR = "/Assets/ngcd/common/mlz/";
    int DATA_SECTORS = 520;         // of the disc in use

    logic clk74 = 0, clk48 = 0;
    always #(PERIOD_74 / 2) clk74 = ~clk74;
    always #(PERIOD_48 / 2) clk48 = ~clk48;

    // ---- A save state's freeze, as core_top.v:608-614 and the netlist make it ----
    logic ss_busy = 0, ss_busy_d = 0, s_reset = 1, gate = 0, fr_req_held = 0;
    wire  fr_req;
    always @(negedge clk48) gate = ss_busy;
    wire  clk48g = clk48 & ~gate;       // cd_ring, cd_pick and cd_fetch: frozen from the clock ss_busy is high
    always @(posedge clk48) begin
        ss_busy_d <= ss_busy;
        if (!ss_busy && !ss_busy_d) fr_req_held <= fr_req;
    end
    wire  fr_req_host = ss_busy | ss_busy_d ? fr_req_held : fr_req;
    wire  resync = ss_busy_d & ~ss_busy;

    // ---- Bridge, host, core_bridge_cmd.v ----
    wire [31:0] bridge_addr, bridge_wr_data, cmd_rd_data, host_rd_data;
    wire        bridge_wr, bridge_rd;
    wire [31:0] bridge_rd_data = bridge_addr[31:24] == 8'hF8 ? cmd_rd_data :
                                 bridge_addr[31:24] == 8'h71 ? host_rd_data : 32'h0;

    host_bfm #(.POLL_CLKS(200), .LATENCY_CLKS(2000)) host (
        .clk(clk74), .bridge_addr, .bridge_wr, .bridge_wr_data, .bridge_rd, .bridge_rd_data);

    wire        t_read, t_write, t_getfile, t_openfile, t_ack, t_done;
    wire  [2:0] t_err;
    wire [15:0] t_id;
    wire [31:0] t_offset, t_addr, t_len, param_struct, resp_struct;

    core_bridge_cmd icb (
        .clk(clk74), .reset_n(),
        .bridge_endian_little(1'b0), .bridge_addr, .bridge_rd, .bridge_rd_data(cmd_rd_data),
        .bridge_wr, .bridge_wr_data,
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
        .target_dataslot_read(t_read), .target_dataslot_write(t_write),
        .target_dataslot_getfile(t_getfile), .target_dataslot_openfile(t_openfile),
        .target_dataslot_ack(t_ack), .target_dataslot_done(t_done), .target_dataslot_err(t_err),
        .target_dataslot_id(t_id), .target_dataslot_slotoffset(t_offset),
        .target_dataslot_bridgeaddr(t_addr), .target_dataslot_length(t_len),
        .target_buffer_param_struct(param_struct), .target_buffer_resp_struct(resp_struct),
        .datatable_addr(10'd0), .datatable_wren(1'b0), .datatable_data(32'd0), .datatable_q()
    );

    // ---- cd_host ----
    wire        fr_done, fr_err;
    wire [15:0] fr_slot;
    wire [31:0] fr_offset, fr_bridge, fr_len, bank_rd_q;
    wire [11:0] bank_rd_addr;
    logic [18:0] cz_ix = 0;     // from the .mlcd's header, as cd_mount gives it
    logic        cz = 1, disc_present = 1;
    wire  [23:0] fr_lba;
    wire         zd_req, zd_first, zd_done, zd_more, zd_err, zb_sel, zw_req, zw_done;
    wire  [11:0] zb_addr;
    wire  [18:0] zw_word;
    wire  [15:0] zw_data;

    cd_host chost (
        .clk_74a(clk74), .CLK_48M(clk48), .rst(1'b0),
        .target_dataslot_read(t_read), .target_dataslot_getfile(t_getfile), .target_dataslot_openfile(t_openfile),
        .target_dataslot_write(t_write),
        .target_dataslot_ack(t_ack), .target_dataslot_done(t_done), .target_dataslot_err(t_err),
        .target_dataslot_id(t_id), .target_dataslot_slotoffset(t_offset),
        .target_dataslot_bridgeaddr(t_addr), .target_dataslot_length(t_len),
        .target_buffer_param_struct(param_struct), .target_buffer_resp_struct(resp_struct),
        .bridge_addr, .bridge_wr, .bridge_wr_data, .bridge_rd, .bridge_rd_data(host_rd_data),
        .mr_req(1'b0), .mr_kind(2'd0), .mr_slot(16'd0), .mr_offset(32'd0), .mr_len(32'd0), .mr_bank_slot(2'd0),
        .mr_done(), .mr_err(), .rs_hold(1'b0), .rs_free(), .cz, .cz_ix,
        .fr_req(fr_req_host), .fr_slot, .fr_offset, .fr_bridge, .fr_len, .fr_done, .fr_err,
        .fr_lba, .zd_req, .zd_first, .zd_done, .zd_more, .zd_err, .zb_sel, .zb_addr,
        .ws_req(1'b0), .ws_done(), .ws_err(),
        .bank_rd_addr, .bank_rd_q, .bank_rd_addr_74(12'd0), .bank_rd_q_74(),
        .path_addr(8'd0), .path_wr(1'b0), .path_wdata(32'd0), .path_q()
    );

    cd_mlz zdec (
        .CLK_48M(clk48), .ss_busy,
        .zd_req, .zd_first, .zd_base(fr_bridge[19:1]), .zd_done, .zd_more, .zd_err,
        .zb_sel, .zb_addr, .zb_q(bank_rd_q), .zw_req, .zw_word, .zw_data, .zw_done,
        .s_reset, .s_dec(1'b0), .s_in_valid(1'b0), .s_in_end(1'b0), .s_out_ready(1'b0), .s_length(24'd0), .s_in_data(8'd0),
        .s_in_ready(), .s_out_valid(), .s_done(), .s_out_data());

    // ---- SDRAM: the ring's words, written through cd_ring_wr, read in bursts of 4 (sim/cd/tb_cd_ring.sv's model) ----
    localparam int RING_WORD = 'h200000, RING_WORDS = 602112 / 2;
    logic [15:0] sdram [0:RING_WORDS-1];
    wire        rw_valid;
    wire [24:0] rw_word;
    wire [15:0] rw_data;
    logic       rw_take = 0;

    cd_ring_wr ring_wr (
        .clk_74a(clk74), .bridge_wr, .bridge_addr, .bridge_wr_data,
        .CLK_96M(clk48), .rw_valid, .rw_word, .rw_data, .rw_take, .flush(ss_busy | ss_busy_d),
        .zw_req, .zw_word, .zw_data, .zw_done);

    // As pocket_mem_mux: the word is sampled on the clock before rw_take, and nothing is taken while the console is frozen,
    // when rw_take is a bit of a scan chain and follows the state's bits
    always @(posedge clk48) begin
        rw_take <= ss_busy ? 1'($urandom) : rw_valid && !rw_take;
        if (rw_valid && !rw_take && !ss_busy) sdram[int'(rw_word) - RING_WORD] <= rw_data;
    end

    wire        rr_req;
    wire [24:0] rr_word;
    logic       rr_done = 0;
    logic [63:0] rr_data = 0;
    initial forever begin
        @(rr_req);
        repeat ($urandom_range(3, 32)) @(posedge clk48);
        rr_data <= {sdram[rr_word - RING_WORD + 3], sdram[rr_word - RING_WORD + 2], sdram[rr_word - RING_WORD + 1],
                    sdram[rr_word - RING_WORD]};
        rr_done <= ~rr_done;
    end

    logic [31:0] file_bytes = 0;     // the plain disc's size, as cd_mount gives bin_sectors for an .mlcd

    // ---- DUT: cd_pick, cd_fetch and cd_ring wired as neogeo_pocket.sv wires them ----
    logic        nRESET = 0, turbo = 0, load = 0;
    logic [23:0] req_file_lba = 0;
    logic        req_audio = 0, req_valid = 0;
    wire         req_done, cd_dl_download, cd_dl_audio, cd_dl_wr, fetch_err;
    wire  [11:1] cd_dl_addr;
    wire  [15:0] cd_dl_data;
    wire         src, f_req_valid, r_req_valid, f_disc, r_disc;
    wire         f_req_done, r_req_done, f_fr_req, r_fr_req, f_fetch_err, r_fetch_err;
    wire  [15:0] f_fr_slot, r_fr_slot;
    wire  [31:0] f_fr_offset, r_fr_offset, r_fr_bridge, r_fr_len;
    wire   [2:0] fr_bank_slot;
    wire         f_dl_download, f_dl_audio, f_dl_wr, r_dl_download, r_dl_audio, r_dl_wr;
    wire  [11:1] f_dl_addr, r_dl_addr;
    wire  [15:0] f_dl_data, r_dl_data;

    cd_pick pick (
        .CLK_48M(clk48g), .load, .load_sel(turbo), .turbo, .cz, .disc_present,
        .req_valid, .req_audio, .f_req_done, .r_req_done, .fr_quiet(fr_done == fr_req),
        .sel(src), .f_req_valid, .r_req_valid, .f_disc, .r_disc);

    assign req_done  = f_req_done ^ r_req_done;
    assign fr_req    = f_fr_req ^ r_fr_req;
    assign fr_slot   = src ? r_fr_slot   : f_fr_slot;
    assign fr_offset = src ? r_fr_offset : f_fr_offset;
    assign fr_bridge = src ? r_fr_bridge : 32'h7000_0000 | {17'd0, fr_bank_slot, 12'd0};
    assign fr_len    = src ? r_fr_len    : 32'd2352;
    assign fetch_err = src ? r_fetch_err : f_fetch_err;
    assign {cd_dl_download, cd_dl_audio, cd_dl_wr, cd_dl_addr, cd_dl_data} = src ?
        {r_dl_download, r_dl_audio, r_dl_wr, r_dl_addr, r_dl_data} : {f_dl_download, f_dl_audio, f_dl_wr, f_dl_addr, f_dl_data};

    cd_fetch dut (
        .CLK_48M(clk48g), .nRESET, .disc_present(f_disc), .resync, .cz,
        .req_lba(req_file_lba), .req_audio, .req_file(7'd1), .req_file_lba, .req_valid(f_req_valid), .req_done(f_req_done),
        .fr_req(f_fr_req), .fr_slot(f_fr_slot), .fr_offset(f_fr_offset), .fr_bank_slot, .fr_done(fr_done ^ r_fr_req), .fr_err,
        .bank_rd_addr, .bank_rd_q,
        .cd_dl_download(f_dl_download), .cd_dl_audio(f_dl_audio), .cd_dl_wr(f_dl_wr), .cd_dl_addr(f_dl_addr), .cd_dl_data(f_dl_data),
        .cd_data_ready(1'b1), .cdda_ready(1'b1),
        .dbg_poll(1'b0), .dbg_fetch(),
        .fetch_err(f_fetch_err)
    );

    cd_ring ring (
        .CLK_48M(clk48g), .nRESET, .disc_present(r_disc), .resync, .file_bytes, .cz, .fr_lba,
        .req_lba(req_file_lba), .req_audio, .req_file(7'd1), .req_file_lba, .req_valid(r_req_valid), .req_done(r_req_done),
        .fr_req(r_fr_req), .fr_slot(r_fr_slot), .fr_offset(r_fr_offset), .fr_bridge(r_fr_bridge), .fr_len(r_fr_len),
        .fr_done(fr_done ^ f_fr_req), .fr_err,
        .rr_req, .rr_word, .rr_done, .rr_data,
        .cd_dl_download(r_dl_download), .cd_dl_audio(r_dl_audio), .cd_dl_wr(r_dl_wr), .cd_dl_addr(r_dl_addr), .cd_dl_data(r_dl_data),
        .cd_data_ready(1'b1), .cdda_ready(1'b1),
        .dbg_ring(),
        .fetch_err(r_fetch_err)
    );

    // Which source streamed each request
    int by_ring = 0, by_fetch = 0, wrong_src = 0;
    always @(posedge clk48) if (cd_dl_wr && cd_dl_addr == 0) begin
        if (src) by_ring <= by_ring + 1; else by_fetch <= by_fetch + 1;
        if (src != !req_audio) wrong_src <= wrong_src + 1;
    end

    // The worst group: from the ring's fr_req to its fr_done, outside the freeze tests
    realtime g_t0 = 0, g_worst = 0;
    logic    g_req = 0;
    bit      g_on = 0, timing = 1;
    always @(posedge clk48) begin
        g_req <= r_fr_req;
        if (r_fr_req != g_req) begin
            g_t0 = $realtime;
            g_on = 1;
        end
        else if (g_on && fr_done == fr_req) begin
            g_on = 0;
            if (timing && $realtime - g_t0 > g_worst) g_worst = $realtime - g_t0;
        end
    end

    // fetch_err seen and req_done's toggles, for the freeze tests
    int   n_err_seen = 0, n_done = 0;
    logic req_done_d = 0;
    always @(posedge clk48) begin
        req_done_d <= req_done;
        if (req_done != req_done_d) n_done++;
        if (fetch_err) n_err_seen++;
    end

    // ---- The stream as cd_sys would take it ----
    logic [15:0] got [1176];
    int          nwords = 0;
    always @(posedge clk48) if (cd_dl_wr) begin
        got[int'(cd_dl_addr)] <= cd_dl_data;
        nwords <= nwords + 1;
    end

    // ---- plain.bin, and the .mlcd in use ----
    byte unsigned plain [1 << 21];
    byte unsigned mlzf [1 << 21];
    int nsec, mlz_ix;
    initial begin
        int fd = $fopen("Assets/ngcd/common/mlz/plain.bin", "rb");
        if (fd == 0) $fatal(1, "no plain.bin");
        nsec = $fread(plain, fd) / SECTOR;
        $fclose(fd);
        file_bytes = 32'(nsec * SECTOR);
    end

    // The kind of a sector's index entry
    function automatic int kind_of(input int lba);
        return int'(mlzf[mlz_ix + 4 * lba]) >> 6;
    endfunction

    // ---- Checks ----
    int errors = 0, tests = 0, sectors = 0;
    string test = "";
    function automatic void check(input bit ok, input string msg);
        if (!ok) begin
            errors++;
            if (errors <= 40) $display("%0s: %0s", test, msg);
            $fflush();
            if (errors > 60) $fatal(1, "too many failures");
        end
    endfunction

    task automatic tick();
        @(posedge clk48);
        #1;
    endtask

    task automatic request(input int lba);
        do tick(); while (req_valid != req_done);
        req_file_lba = 24'(lba);
        req_audio    = lba >= DATA_SECTORS;
        nwords       = 0;
        tick();
        req_valid = ~req_valid;
    endtask

    task automatic wait_done();
        realtime limit = $realtime + 50.0e6;
        while (req_done != req_valid && $realtime < limit) @(posedge clk48);
        check(req_done == req_valid, "req_done did not follow in 50 ms");
    endtask

    task automatic sector(input int lba);
        int first, last, bad = 0;
        request(lba);
        wait_done();
        sectors++;
        check(!fetch_err, $sformatf("sector %0d: fetch_err", lba));
        check(nwords == 1176, $sformatf("sector %0d: %0d words streamed", lba, nwords));
        first = 0;
        last  = 1175;
        for (int w = first; w <= last; w++) begin
            logic [15:0] want = {plain[lba * SECTOR + 2 * w + 1], plain[lba * SECTOR + 2 * w]};
            if (lba < DATA_SECTORS && kind_of(lba) == 3 && (w < 6 || w > 1031)) want = 16'd0;
            if (got[w] !== want) begin
                if (bad == 0) check(0, $sformatf("sector %0d word %0d: %04x, want %04x (from %s, at %0.1f ms)", lba, w, got[w], want,
                                                 src ? "the ring" : "cd_fetch", $realtime / 1.0e6));
                bad++;
            end
        end
        if (bad != 0) $display("  %0d words wrong; words 6 to 9: %04x %04x %04x %04x", bad, got[6], got[7], got[8], got[9]);
    endtask

    // Another disc in the drive: the sources drop what they hold and cd_host its index block
    task automatic use_disc(input string name, input int data_sectors);
        int fd, n;
        do tick(); while (req_valid != req_done || fr_done != fr_req);
        disc_present = 0;
        cz = 0;
        repeat (50) tick();
        host.slot_file[3] = {DIR, name};
        fd = $fopen({DIR.substr(1, DIR.len() - 1), name}, "rb");
        if (fd == 0) $fatal(1, "no %s", name);
        n = $fread(mlzf, fd);
        $fclose(fd);
        mlz_ix = {mlzf[8], mlzf[9], mlzf[10], mlzf[11]};
        cz_ix = 19'(mlz_ix >> 11);
        DATA_SECTORS = data_sectors;
        cz = 1;
        repeat (20) tick();
        disc_present = 1;
        repeat (20) tick();
    endtask

    task automatic test_sequential();
        for (int lba = 0; lba < nsec; lba++) sector(lba);
    endtask

    task automatic test_random_seeks();
        for (int i = 0; i < 300; i++) sector($urandom_range(nsec - 1));
    endtask

    task automatic test_reset_mid_decode();
        request(530);       // a sine sector, decoded from slot 7
        while (chost.state != chost.D_RUN) @(posedge clk74);
        repeat (200) @(posedge clk74);
        nRESET <= 0;
        repeat (100) @(posedge clk48);
        nRESET <= 1;
        req_valid = req_done;   // cdd_drive's reset mirrors req_valid <= req_done
        repeat (20000) @(posedge clk48);
        sector(531);
        sector(530);
    endtask

    // Fast Loading: the reset's pick, taken under nRESET with no host read outstanding, as neogeo_pocket.sv takes it
    // (turbo_load). Under nRESET cd_fetch prefetches nothing, so no read of its own starts as the pick changes
    task automatic set_turbo(input bit on);
        do tick(); while (req_valid != req_done);
        nRESET = 0;
        repeat (20) tick();
        while (fr_done != fr_req) tick();
        turbo = on;
        load  = 1;
        tick();
        load  = 0;
        repeat (20) tick();
        nRESET = 1;
        repeat (20) tick();
    endtask

    task automatic test_turbo_sequential();
        int r0 = by_ring, f0 = by_fetch;
        set_turbo(1);
        for (int lba = 0; lba < nsec; lba++) sector(lba);
        check(by_ring - r0 == DATA_SECTORS, $sformatf("%0d sectors from the ring, %0d data sectors", by_ring - r0, DATA_SECTORS));
        check(by_fetch - f0 == nsec - DATA_SECTORS, $sformatf("%0d sectors from cd_fetch", by_fetch - f0));
    endtask

    // Runs of data then audio, as a game loads and then plays a track, and single sectors of each at random
    task automatic turbo_switches(input int runs, input int seeks);
        for (int i = 0; i < runs; i++) begin
            int d = $urandom_range(DATA_SECTORS - 8), a = $urandom_range(DATA_SECTORS, nsec - 4);
            for (int k = 0; k < 6; k++) sector(d + k);
            for (int k = 0; k < 3; k++) sector(a + k);
            if (i % 10 == 9) $display("  %0d runs at %0.1f ms", i + 1, $realtime / 1.0e6);
        end
        for (int i = 0; i < seeks; i++) sector($urandom_range(nsec - 1));
        check(wrong_src == 0, $sformatf("%0d streams from the wrong source", wrong_src));
    endtask

    task automatic test_data_end_513();
        use_disc("d513.mlcd", 513);
        for (int t = 0; t < 2; t++) begin
            set_turbo(t == 0);
            for (int lba = 510; lba < 513; lba++) sector(lba);
            sector(513);
            sector(512);
            sector(513);
            sector(511);
        end
        check(kind_of(512) == 3, $sformatf("sector 512's entry is kind %0d", kind_of(512)));
        use_disc("disc.mlcd", 520);
    endtask

    // A request that must end with fetch_err and no stream
    task automatic bad_sector(input int lba);
        request(lba);
        wait_done();
        check(fetch_err, $sformatf("sector %0d: no fetch_err", lba));
        check(nwords == 0, $sformatf("sector %0d: %0d words streamed", lba, nwords));
    endtask

    task automatic test_bad_group();
        use_disc("bad.mlcd", 520);
        sector(20);
        bad_sector(35);
        sector(67);
        bad_sector(33);         // no chunk became valid
        bad_sector(50);         // a stream that wants a third leg
        sector(31);
        sector(100);
        bad_sector(63);
        sector(64);
        use_disc("disc.mlcd", 520);
    endtask

    // how: 0 ss_busy rises while cd_mlz writes the chunk; 1 while a leg is at the host; 2 as 1, and the release comes
    // on the very clock fr_done answers
    task automatic freeze(input int how);
        int e0, d0;
        sector(300);                    // sector 100 is then in no chunk: a flush, and group 6 read from its first leg
        timing = 0;
        e0 = n_err_seen;
        request(100);
        d0 = n_done;
        if (how == 0) begin
            while (!(zdec.go && zdec.zw_word - zdec.zd_base > 19'd3000)) @(posedge clk48);
        end
        else begin
            while (!(chost.state == chost.S_WAIT_DONE && chost.zstep == 2'd3)) @(posedge clk74);
            repeat (5000) @(posedge clk48);
        end
        s_reset <= 0;                   // the save's start command; the console runs on
        repeat (3000) @(posedge clk48);
        check(fr_done != fr_req, "the group's read ended before the freeze");
        if (how == 0) check(zdec.go, "cd_mlz was not decoding at the freeze");
        else check(chost.state == chost.S_WAIT_DONE && chost.zstep == 2'd3, "no leg was at the host at the freeze");
        ss_busy <= 1;
        if (how == 2) begin
            @(fr_done);
            ss_busy = 0;
            check(!fr_err, "cd_host ended the read of a refused leg with fr_err");
        end
        else begin
            repeat (241670) @(posedge clk48);       // 5 ms
            check(fr_done == fr_req_held, "cd_host's read did not end during the freeze");
            check(!fr_err, "cd_host ended the dropped read with fr_err");
            ss_busy <= 0;
        end
        s_reset <= 1;
        @(posedge clk48);
        @(posedge clk48);
        #1 check(!ring_wr.half && ring_wr.rp == ring_wr.wp, "the ring's writer holds something after the release");
        wait_done();
        sectors++;
        check(n_err_seen == e0, "fetch_err rose");
        check(nwords == 1176, $sformatf("%0d words streamed", nwords));
        for (int w = 6; w <= 1031; w++) begin
            logic [15:0] want = {plain[100 * SECTOR + 2 * w + 1], plain[100 * SECTOR + 2 * w]};
            if (got[w] !== want) begin
                check(0, $sformatf("how %0d: word %0d: %04x, want %04x", how, w, got[w], want));
                break;
            end
        end
        repeat (10) tick();
        check(n_done - d0 == 1, $sformatf("how %0d: req_done toggled %0d times for the request", how, n_done - d0));
        sector(101);
        sector(97);
        sector(113);
        sector(521);
        timing = 1;
    endtask

    task automatic test_freeze_mid_group();
        check(kind_of(100) == 3, "sector 100 is not in an LZMA group");
        for (int how = 0; how < 3; how++) begin
            set_turbo(how != 1);
            freeze(how);
        end
    endtask

    // A freeze that stops cd_ring on the clock before it toggles fr_req, so that the toggle falls on the release's clock
    task automatic test_release_on_toggle();
        for (int i = 0; i < 4; i++) begin
            automatic int lba = 16 * (3 + 5 * i);
            sector(300);
            request(lba);
            do begin @(posedge clk48); #1; end while (ring.state != ring.S_OFF3);
            ss_busy = 1;
            repeat (400) @(posedge clk48);
            #1 ss_busy = 0;
            wait_done();
            sectors++;
            for (int w = 6; w <= 1031; w++)
                if (got[w] !== {plain[lba * SECTOR + 2 * w + 1], plain[lba * SECTOR + 2 * w]}) begin
                    check(0, $sformatf("sector %0d, word %0d: %04x", lba, w, got[w]));
                    break;
                end
            for (int k = 1; k < 40; k++) sector(lba + k);
        end
    endtask

    task automatic test_turbo_switches();
        turbo_switches(40, 200);
        set_turbo(0);
        turbo_switches(15, 60);
        set_turbo(1);
    endtask

    // The data region's last sectors: the ring's read of 16 from there stays inside the padded file
    task automatic test_turbo_data_end();
        for (int lba = DATA_SECTORS - 3; lba < DATA_SECTORS; lba++) sector(lba);
        sector(DATA_SECTORS - 1);
        sector(DATA_SECTORS);
        sector(DATA_SECTORS - 1);
    endtask

    task automatic run(input string name);
        test = name;
        tests++;
        case (name)
            "test_sequential":       test_sequential();
            "test_random_seeks":     test_random_seeks();
            "test_reset_mid_decode": test_reset_mid_decode();
            "test_turbo_sequential": test_turbo_sequential();
            "test_turbo_switches":   test_turbo_switches();
            "test_turbo_data_end":   test_turbo_data_end();
            "test_data_end_513":     test_data_end_513();
            "test_bad_group":        test_bad_group();
            "test_freeze_mid_group": test_freeze_mid_group();
            "test_release_on_toggle": test_release_on_toggle();
            default: $fatal(1, "no test %s", name);
        endcase
        $display("%0s done at %0.1f ms, %0d failures so far", name, $realtime / 1.0e6, errors);
        $fflush();
    endtask

    initial begin
        string only;
        string files [] = '{{DIR, "disc.mlcd"}, {DIR, "d513.mlcd"}, {DIR, "bad.mlcd"}};
        fork host.serve_forever(files); join_none
        repeat (100) @(posedge clk48);
        nRESET <= 1;
        repeat (100) @(posedge clk48);
        use_disc("disc.mlcd", 520);
        if ($value$plusargs("only=%s", only)) begin
            if (only.substr(0, 9) == "test_turbo") set_turbo(1);
            run(only);
            if (errors != 0) $fatal(1, "%0d failures", errors);
            $display("cd_mlz: %0s alone passed, %0d sectors compared", only, sectors);
            $finish;
        end
        run("test_sequential");
        run("test_random_seeks");
        run("test_reset_mid_decode");
        check(by_ring != 0 && wrong_src == 0, $sformatf("Fast Loading off: %0d streams from the wrong source", wrong_src));
        run("test_turbo_sequential");
        run("test_turbo_switches");
        run("test_turbo_data_end");
        run("test_data_end_513");
        run("test_bad_group");
        run("test_freeze_mid_group");
        run("test_release_on_toggle");
        $display("cd_mlz: worst group %0.2f ms from fr_req to fr_done", g_worst / 1.0e6);
        check(g_worst > 0 && g_worst <= 35.0e6, "the worst group takes over 35 ms");
        if (errors != 0) $fatal(1, "%0d failures", errors);
        $display("cd_mlz: %0d tests passed, %0d sectors compared", tests, sectors);
        $finish;
    end

    initial begin
        #(40.0e9);
        $fatal(1, "timeout");
    end
endmodule
