// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// rtl/cd/cd_mlz.sv with the engine (millielz.sv), on the vectors of prepare.py. The bench plays cd_host (the bank on
// port B, one clock of latency, loaded for each leg; zd_req from a clock of its own), cd_ring_wr's second writer (it
// takes a word some clocks after zw_req toggles, checks that zw_word and zw_data stayed as they were, and records
// the word) and cd_ss_mlz (the s_ side).
//
//   test_groups       zeros, text, two_legs, edge and over, each at zd_base 0 with a writer that takes a word in 28
//                     clocks, and at 282,240 with random delays: every word of the chunk, no word outside it, and a
//                     second leg asked for exactly when prepare.py's count of bytes read passes 16,384
//   test_errors       bad_dist ends with zd_err; third_leg gives zd_more twice (cd_host makes that an error)
//   test_handover     with two_legs half written the save state side drops its reset: the group goes on, its words
//                     right, and s_in_ready stays low. Then ss_busy rises: zd_done within 8 clocks, both flags low, no word
//                     started after it; s_code is coded through the s_ side and equals s_stream. After the release
//                     two_legs from its first leg gives the whole chunk
//   test_start_fails  s_reset falls and rises with ss_busy low all along: the group in flight ends whole and right
//   test_refuse       a zd_req with ss_busy high is answered within 8 clocks, both flags low, no bank word read
// Throughout: zd_more and zd_err do not change on the clock zd_done does or after it until the next zd_req, and the
// s_ side's outputs are low while ss_busy is.
`timescale 1ns/1ps
module tb_cdmlzgroup;
    localparam int CHUNK = 18816;

    reg clk96 = 0, clk48 = 0, clk74 = 0;
    always #5 clk96 = ~clk96;
    always @(posedge clk96) clk48 <= ~clk48;
    always #6.734 clk74 = ~clk74;

    reg         ss_busy = 0, zd_req = 0, zd_first = 0, zw_done = 0;
    reg  [18:0] zd_base = 0;
    reg  [31:0] zb_q = 0;
    wire        zd_done, zd_more, zd_err, zb_sel, zw_req;
    wire [11:0] zb_addr;
    wire [18:0] zw_word;
    wire [15:0] zw_data;
    reg         s_reset = 1, s_dec = 0, s_in_valid = 0, s_in_end = 0, s_out_ready = 0;
    reg   [7:0] s_in_data = 0;
    wire        s_in_ready, s_out_valid, s_done;
    wire  [7:0] s_out_data;

    cd_mlz dut (.CLK_48M(clk48), .s_length(24'd0), .*);

    int fails = 0, groups = 0, checked = 0, worst = 0;
    string name = "";
    task automatic fail(input string what);
        $display("%%Error: %s: %s (%0t)", name, what, $time);
        fails++;
    endtask

    // ---- cd_host's bank ----
    reg [31:0] stream [0:8191];
    reg [31:0] bank [0:4095];
    int        reads = 0;
    always @(posedge clk48) begin
        zb_q <= bank[zb_addr];
        if (zb_sel) reads++;
    end

    // ---- cd_ring_wr's second writer and the ring ----
    reg [15:0] mem [0:(1 << 19) - 1];
    bit        wrote [0:(1 << 19) - 1];
    reg [15:0] want [0:CHUNK-1];
    reg        zq = 0;
    bit        fixed = 0, quiet = 0;    // fixed: a word in 28 CLK_48M clocks; quiet: no word may start
    int        wait_n = -1, nw = 0, outside = 0;
    reg [18:0] w_word;
    reg [15:0] w_data;
    reg [18:0] base_now = 0;
    always @(posedge clk96) begin
        zq <= zw_req;
        if (zq != zw_done) begin
            if (wait_n < 0) begin
                if (quiet) fail("a chunk word started after the drop");
                wait_n = fixed ? 53 : $urandom % 40;
                w_word = zw_word;
                w_data = zw_data;
            end
            else if (zw_word !== w_word || zw_data !== w_data) fail("zw_word or zw_data moved under a word");
            else if (wait_n == 0) begin
                if (zw_word < base_now || zw_word >= base_now + CHUNK) outside++;
                mem[zw_word] = zw_data;
                wrote[zw_word] = 1;
                nw++;
                zw_done <= zq;
                wait_n = -1;
            end
            else wait_n--;
        end
    end

    // ---- Rules that hold all along ----
    reg d_done = 0, d_more = 0, d_err = 0, d_req = 0;
    bit settled = 0;
    always @(posedge clk48) begin
        d_done <= zd_done;
        d_more <= zd_more;
        d_err  <= zd_err;
        d_req  <= zd_req;
        if (zd_req !== d_req) settled = 0;
        if (zd_done !== d_done) settled = 1;
        if (settled && (zd_more !== d_more || zd_err !== d_err)) fail("zd_more or zd_err moved with zd_done or after it");
        if (!ss_busy && (s_in_ready || s_out_valid || s_done)) fail("the s side is live with ss_busy low");
    end

    // ---- cd_host ----
    task automatic start_leg(input int n, input bit first);
        for (int i = 0; i < 4096; i++) bank[i] = stream[n * 4096 + i];
        @(posedge clk74);
        zd_first <= first;
        zd_req   <= ~zd_req;
        @(posedge clk74);
    endtask

    task automatic wait_leg(output bit more, output bit err);
        int n = 0;
        while (zd_done !== zd_req && n < 4000000) begin
            @(posedge clk48);
            n++;
        end
        if (zd_done !== zd_req) $fatal(1, "zdec: %s: the leg did not end", name);
        @(posedge clk74);
        more = zd_more;
        err  = zd_err;
    endtask

    task automatic load(input string v, input [18:0] base);
        name = v;
        $readmemh({v, "_in.hex"}, stream);
        $readmemh({v, "_out.hex"}, want);
        zd_base  = base;
        base_now = base;
    endtask

    task automatic clear;
        for (int i = 0; i < (1 << 19); i++) wrote[i] = 0;
        nw = 0;
        outside = 0;
    endtask

    // The chunk at base_now against want, and nothing else written since clear
    task automatic check_chunk;
        int bad = 0;
        for (int i = 0; i < CHUNK; i++)
            if (!wrote[base_now + i] || mem[base_now + i] !== want[i]) begin
                if (bad < 4) fail($sformatf("chunk word %0d is %04x (written %0d), want %04x", i, mem[base_now + i],
                                            wrote[base_now + i], want[i]));
                bad++;
            end
            else checked++;
        if (bad != 0) fail($sformatf("%0d chunk words wrong", bad));
        if (outside != 0) fail($sformatf("%0d words outside the chunk", outside));
        if (nw != CHUNK) fail($sformatf("%0d words written, want %0d", nw, CHUNK));
        groups++;
    endtask

    // A whole group from its first leg; legs is how many it must take
    task automatic run_group(input string v, input [18:0] base, input int legs);
        bit more, err;
        int t0, n = 0;
        load(v, base);
        clear();
        t0 = $time;
        do begin
            start_leg(n, n == 0);
            wait_leg(more, err);
            n++;
        end while (more && !err && n < 2);
        if (err) fail("zd_err");
        if (more) fail("a third leg asked for");
        if (n != legs) fail($sformatf("%0d legs, want %0d", n, legs));
        check_chunk();
        if (fixed && int'(($time - t0) / 20) > worst) worst = int'(($time - t0) / 20);
    endtask

    // ---- cd_ss_mlz: s_code coded through the s side, against s_stream ----
    reg [7:0] s_code [0:8191];
    reg [7:0] s_stream [0:8191];
    int       sizes [8];
    task automatic code_s;
        int k = 0, o = 0, n = 0;
        bit fin, fout;
        reg [7:0] got;
        while (n < 2000000) begin
            @(negedge clk48);
            n++;
            s_in_valid  = k < sizes[6] && ($urandom % 4) != 0;
            s_in_data   = s_code[k];
            s_in_end    = k >= sizes[6];
            s_out_ready = ($urandom % 4) != 0;
            #1;
            fin  = s_in_valid && s_in_ready;
            fout = s_out_valid && s_out_ready;
            got  = s_out_data;
            if (s_done) break;
            @(posedge clk48);
            if (fin) k++;
            if (fout) begin
                if (o >= sizes[7] || got !== s_stream[o]) begin
                    if (fails < 20) fail($sformatf("coded byte %0d is %02x, want %02x", o, got, s_stream[o]));
                    else fails++;
                end
                else checked++;
                o++;
            end
        end
        if (!s_done) fail("the s side's code did not end");
        if (o != sizes[7]) fail($sformatf("%0d coded bytes, want %0d", o, sizes[7]));
        s_in_valid  = 0;
        s_out_ready = 0;
        s_in_end    = 0;
    endtask

    task automatic test_groups;
        string v [5] = '{"zeros", "text", "two_legs", "edge", "over"};
        for (int i = 0; i < 5; i++) begin
            fixed = 1;
            run_group(v[i], 19'd0, sizes[i] > 16384 ? 2 : 1);
            fixed = 0;
            run_group(v[i], 19'd282240, sizes[i] > 16384 ? 2 : 1);
        end
    endtask

    task automatic test_errors;
        bit more, err;
        load("bad_dist", 19'd18816);
        start_leg(0, 1);
        wait_leg(more, err);
        if (!err || more) fail($sformatf("more %b err %b, want zd_err alone", more, err));
        load("third_leg", 19'd18816);
        start_leg(0, 1);
        wait_leg(more, err);
        if (!more || err) fail($sformatf("leg 1: more %b err %b, want zd_more", more, err));
        start_leg(1, 0);
        wait_leg(more, err);
        if (!more || err) fail($sformatf("leg 2: more %b err %b, want zd_more", more, err));
    endtask

    task automatic test_handover;
        bit more, err;
        int n0, k;
        load("two_legs", 19'd37632);
        clear();
        start_leg(0, 1);
        while (nw < 3000) @(posedge clk48);
        // A save's start command: the reset falls, the console still runs
        name = "handover";
        s_dec = 0;
        s_reset = 0;
        s_in_valid = 1;
        n0 = nw;
        repeat (5000) @(posedge clk48);
        if (nw < n0 + 50) fail("the group stopped when s_reset fell");
        if (zd_done === zd_req) fail("the leg ended before the freeze");
        begin
            int bad = 0;
            for (int i = 0; i < CHUNK; i++) if (wrote[base_now + i] && mem[base_now + i] !== want[i]) bad++;
            if (bad != 0) fail($sformatf("%0d wrong words written while s_reset was low", bad));
        end
        s_in_valid = 0;
        @(negedge clk48);
        ss_busy = 1;
        k = 0;
        while (zd_done !== zd_req && k < 8) begin
            @(posedge clk48);
            k++;
        end
        if (zd_done !== zd_req) fail("no zd_done within 8 clocks of ss_busy");
        @(posedge clk48);
        if (zd_more || zd_err) fail("a dropped leg answered with a flag");
        repeat (60) @(posedge clk96);       // a word shown before the drop may still be taken
        quiet = 1;
        code_s();
        repeat (2000) @(posedge clk48);
        quiet = 0;
        @(negedge clk48);
        ss_busy = 0;
        s_reset = 1;
        repeat (4) @(posedge clk48);
        run_group("two_legs", 19'd37632, 2);
    endtask

    // A save state between the two legs, while the second is at the host: it comes back to an engine that has lost the
    // first one, and is refused with zd_err. The group asked for again is right
    task automatic test_lost_leg;
        bit more, err;
        int n0;
        load("two_legs", 19'd37632);
        clear();
        start_leg(0, 1);
        wait_leg(more, err);
        if (!more || err) fail("lost_leg: leg 1");
        @(negedge clk48);
        ss_busy = 1;
        repeat (50) @(posedge clk48);
        @(negedge clk48);
        ss_busy = 0;
        repeat (50) @(posedge clk48);
        reads = 0;
        n0 = nw;
        start_leg(1, 0);
        wait_leg(more, err);
        if (more || !err) fail($sformatf("lost_leg: more %b err %b, want zd_err alone", more, err));
        if (reads != 0 || nw != n0) fail($sformatf("lost_leg: %0d clocks of zb_sel and %0d words for a refused leg", reads, nw - n0));
        run_group("two_legs", 19'd37632, 2);
    endtask

    task automatic test_start_fails;
        bit more, err;
        load("two_legs", 19'd56448);
        clear();
        start_leg(0, 1);
        while (nw < 2000) @(posedge clk48);
        s_dec = 0;
        s_reset = 0;
        repeat (3000) @(posedge clk48);
        s_reset = 1;
        wait_leg(more, err);
        if (!more || err) fail("start_fails leg 1");
        start_leg(1, 0);
        wait_leg(more, err);
        if (more || err) fail("start_fails leg 2");
        name = "start_fails";
        check_chunk();
    endtask

    task automatic test_refuse;
        int k = 0;
        load("text", 19'd0);
        name = "refuse";
        clear();
        @(negedge clk48);
        ss_busy = 1;
        repeat (4) @(posedge clk48);
        reads = 0;
        quiet = 1;
        start_leg(0, 1);
        while (zd_done !== zd_req && k < 8) begin
            @(posedge clk48);
            k++;
        end
        if (zd_done !== zd_req) fail("no zd_done within 8 clocks of a refused zd_req");
        repeat (200) @(posedge clk48);
        if (zd_more || zd_err) fail("a refused leg answered with a flag");
        if (reads != 0) fail($sformatf("%0d clocks of zb_sel for a refused leg", reads));
        quiet = 0;
        @(negedge clk48);
        ss_busy = 0;
        repeat (4) @(posedge clk48);
        run_group("text", 19'd0, 1);
    endtask

    initial begin
        int fd;
        void'($urandom(3));
        fd = $fopen("sizes.txt", "r");
        if (fd == 0 || $fscanf(fd, "%d %d %d %d %d %d %d %d", sizes[0], sizes[1], sizes[2], sizes[3], sizes[4], sizes[5],
                               sizes[6], sizes[7]) != 8) $fatal(1, "zdec: no sizes.txt");
        $fclose(fd);
        $readmemh("s_code.hex", s_code);
        $readmemh("s_stream.hex", s_stream);
        repeat (10) @(posedge clk48);
        test_groups();
        test_errors();
        test_handover();
        test_lost_leg();
        test_start_fails();
        test_refuse();
        $display("zdec: %0d groups, %0d words checked", groups, checked);
        $display("worst group: %0d clocks", worst);
        if (groups == 0 || checked == 0 || worst == 0) fail("nothing checked");
        if (worst > 1400000) fail("the worst group takes over 1,400,000 clocks");
        if (fails != 0) $fatal(1, "zdec: %0d failures", fails);
        $display("PASS zdec");
        $finish;
    end
endmodule
