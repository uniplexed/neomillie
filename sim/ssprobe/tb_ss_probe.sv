// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// ss_probe with the handshake of the template's core_bridge_cmd.v: the start or load request is held until ack, with the
// delays shrunk to clocks. A save holds busy for its delay, shows 2 MB until the clock before ok and then its real size,
// 1 MB or 3 MB; the next save's header reports the reads of the one before (jumps, reads after the last word) and the
// write order and pace of the last load. A load waits for the writes to stop, then for its delay; loads 4 and 5 answer
// err whatever was written, the others judge the blob as before.
`timescale 1ns/1ps
module tb_ss_probe;
    logic        clk = 0;
    logic [31:0] addr = 0, wdata = 0;
    logic        rd = 0, wr = 0, start = 0, load = 0;
    wire  [31:0] rdata, ss_addr, ss_size, ss_max;
    wire         s_ack, s_busy, s_ok, l_ack, l_busy, l_ok, l_err;
    int          errors = 0;

    localparam int D [6] = '{0, 100, 200, 300, 500, 800};
    localparam logic [31:0] MB = 32'h10_0000;

    always #6.7 clk = ~clk;

    ss_probe #(.QUIET(64), .DELAYS('{0, 100, 200, 300, 500, 800})) dut (
        .clk_74a(clk), .bridge_addr(addr), .bridge_rd(rd), .bridge_wr(wr), .bridge_wr_data(wdata), .bridge_rd_data(rdata),
        .savestate_addr(ss_addr), .savestate_size(ss_size), .savestate_maxloadsize(ss_max),
        .savestate_start(start), .savestate_start_ack(s_ack), .savestate_start_busy(s_busy), .savestate_start_ok(s_ok),
        .savestate_load(load), .savestate_load_ack(l_ack), .savestate_load_busy(l_busy), .savestate_load_ok(l_ok),
        .savestate_load_err(l_err));

    function automatic logic [31:0] pattern(input logic [23:0] i);
        return {i ^ 24'hC3A55A, i[7:0] ^ 8'h5A};
    endfunction

    task automatic check(input string what, input logic [31:0] got, input logic [31:0] want);
        if (got !== want) begin
            $display("FAIL %s: got %0d (%08h), want %0d (%08h)", what, got, got, want, want);
            errors++;
        end
    endtask

    task automatic bread(input int i, output logic [31:0] d);
        @(posedge clk); addr <= ss_addr + 4 * i; rd <= 1;
        @(posedge clk); rd <= 0;
        @(posedge clk); d = rdata;
    endtask

    // A write strobe, then idle so that strobes are gap clocks apart
    task automatic bwrite(input int i, input logic [31:0] d, input int gap = 2);
        @(posedge clk); addr <= ss_addr + 4 * i; wdata <= d; wr <= 1;
        @(posedge clk); wr <= 0;
        repeat (gap - 2) @(posedge clk);
    endtask

    // As core_bridge_cmd.v: the request stays up until ack, then falls. Returns the clocks busy stayed up after the ack
    // and the size shown half way through the busy
    task automatic save(output int busy_clks, output logic [31:0] mid_size);
        int n = 0;
        @(posedge clk); start <= 1;
        while (!s_ack) @(posedge clk);
        start <= 0;
        mid_size = ss_size;
        while (s_busy || !s_ok) begin
            @(posedge clk);
            n++;
            if (n == 50) mid_size = ss_size;
        end
        busy_clks = n;
    endtask

    task automatic do_load(output int busy_clks);
        int n = 0;
        @(posedge clk); load <= 1;
        while (!l_ack) @(posedge clk);
        load <= 0;
        @(posedge clk);
        while (l_busy) begin
            @(posedge clk);
            n++;
        end
        busy_clks = n;
    endtask

    // The whole blob the way the Pocket reads it
    task automatic read_blob(output logic [31:0] blob[$]);
        logic [31:0] d;
        blob = {};
        for (int i = 0; i < ss_size / 4; i++) begin
            bread(i, d);
            blob.push_back(d);
        end
    endtask

    task automatic write_blob(input logic [31:0] blob[$], input int skip, input int corrupt);
        for (int i = 0; i < blob.size(); i++)
            if (i != skip) bwrite(i, i == corrupt ? ~blob[i] : blob[i]);
    endtask

    task automatic header(output logic [31:0] h[24]);
        for (int i = 0; i < 24; i++) bread(i, h[i]);
    endtask

    logic [31:0] blob[$], h[24], d, mid;
    int          busy, saves = 0, loads = 0;

    // Save n: busy for D[(n - 1) % 6], 2 MB shown during it, then 1 MB for odd n and 3 MB for even n
    task automatic test_save_busy_walk();
        for (int k = 0; k < 7; k++) begin
            save(busy, mid);
            saves++;
            if (busy < D[k % 6] || busy > D[k % 6] + 3) begin
                $display("FAIL save %0d: busy %0d clocks, want %0d", saves, busy, D[k % 6]);
                errors++;
            end
            if (D[k % 6] > 60) check($sformatf("save %0d: size during the busy", saves), mid, 2 * MB);
            check($sformatf("save %0d: size at ok", saves), ss_size, saves % 2 ? MB : 3 * MB);
            bread(1, d); check($sformatf("save %0d: size word", saves), d, ss_size);
            bread(2, d); check($sformatf("save %0d: save number", saves), d, saves);
            bread(8, d); check($sformatf("save %0d: delay word", saves), d, D[k % 6]);
        end
    endtask

    // A save read ascending with one jump back of 256 words and three reads after its last word
    task automatic test_read_stats();
        int n;
        save(busy, mid);
        saves++;
        n = ss_size / 4;
        for (int i = 0; i < 1000; i++) bread(i, d);
        for (int i = 744; i < n; i++) bread(i, d);
        for (int i = 0; i < 3; i++) bread(n - 1, d);
        save(busy, mid);
        saves++;
        bread(16, d); check("read jumps", d, 1);
        bread(17, d); check("read jump to", d, 744);
        bread(18, d); check("read jump from", d, 999);
        bread(19, d); check("reads after the last word", d, 3);
    endtask

    // Words 0 to 63 ascending, 90 clocks apart but one gap of 400, then one out of order; the next save reports them
    task automatic test_load_stats();
        for (int i = 0; i < 64; i++) bwrite(i, 0, i == 30 ? 400 : 90);
        bwrite(5, 0, 90);
        do_load(busy);
        loads++;
        save(busy, mid);
        saves++;
        header(h);
        check("loads so far", h[9], loads);
        check("first written word", h[10], 0);
        check("writes out of order", h[11], 1);
        check("shortest write gap", h[12], 90);
        check("longest write gap", h[13], 400);
        check("first to last write / 256", h[14], (63 * 90 + 310) / 256);
        check("first write to word 8", h[15], 8 * 90);
    endtask

    initial begin
        repeat (4) @(posedge clk);
        check("address", ss_addr, 32'h9000_0000);
        check("size before a save", ss_size, 2 * MB);
        check("max load size", ss_max, 4 * MB);

        test_save_busy_walk();      // saves 1 to 7
        test_read_stats();          // saves 8 and 9

        // Save 10 (3 MB), read whole, with the header grown to 24 words
        save(busy, mid);
        saves++;
        read_blob(blob);
        check("magic", blob[0], 32'h4E47_5353);
        check("layout", blob[3], 2);
        for (int i = 20; i < 24; i++) check($sformatf("word %0d", i), blob[i], 0);
        for (int i = 24; i < blob.size(); i++) if (blob[i] !== pattern(24'(i))) begin
            check($sformatf("pattern word %0d", i), blob[i], pattern(24'(i)));
            break;
        end

        // Loads 1 to 6: ok, ok (writes after the command), err (a wrong word), err and err (4 and 5 whatever was
        // written), ok; each answered its delay after the writes stop
        write_blob(blob, -1, -1);
        do_load(busy); loads++;
        check("load 1: ok", l_ok, 1);
        if (busy < 64 + D[0] || busy > 64 + D[0] + 4) begin $display("FAIL load 1: busy %0d", busy); errors++; end

        @(posedge clk); load <= 1;
        while (!l_ack) @(posedge clk);
        load <= 0;
        write_blob(blob, -1, -1);
        while (l_busy) @(posedge clk);
        loads++;
        check("load 2 (writes after): ok", l_ok, 1);

        write_blob(blob, -1, 1000);
        do_load(busy); loads++;
        check("load 3 (wrong word): err", l_err, 1);

        write_blob(blob, -1, -1);
        do_load(busy); loads++;
        check("load 4: err", l_err, 1);
        if (busy < 64 + D[3] || busy > 64 + D[3] + 4) begin $display("FAIL load 4: busy %0d", busy); errors++; end

        write_blob(blob, -1, -1);
        do_load(busy); loads++;
        check("load 5: err", l_err, 1);

        write_blob(blob, 500, -1);
        do_load(busy); loads++;
        check("load 6 (missing word): err", l_err, 1);

        write_blob(blob, -1, -1);
        do_load(busy); loads++;
        check("load 7: ok", l_ok, 1);

        test_load_stats();          // load 8, save 11

        if (errors) $fatal(1, "FAIL ss_probe");
        $display("PASS ss_probe");
        $finish;
    end
endmodule
