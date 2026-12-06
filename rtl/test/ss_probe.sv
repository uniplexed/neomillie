// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// Save state probe. Debug builds only (NEOGEO_SS_PROBE): it answers the Pocket's save state commands (0x00A0 save,
// 0x00A4 load) with a dummy blob, to learn what the Pocket accepts before any emulation state is saved
//. It saves nothing of the core and changes nothing the core does.
//
// The blob is at bridge 0x9000_0000 and is made from the address, so it costs no memory. Each save takes the next size of
// SIZES, so a run of saves walks up to 64 MB; the largest one the Pocket keeps is its limit. Big endian words:
//   0 magic NGSS, 1 size in bytes, 2 save number (1 for the first save since the core opened), 3 layout (1),
//   4 the previous save: bridge reads in the blob, 5 the previous save: clocks of clk_74a / 256 from its start to its last read,
//   6 the last load: {result 0 none, 1 ok, 2 error: 8 bits, 24'd0}, 7 the last load: words written,
//   8 and on: pattern(word index).
// A load is judged once the Pocket has written nothing to the blob for about 110 ms: ok when the magic is there, every word
// from 8 on matches the pattern, and the Pocket wrote exactly size / 4 words (size from word 1 as written). The Pocket then
// shows its own load error for an error. tools/check_ss_probe.py checks a saved file on the PC.
module ss_probe #(
    parameter logic [31:0] BASE  = 32'h9000_0000,
    parameter int          QUIET = 1 << 23         // clk_74a clocks with no write before a load is judged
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
localparam int          NSIZES = 8;
localparam logic [31:0] SIZES [NSIZES] = '{32'h0004_0000, 32'h0010_0000, 32'h0040_0000, 32'h0080_0000,
                                           32'h00C0_0000, 32'h0100_0000, 32'h0200_0000, 32'h0400_0000};

function automatic logic [31:0] pattern(input logic [23:0] i);
    return {i ^ 24'hC3A55A, i[7:0] ^ 8'h5A};
endfunction

reg   [2:0] step = 0;            // the size the next save takes
reg  [31:0] size = SIZES[0];     // the size of the last save, or of the next one before any
reg  [31:0] saves = 0;
reg  [31:0] prev_reads = 0, prev_clocks = 0;   // the previous save's, for words 4 and 5
reg  [31:0] reads = 0;
reg  [39:0] clocks = 0, last_read = 0, clocks_at_save = 0;
reg   [7:0] load_result = 0;
reg  [31:0] load_words = 0;

assign savestate_addr        = BASE;
assign savestate_size        = size;
assign savestate_maxloadsize = SIZES[NSIZES-1];

wire        in_blob = bridge_addr[31:28] == BASE[31:28];
wire [23:0] widx    = bridge_addr[25:2];

// Reads: the header, then the pattern
always @(posedge clk_74a) if (bridge_rd)
    case (widx)
        24'd0:   bridge_rd_data <= MAGIC;
        24'd1:   bridge_rd_data <= size;
        24'd2:   bridge_rd_data <= saves;
        24'd3:   bridge_rd_data <= 32'd1;
        24'd4:   bridge_rd_data <= prev_reads;
        24'd5:   bridge_rd_data <= prev_clocks;
        24'd6:   bridge_rd_data <= {load_result, 24'd0};
        24'd7:   bridge_rd_data <= load_words;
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
    end

    if (blob_wr) begin
        w_count <= w_count + 1'd1;
        quiet   <= 0;
        if (widx == 0) w_magic <= bridge_wr_data == MAGIC;
        if (widx == 1) w_size  <= bridge_wr_data;
        if (widx >= 8 && bridge_wr_data != pattern(widx)) w_bad <= 1;
    end else if (quiet != QUIET[23:0]) quiet <= quiet + 1'd1;

    // Save: ack, take the next size, done at once. The Pocket reads the blob after the done, at its own pace
    if (savestate_start && !start_q) begin
        savestate_start_ack  <= 1;
        savestate_start_busy <= 0;
        savestate_start_ok   <= 1;
        size        <= SIZES[step];
        step        <= step == NSIZES - 1 ? 3'd0 : step + 1'd1;
        saves       <= saves + 1'd1;
        prev_reads  <= reads;
        prev_clocks <= reads == 0 ? 32'd0 : 32'((last_read - clocks_at_save) >> 8);
        reads       <= 0;
        w_count     <= 0;     // writes that no load followed
    end

    // Load: ack, busy until the writes have stopped, then judge them
    if (savestate_load && !load_q) begin
        savestate_load_ack  <= 1;
        savestate_load_busy <= 1;
        savestate_load_ok   <= 0;
        savestate_load_err  <= 0;
        quiet <= 0;           // the Pocket may write before the command or after it: wait for its last write either way
    end else if (savestate_load_busy && quiet == QUIET[23:0]) begin
        savestate_load_busy <= 0;
        if (w_magic && !w_bad && w_count == w_size >> 2) begin
            savestate_load_ok <= 1;
            load_result <= 8'd1;
        end else begin
            savestate_load_err <= 1;
            load_result <= 8'd2;
        end
        load_words <= w_count;
        w_count <= 0;
        w_magic <= 0;
        w_bad   <= 0;
        w_size  <= 0;
    end
end

always @(posedge clk_74a) if (savestate_start && !start_q) clocks_at_save <= clocks;

endmodule
