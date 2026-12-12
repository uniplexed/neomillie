// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// Save state probe. Debug builds only (NEOGEO_SS_PROBE): it answers the Pocket's save state commands (0x00A0 save,
// 0x00A4 load) with a dummy blob, to learn what the Pocket accepts before any emulation state is saved
// (docs/2026-11-17-save-states-assessment.md). It saves nothing of the core and changes nothing the core does.
//
// Second run: can a save stay busy for seconds while the
// core compresses, and does the Pocket take a size given only at the done? Save n holds busy for DELAYS[(n - 1) % 6]
// clk_74a clocks (0, 1, 2, 3, 5 and 8 s) and shows 2 MB until the clock before its ok, then its real size: 1 MB for odd n,
// 3 MB for even n. Load k waits for the Pocket's writes to stop (QUIET), then for DELAYS[(k - 1) % 6], and answers; the
// fourth and fifth of every six answer err whatever was written.
//
// The blob is at bridge 0x9000_0000 and is made from the address, so it costs no memory. Big endian words:
//   0 magic NGSS, 1 size in bytes, 2 save number (1 for the first save since the core opened), 3 layout (2),
//   4 the previous save: bridge reads in the blob, 5 the previous save: clocks of clk_74a / 256 from its start to its last read,
//   6 the last load: {result 0 none, 1 ok, 2 error: 8 bits, 24'd0}, 7 the last load: words written,
//   8 this save's delay in clk_74a clocks, 9 loads so far,
//   10 to 15, the last load's writes: the first word index, the writes whose index was not the one before plus 1, the
//      shortest and the longest gap between two writes in clk_74a clocks, clocks / 256 from the first write to the last,
//      clocks from the first write to the write of word 8,
//   16 to 19, the previous save's reads, until its last word was first read: those whose index was not the one before
//      plus 1, the index of the first of them, the index read before it; then the reads after that,
//   20 to 23: 0, 24 and on: pattern(word index).
// A load is ok when the magic is there, every word from 24 on matches the pattern, and the Pocket wrote exactly size / 4
// words (size from word 1 as written). The Pocket then shows its own load error for an error. tools/check_ss_probe.py
// checks a saved file on the PC.
module ss_probe #(
    parameter logic [31:0] BASE  = 32'h9000_0000,
    parameter int          QUIET = 1 << 23,        // clk_74a clocks with no write before a load is judged
    parameter int          DELAYS [6] = '{0, 74_250_000, 148_500_000, 222_750_000, 371_250_000, 594_000_000}
) (
    input             clk_74a,
    input      [31:0] bridge_addr,
    input             bridge_rd,
    input             bridge_wr,
    input      [31:0] bridge_wr_data,
    output reg [31:0] bridge_rd_data = 0,

    output     [31:0] savestate_addr,
    output     [31:0] savestate_size,
    output     [31:0] savestate_maxloadsize,
    input             savestate_start,
    output reg        savestate_start_ack = 0,
    output reg        savestate_start_busy = 0,
    output reg        savestate_start_ok = 0,
    input             savestate_load,
    output reg        savestate_load_ack = 0,
    output reg        savestate_load_busy = 0,
    output reg        savestate_load_ok = 0,
    output reg        savestate_load_err = 0
);

localparam logic [31:0] MAGIC = 32'h4E47_5353;    // NGSS
localparam logic [31:0] MB    = 32'h0010_0000;

function automatic logic [31:0] pattern(input logic [23:0] i);
    return {i ^ 24'hC3A55A, i[7:0] ^ 8'h5A};
endfunction

reg   [2:0] sstep = 0, lstep = 0;   // the delay the next save, the next load takes
reg  [31:0] size = 2 * MB;          // shown to the Pocket
reg  [31:0] saves = 0, loads = 0, delay = 0;
reg  [31:0] count = 0;              // a delay running
reg         s_wait = 0, s_last = 0, l_wait = 0, l_err = 0;
reg  [31:0] prev_reads = 0, prev_clocks = 0;   // the previous save's, for words 4 and 5
reg  [31:0] reads = 0;
reg  [39:0] clocks = 0, last_read = 0, clocks_at_save = 0;
reg   [7:0] load_result = 0;
reg  [31:0] load_words = 0;

