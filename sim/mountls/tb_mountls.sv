// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// rtl/cd/cd_mount.sv against cd_mount_ref (a frozen copy, see that file) on prepare.py's random cases. Each DUT has its
// own host model, which answers command n after a delay that depends on n only, so the two need not keep the same
// clocks. Per case: the commands (kind, slot, offset, length, bank slot, in order), every parameter struct write,
// disc_loading's end values, dbg_reason and all 128 TOC entries must match. Run with SIM_DEFINES=+define+NEOGEO_WAIT_COUNTER
// for the debug build's rounds and dbg_open.
`include "cd_defs.svh"
`timescale 1ns/1ps

module tb_mountls;
import cd_defs::*;

logic clk74 = 0, clk48 = 0;
always #6.734 clk74 = ~clk74;
always #10.417 clk48 = ~clk48;

// The case
logic [7:0]  file2 [0:65535];
logic [7:0]  pathb [0:511];
int          size_i, open_err, getfile_err, read_err_at, repick_at, repick_clk, cnum = 0;
longint      bin_len;
logic [31:0] hdr [0:2];
logic [31:0] disc_size = 0;
logic [6:0]  toc_rd_track = 0;
logic        go = 0;

logic        mount_req [2], rp [2], mr_req [2], mr_done [2], path_wr [2], disc_loading [2], disc_present [2], disc_cz [2];
logic  [1:0] mr_kind [2], mr_bank_slot [2];
logic [15:0] mr_slot [2];
logic [31:0] mr_offset [2], mr_len [2], path_wdata [2], path_q [2], bank_q [2];
logic  [2:0] mr_err [2];
logic  [7:0] path_addr [2];
logic [11:0] bank_addr [2];
logic  [6:0] track_count [2];
logic [23:0] disc_end [2], bin_sectors [2];
logic [18:0] cz_ix [2];
toc_entry_t  toc_q [2];
logic  [3:0] reason [2];
`ifdef NEOGEO_WAIT_COUNTER
logic [0:23][15:0] dbg_open [2];
`endif

assign mount_req[0] = go || rp[0];
assign mount_req[1] = go || rp[1];

cd_mount dut (.clk_74a(clk74), .rst(1'b0), .mount_req(mount_req[0]), .disc_size(disc_size), .disc_bin_size(32'd0),
    .mr_req(mr_req[0]), .mr_kind(mr_kind[0]), .mr_slot(mr_slot[0]), .mr_offset(mr_offset[0]), .mr_len(mr_len[0]),
    .mr_bank_slot(mr_bank_slot[0]), .mr_done(mr_done[0]), .mr_err(mr_err[0]), .path_addr(path_addr[0]),
    .path_wr(path_wr[0]), .path_wdata(path_wdata[0]), .path_q(path_q[0]), .bank_rd_addr_74(bank_addr[0]),
    .bank_rd_q_74(bank_q[0]), .disc_loading(disc_loading[0]), .disc_present(disc_present[0]),
    .track_count(track_count[0]), .disc_end(disc_end[0]), .bin_sectors(bin_sectors[0]), .disc_cz(disc_cz[0]),
    .disc_cz_ix(cz_ix[0]), .CLK_48M(clk48), .toc_rd_track(toc_rd_track), .toc_rd_entry(toc_q[0]),
`ifdef NEOGEO_WAIT_COUNTER
    .dbg_open(dbg_open[0]),
`endif
    .dbg_reason(reason[0]));

cd_mount_ref ref_ (.clk_74a(clk74), .rst(1'b0), .mount_req(mount_req[1]), .disc_size(disc_size), .disc_bin_size(32'd0),
    .mr_req(mr_req[1]), .mr_kind(mr_kind[1]), .mr_slot(mr_slot[1]), .mr_offset(mr_offset[1]), .mr_len(mr_len[1]),
    .mr_bank_slot(mr_bank_slot[1]), .mr_done(mr_done[1]), .mr_err(mr_err[1]), .path_addr(path_addr[1]),
    .path_wr(path_wr[1]), .path_wdata(path_wdata[1]), .path_q(path_q[1]), .bank_rd_addr_74(bank_addr[1]),
    .bank_rd_q_74(bank_q[1]), .disc_loading(disc_loading[1]), .disc_present(disc_present[1]),
    .track_count(track_count[1]), .disc_end(disc_end[1]), .bin_sectors(bin_sectors[1]), .disc_cz(disc_cz[1]),
    .disc_cz_ix(cz_ix[1]), .CLK_48M(clk48), .toc_rd_track(toc_rd_track), .toc_rd_entry(toc_q[1]),
`ifdef NEOGEO_WAIT_COUNTER
    .dbg_open(dbg_open[1]),
`endif
    .dbg_reason(reason[1]));

