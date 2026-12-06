// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// ss_probe with the handshake of the template's core_bridge_cmd.v: the start or load request is held until ack. A save hands
// out the next size and a blob the bridge reads; a load of that blob written back is ok whether the writes come before or after
// the command; a load with one wrong word, a missing word or no magic is an error; the sizes wrap after the eighth save.
`timescale 1ns/1ps
module tb_ss_probe;
    logic        clk = 0;
    logic [31:0] addr = 0, wdata = 0;
    logic        rd = 0, wr = 0, start = 0, load = 0;
    wire  [31:0] rdata, ss_addr, ss_size, ss_max;
    wire         s_ack, s_busy, s_ok, l_ack, l_busy, l_ok, l_err;
    int          errors = 0;

    always #6.7 clk = ~clk;

    ss_probe #(.QUIET(64)) dut (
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
            $display("FAIL %s: got %08h, want %08h", what, got, want);
            errors++;
        end
    endtask

    task automatic bread(input logic [31:0] a, output logic [31:0] d);
        @(posedge clk); addr <= a; rd <= 1;
        @(posedge clk); rd <= 0;
        @(posedge clk); d = rdata;
    endtask

    task automatic bwrite(input logic [31:0] a, input logic [31:0] d);
        @(posedge clk); addr <= a; wdata <= d; wr <= 1;
        @(posedge clk); wr <= 0;
    endtask

    // As core_bridge_cmd.v: the request stays up until ack, then falls
    task automatic save();
        @(posedge clk); start <= 1;
        while (!s_ack) @(posedge clk);
        start <= 0;
    endtask

    task automatic do_load();
        @(posedge clk); load <= 1;
        while (!l_ack) @(posedge clk);
        load <= 0;
        @(posedge clk);
        while (l_busy) @(posedge clk);
    endtask

    // Reads the whole blob the way the Pocket would, and returns its words
    task automatic read_blob(output logic [31:0] blob[$]);
        logic [31:0] d;
        blob = {};
        for (int i = 0; i < ss_size / 4; i++) begin
            bread(ss_addr + 4 * i, d);
            blob.push_back(d);
        end
    endtask

    task automatic write_blob(input logic [31:0] blob[$], input int skip, input int corrupt);
        for (int i = 0; i < blob.size(); i++)
            if (i != skip) bwrite(ss_addr + 4 * i, i == corrupt ? ~blob[i] : blob[i]);
    endtask

    logic [31:0] blob[$], d;
    logic [31:0] want_size [8] = '{32'h40000, 32'h100000, 32'h400000, 32'h800000, 32'hC00000, 32'h1000000, 32'h2000000, 32'h4000000};

    initial begin
        repeat (4) @(posedge clk);
        check("address", ss_addr, 32'h9000_0000);
        check("size before a save", ss_size, 32'h40000);
        check("max load size", ss_max, 32'h400_0000);

        // Save 1: 256 KB
        save();
        @(posedge clk);
        check("save ok", s_ok, 1);
        check("save busy", s_busy, 0);
        check("size of save 1", ss_size, 32'h40000);
        read_blob(blob);
        check("magic", blob[0], 32'h4E47_5353);
        check("size word", blob[1], 32'h40000);
        check("save number", blob[2], 1);
        check("layout", blob[3], 1);
        check("previous reads", blob[4], 0);
        for (int i = 8; i < blob.size(); i++) if (blob[i] !== pattern(24'(i))) begin
            check($sformatf("pattern word %0d", i), blob[i], pattern(24'(i)));
            break;
        end

        // Load, writes before the command
        write_blob(blob, -1, -1);
        do_load();
        check("load before: ok", l_ok, 1);
        check("load before: err", l_err, 0);

        // Load, writes after the command
        @(posedge clk); load <= 1;
        while (!l_ack) @(posedge clk);
        load <= 0;
        write_blob(blob, -1, -1);
        while (l_busy) @(posedge clk);
        check("load after: ok", l_ok, 1);

        // A wrong word, a missing word, no magic
        write_blob(blob, -1, 1000);
        do_load();
        check("wrong word: err", l_err, 1);
        write_blob(blob, 500, -1);
        do_load();
        check("missing word: err", l_err, 1);
        write_blob(blob, -1, 0);
        do_load();
        check("no magic: err", l_err, 1);
        do_load();
        check("nothing written: err", l_err, 1);

        // Save 2 reports save 1's reads and the last load
        save();
        check("size of save 2", ss_size, 32'h100000);
        bread(ss_addr + 16, d); check("save 1's reads", d, 32'h10000);
        bread(ss_addr + 20, d); if (d == 0) begin $display("FAIL save 1's read time is 0"); errors++; end
        bread(ss_addr + 24, d); check("last load result", d, 32'h0200_0000);
        bread(ss_addr + 8, d);  check("save number 2", d, 2);
        bread(ss_addr + 4 * 200000, d); check("pattern past 256 KB", d, pattern(24'd200000));

        // The sizes walk and wrap
        for (int n = 2; n < 10; n++) begin
            save();
            check($sformatf("size of save %0d", n + 1), ss_size, want_size[n % 8]);
        end

        if (errors) $fatal(1, "FAIL ss_probe");
        $display("PASS ss_probe");
        $finish;
    end
endmodule