// Read order of the save being read, reported by the next
reg  [23:0] r_prev = 24'hFFFFFF;
reg  [31:0] r_jumps = 0, r_after = 0, p_jumps = 0, p_after = 0;
reg  [23:0] r_to = 0, r_from = 0, p_to = 0, p_from = 0;
reg         r_done = 0;

// Write order and pace of the load being written, reported once it is judged
reg  [23:0] w_prev = 0, w_first = 0, l_first = 0;
reg  [31:0] w_ooo = 0, w_min = 0, w_max = 0, l_ooo = 0, l_min = 0, l_max = 0, l_span = 0, l_to8 = 0;
reg  [39:0] w_t0 = 0, w_tlast = 0, w_t8 = 0;
reg         w_any = 0, w_got8 = 0;

assign savestate_addr        = BASE;
assign savestate_size        = size;
assign savestate_maxloadsize = 4 * MB;

wire        in_blob = bridge_addr[31:28] == BASE[31:28];
wire [23:0] widx    = bridge_addr[25:2];
wire [23:0] last_w  = 24'((size >> 2) - 1);
wire [39:0] gap     = clocks - w_tlast;

// Reads: the header, then the pattern
always @(posedge clk_74a) if (bridge_rd)
    case (widx)
        24'd0:   bridge_rd_data <= MAGIC;
        24'd1:   bridge_rd_data <= size;
        24'd2:   bridge_rd_data <= saves;
        24'd3:   bridge_rd_data <= 32'd2;
        24'd4:   bridge_rd_data <= prev_reads;
        24'd5:   bridge_rd_data <= prev_clocks;
        24'd6:   bridge_rd_data <= {load_result, 24'd0};
        24'd7:   bridge_rd_data <= load_words;
        24'd8:   bridge_rd_data <= delay;
        24'd9:   bridge_rd_data <= loads;
        24'd10:  bridge_rd_data <= 32'(l_first);
        24'd11:  bridge_rd_data <= l_ooo;
        24'd12:  bridge_rd_data <= l_min;
        24'd13:  bridge_rd_data <= l_max;
        24'd14:  bridge_rd_data <= l_span;
        24'd15:  bridge_rd_data <= l_to8;
        24'd16:  bridge_rd_data <= p_jumps;
        24'd17:  bridge_rd_data <= 32'(p_to);
        24'd18:  bridge_rd_data <= 32'(p_from);
        24'd19:  bridge_rd_data <= p_after;
        24'd20, 24'd21, 24'd22, 24'd23: bridge_rd_data <= 0;
        default: bridge_rd_data <= pattern(widx);
    endcase

// Writes from the Pocket, before and during a load
reg  [31:0] w_count = 0, w_size = 0;
reg         w_magic = 0, w_bad = 0;
reg  [23:0] quiet = 0;
wire        blob_wr = bridge_wr && in_blob;