function automatic logic [7:0] bin_byte(longint x);
    return x < 12 ? hdr[x / 4][31 - 8 * (x % 4) -: 8] : 8'(x * 7) ^ 8'h5A;
endfunction

// One host per DUT: bank (6 x 588 words, only 4 used), response struct, and the log of what the DUT asked
for (genvar d = 0; d < 2; d++) begin : h
    logic [31:0] bank [0:4095];
    logic [31:0] resp [0:127];
    string       lg [$];
    int          ncmd = 0, delay = 0, hs = 0, cn = 0;

    task automatic exec(output logic [2:0] e);
        longint off = longint'(mr_offset[d]), len = longint'(mr_len[d]);
        e = 0;
        case (mr_kind[d])
            2'd0: begin
                if (mr_slot[d] == 2 && ncmd == read_err_at) e = 2;
                else if (mr_slot[d] == 2 ? off + len > size_i : mr_slot[d] == 3 ? off + len > bin_len : 1) e = 2;
                else for (longint j = 0; j < len; j++) begin
                    automatic int a = int'(mr_bank_slot[d]) * 588 + int'(j / 4);
                    automatic logic [7:0] b = mr_slot[d] == 2 ? file2[int'(off + j)] : bin_byte(off + j);
                    bank[a][31 - 8 * (j % 4) -: 8] = b;
                end
            end
            2'd1: begin
                e = 3'(getfile_err);
                if (e == 0) for (int w = 0; w < 128; w++)
                    resp[w] = {pathb[4 * w], pathb[4 * w + 1], pathb[4 * w + 2], pathb[4 * w + 3]};
            end
            2'd2: e = 3'(open_err);
            default: e = 7;
        endcase
    endtask

    always @(posedge clk74) begin
        logic [2:0] e;
        bank_q[d] <= bank[bank_addr[d]];
        path_q[d] <= resp[path_addr[d][6:0]];
        if (path_wr[d]) lg.push_back($sformatf("PW %02x %08x", path_addr[d], path_wdata[d]));
        rp[d] <= 0;
        cn = go ? 0 : cn + 1;
        if (repick_clk != 0 && cn == repick_clk && disc_loading[d]) rp[d] <= 1;    // during the mount only
        case (hs)
            0: if (mr_req[d] && !mr_done[d]) begin
                ncmd++;
                lg.push_back($sformatf("CMD k%0d s%0d o%08x l%08x b%0d", mr_kind[d], mr_slot[d], mr_offset[d], mr_len[d],
                                       mr_bank_slot[d]));
                delay = (ncmd * 37 + cnum * 11) % 23 + 1;
                if (ncmd == repick_at) rp[d] <= 1;
                hs = 1;
            end
            1: if (--delay == 0) begin
                exec(e);
                mr_err[d]  <= e;
                mr_done[d] <= 1;
                hs = 2;
            end
            default: if (!mr_req[d]) begin
                mr_done[d] <= 0;
                hs = 0;
            end
        endcase
    end
    initial begin
        rp[d] = 0;
        mr_done[d] = 0;
        mr_err[d] = 0;
        for (int a = 0; a < 4096; a++) bank[a] = 0;
        for (int a = 0; a < 128; a++) resp[a] = 0;
    end
end

int errors = 0, checks = 0;
int by_reason [16];
int multi = 0;

task automatic expect_eq(string what, longint a, longint b);
    checks++;
    if (a != b) begin
        errors++;
        if (errors < 20) $error("case %0d: %s: cd_mount %0h, reference %0h", cnum, what, a, b);
    end
endtask

initial begin
    int fd, cyc;
    string dname, pname;
    fd = $fopen("cases.txt", "r");
    if (fd == 0) $fatal(1, "no cases.txt");
    for (int r = 0; r < 16; r++) by_reason[r] = 0;
    repeat (4) @(posedge clk74);
    while ($fscanf(fd, "%s %d %d %d %d %d %d %h %h %h %s %d\n", dname, size_i, bin_len, open_err, getfile_err, read_err_at,
                   repick_at, hdr[0], hdr[1], hdr[2], pname, repick_clk) == 12) begin
        cnum++;
        for (int a = 0; a < 65536; a++) file2[a] = 0;
        $readmemh(dname, file2);
        $readmemh(pname, pathb);
        h[0].ncmd = 0;
        h[1].ncmd = 0;
        h[0].lg.delete();
        h[1].lg.delete();
        // Each case from an empty TOC: a repick at a clock may leave different stale entries in the two
        for (int t = 0; t < 128; t++) begin
            dut.toc[t]  = '0;
            ref_.toc[t] = '0;
        end
        disc_size <= 32'(size_i);
        go        <= 1;
        @(posedge clk74);
        go <= 0;
        cyc = 0;
        repeat (4) @(posedge clk74);
        while ((disc_loading[0] || disc_loading[1]) && cyc < 20_000_000) begin
            @(posedge clk74);
            cyc++;
        end
        if (cyc >= 20_000_000) $fatal(1, "case %0d (%s): no end", cnum, dname);
        repeat (8) @(posedge clk74);
        expect_eq("disc_present", disc_present[0], disc_present[1]);
        expect_eq("track_count", track_count[0], track_count[1]);
        expect_eq("disc_end", disc_end[0], disc_end[1]);
        expect_eq("bin_sectors", bin_sectors[0], bin_sectors[1]);
        expect_eq("disc_cz", disc_cz[0], disc_cz[1]);
        expect_eq("disc_cz_ix", cz_ix[0], cz_ix[1]);
        expect_eq("dbg_reason", reason[0], reason[1]);
`ifdef NEOGEO_WAIT_COUNTER
        // The times depend on the host's delays, which follow the command count, which a repick at a clock can shift
        if (repick_clk == 0) for (int k = 0; k < 24; k++) expect_eq($sformatf("dbg_open[%0d]", k), dbg_open[0][k], dbg_open[1][k]);
`endif
        // A repick at a clock may land in a different place of the two if their clocks differ: results and TOC only
        if (repick_clk == 0) expect_eq("log length", h[0].lg.size(), h[1].lg.size());
        if (repick_clk == 0) for (int k = 0; k < h[0].lg.size() && k < h[1].lg.size(); k++) begin
            checks++;
            if (h[0].lg[k] != h[1].lg[k]) begin
                errors++;
                if (errors < 20) $error("case %0d (%s) entry %0d: cd_mount %s, reference %s", cnum, dname, k, h[0].lg[k], h[1].lg[k]);
                break;
            end
        end
        for (int t = 0; t < 128; t++) begin
            @(posedge clk48) toc_rd_track <= 7'(t);
            repeat (3) @(posedge clk48);
            if (repick_clk != 0 && !(disc_present[1] && t < int'(track_count[1]))) continue;
            checks++;
            if (toc_q[0] != toc_q[1]) begin
                errors++;
                if (errors < 20) $error("case %0d toc[%0d]: cd_mount %h, reference %h", cnum, t, toc_q[0], toc_q[1]);
            end
        end
        if ($test$plusargs("v")) $display("case %0d %s: reason %0d, %0d tracks", cnum, dname, reason[1], track_count[1]);
        by_reason[reason[1]]++;
        if (disc_present[1] && track_count[1] > 1) multi++;
        if (errors > 50) $fatal(1, "too many failures");
    end
    if (!$feof(fd)) $fatal(1, "cases.txt: a bad line after case %0d", cnum);
    $display("mountls: %0d cases, %0d checks, %0d mounted with 2+ tracks", cnum, checks, multi);
    for (int r = 0; r < 16; r++) if (by_reason[r] != 0) $display("  reason %0d: %0d cases", r, by_reason[r]);
    if (cnum == 0 || checks == 0) $fatal(1, "nothing compared");
    if (errors != 0) $fatal(1, "%0d failures", errors);
    $finish;
end

endmodule