reg start_q = 0, load_q = 0;
always @(posedge clk_74a) begin
    start_q <= savestate_start;
    load_q  <= savestate_load;
    clocks  <= clocks + 1'd1;
    savestate_start_ack <= 0;
    savestate_load_ack  <= 0;

    if (bridge_rd && in_blob) begin
        reads     <= reads + 1'd1;
        last_read <= clocks;
        r_prev    <= widx;
        if (r_done) r_after <= r_after + 1'd1;
        else begin
            if (widx != r_prev + 1'd1) begin
                if (r_jumps == 0) begin
                    r_to   <= widx;
                    r_from <= r_prev;
                end
                r_jumps <= r_jumps + 1'd1;
            end
            if (widx == last_w) r_done <= 1;
        end
    end

    if (blob_wr) begin
        w_count <= w_count + 1'd1;
        quiet   <= 0;
        w_prev  <= widx;
        w_tlast <= clocks;
        if (!w_any) begin
            w_any   <= 1;
            w_first <= widx;
            w_t0    <= clocks;
        end else begin
            if (widx != w_prev + 1'd1) w_ooo <= w_ooo + 1'd1;
            if (w_min == 0 || 32'(gap) < w_min) w_min <= 32'(gap);
            if (32'(gap) > w_max) w_max <= 32'(gap);
        end
        if (widx == 8 && !w_got8) begin
            w_got8 <= 1;
            w_t8   <= clocks;
        end
        if (widx == 0) w_magic <= bridge_wr_data == MAGIC;
        if (widx == 1) w_size  <= bridge_wr_data;
        if (widx >= 24 && bridge_wr_data != pattern(widx)) w_bad <= 1;
    end else if (quiet != QUIET[23:0]) quiet <= quiet + 1'd1;

    if (count != 0) count <= count - 1'd1;

    // Save: ack, busy for the delay with 2 MB shown, the real size, then ok. The Pocket reads the blob after the ok
    if (savestate_start && !start_q) begin
        savestate_start_ack  <= 1;
        savestate_start_busy <= 1;
        savestate_start_ok   <= 0;
        size        <= 2 * MB;
        delay       <= DELAYS[sstep];
        count       <= DELAYS[sstep];
        sstep       <= sstep == 3'd5 ? 3'd0 : sstep + 1'd1;
        s_wait      <= 1;
        saves       <= saves + 1'd1;
        prev_reads  <= reads;
        prev_clocks <= reads == 0 ? 32'd0 : 32'((last_read - clocks_at_save) >> 8);
        reads       <= 0;
        p_jumps     <= r_jumps;
        p_to        <= r_to;
        p_from      <= r_from;
        p_after     <= r_after;
        r_jumps     <= 0;
        r_after     <= 0;
        r_done      <= 0;
        r_prev      <= 24'hFFFFFF;
        w_count     <= 0;     // writes that no load followed
        w_any       <= 0;
        w_got8      <= 0;
        w_ooo       <= 0;
        w_min       <= 0;
        w_max       <= 0;
    end
    else if (s_wait && count == 0) begin
        s_wait <= 0;
        s_last <= 1;
        size   <= saves[0] ? MB : 3 * MB;
    end
    else if (s_last) begin
        s_last <= 0;
        savestate_start_busy <= 0;
        savestate_start_ok   <= 1;
    end

    // Load: ack, busy until the writes have stopped and the delay has run, then judge them
    if (savestate_load && !load_q) begin
        savestate_load_ack  <= 1;
        savestate_load_busy <= 1;
        savestate_load_ok   <= 0;
        savestate_load_err  <= 0;
        quiet <= 0;           // the Pocket may write before the command or after it: wait for its last write either way
    end else if (savestate_load_busy && !l_wait && quiet == QUIET[23:0]) begin
        l_wait <= 1;
        count  <= DELAYS[lstep];
        l_err  <= lstep == 3'd3 || lstep == 3'd4;
        lstep  <= lstep == 3'd5 ? 3'd0 : lstep + 1'd1;
    end else if (l_wait && count == 0) begin
        l_wait <= 0;
        savestate_load_busy <= 0;
        loads <= loads + 1'd1;
        if (!l_err && w_magic && !w_bad && w_count == w_size >> 2) begin
            savestate_load_ok <= 1;
            load_result <= 8'd1;
        end else begin
            savestate_load_err <= 1;
            load_result <= 8'd2;
        end
        load_words <= w_count;
        l_first <= w_first;
        l_ooo   <= w_ooo;
        l_min   <= w_min;
        l_max   <= w_max;
        l_span  <= 32'((w_tlast - w_t0) >> 8);
        l_to8   <= w_got8 ? 32'(w_t8 - w_t0) : 32'hFFFFFFFF;
        w_count <= 0;
        w_magic <= 0;
        w_bad   <= 0;
        w_size  <= 0;
        w_any   <= 0;
        w_got8  <= 0;
        w_ooo   <= 0;
        w_min   <= 0;
        w_max   <= 0;
    end
end

always @(posedge clk_74a) if (savestate_start && !start_q) clocks_at_save <= clocks;

endmodule
