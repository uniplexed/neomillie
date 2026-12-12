// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// The CD core's one LZMA engine (millielz.sv) and its two users: the data groups of an .mlcd disc, decoded here, and the
// save states, which cd_ss_mlz.sv drives through the s_ side.
//
// A disc group is 16 sectors coded as one stream that decodes to 32,832 bytes, bytes 12 to 2,063 of each sector. cd_host
// reads the stream into its bank in legs of 16,384 bytes, bank words 0 to 4,095, and toggles zd_req for each. A first
// leg (zd_first) resets the engine and takes zd_base, the chunk's first word in the ring; any leg reads the bank from
// word 0, four bytes a word, the most significant first. The engine's bytes fill the chunk sector by sector through
// cd_ring_wr's second writer: 6 words of zero, 1,026 words of data (two bytes a word, the first in bits 7:0), 144 words
// of zero; word i of the chunk goes to zd_base + i. A leg ends, zd_done taking zd_req's value:
//   zd_more   the engine asks for a byte and the bank is used up: cd_host reads the next leg
//   zd_err    the engine's err (a distance before the start)
//   neither   the chunk is whole: the engine is done and the last sector's last word has been taken. Or the leg was
//             dropped, below.
// Between two legs the engine waits as it is, held out of reset by zd_more.
//
// The save state side has the engine while ss_busy is high, and only then: s_in_ready, s_out_valid and s_done are low
// otherwise. The engine gets one clock of reset when ss_busy rises and one when it falls. A leg in flight when ss_busy
// rises is dropped on that clock, and one asked for while it is high is refused without a bank read; both answer with
// zd_more and zd_err low, so cd_host ends its read well: the ring is frozen then and forgets every chunk after the
// release, and asks for the group again. After a drop no chunk word is started; one already shown to cd_ring_wr may
// still be taken, and the next first leg waits for it.
//
// CLK_96M's edges are CLK_48M's, so zw_done needs one flop here. zd_req comes from clk_74a through two.
module cd_mlz #(
    parameter int WR_GAP = 0            // least CLK_48M clocks between two chunk words
) (
    input             CLK_48M,
    input             ss_busy,          // the console is frozen
    // cd_host, clk_74a: a leg of an LZMA group is in the bank, bank words 0 to 4,095
    input             zd_req,           // toggles
    input             zd_first,         // steady from zd_req to zd_done: 1 the group's first leg, 0 its second
    input      [18:0] zd_base,          // the chunk's first word in the ring; taken with a first leg
    output reg        zd_done = 0,      // takes zd_req's value when the leg is over
    output reg        zd_more = 0,      // the bank is used up and the chunk is not whole
    output reg        zd_err = 0,       // zd_more and zd_err settle a clock before zd_done and hold to the next zd_req
    // cd_host's bank, port B
    output            zb_sel,           // high while a leg is decoded
    output reg [11:0] zb_addr = 0,
    input      [31:0] zb_q,             // a clock after zb_addr; the leg's byte 4w + k in bits 31 - 8k down
    // cd_ring_wr's second writer
    output reg        zw_req = 0,       // toggles; zw_word and zw_data steady until zw_done equals it
    output reg [18:0] zw_word = 0,      // word in the ring
    output reg [15:0] zw_data = 0,      // {second byte, first byte}
    input             zw_done,
    // the save state's side of the engine, cd_ss_mlz.sv
    input             s_reset, s_dec, s_in_valid, s_in_end, s_out_ready,
    input      [23:0] s_length,
    input       [7:0] s_in_data,
    output            s_in_ready, s_out_valid, s_done,
    output      [7:0] s_out_data
);

localparam logic [10:0] LEAD = 11'd6, TAIL = 11'd1032, LAST = 11'd1175;     // a sector's words: zero under LEAD and from TAIL

reg  [1:0] zd_s = 0;
reg        done_i = 0;          // zd_done, a clock early
reg        go = 0;              // a leg is being decoded
reg        lost = 0;            // a save state took the engine between two legs: the second is refused
reg        sb_d = 0, zw_done_s = 0;
reg        spent = 0;           // the bank's last byte has gone
reg  [1:0] k = 0;               // byte of the bank word
reg        iv = 0;              // zb_q is the word of zb_addr
reg [10:0] pos = 0;             // word of the sector
reg        half = 0;            // zw_data holds a word's first byte
reg        wv = 0;              // zw_word has been shown and not counted yet

wire       job  = zd_s[1] != done_i;
wire       pend = zw_req != zw_done_s;
wire       data = pos >= LEAD && pos < TAIL;
wire       sown = ss_busy && sb_d;

wire       lz_in_ready, lz_out_valid, lz_done, lz_err;
wire [7:0] lz_out;
wire       z_in_valid  = go && iv && !spent;
wire       z_out_ready = go && !wv && data;

millielz lzma (
    .clk(CLK_48M),
    .reset((ss_busy ? s_reset : !(go || zd_more)) || ss_busy != sb_d),
    .dec(s_dec || !ss_busy), .length(ss_busy ? s_length : 24'd32832),
    .in_data(ss_busy ? s_in_data : zb_q[31 - 8 * k -: 8]), .in_valid(ss_busy ? s_in_valid : z_in_valid),
    .in_ready(lz_in_ready), .in_end(s_in_end),
    .out_data(lz_out), .out_valid(lz_out_valid), .out_ready(ss_busy ? s_out_ready : z_out_ready),
    .done(lz_done), .err(lz_err)
);

assign zb_sel      = go;
assign s_in_ready  = sown && lz_in_ready;
assign s_out_valid = sown && lz_out_valid;
assign s_done      = sown && lz_done;
assign s_out_data  = lz_out;

// A chunk word is shown (zissue: a zero word; wtake && half: a word's second byte) and later counted (retire)
wire gap_ok;
wire retire = go && wv && !pend && gap_ok;
wire zissue = go && !wv && !data;
wire wtake  = z_out_ready && lz_out_valid;
wire issue  = zissue || (wtake && half);

generate
    if (WR_GAP > 0) begin : gap
        localparam int GW = $clog2(WR_GAP + 1);
        reg [GW-1:0] g = 0;
        always @(posedge CLK_48M)
            if (issue) g <= GW'(WR_GAP - 1);
            else if (g != 0) g <= g - 1'd1;
        assign gap_ok = g == 0;
    end else begin : nogap
        assign gap_ok = 1'b1;
    end
endgenerate

always @(posedge CLK_48M) begin
    zd_s      <= {zd_s[0], zd_req};
    zd_done   <= done_i;
    sb_d      <= ss_busy;
    zw_done_s <= zw_done;
    iv        <= 1;
    if (ss_busy) lost <= 1;

    if (job && ss_busy) begin               // dropped, or refused
        done_i  <= zd_s[1];
        zd_more <= 0;
        zd_err  <= 0;
        go      <= 0;
    end
    else if (job && !go && lost && !zd_first) begin
        done_i  <= zd_s[1];
        zd_more <= 0;
        zd_err  <= 1;
    end
    else if (job && !go) begin
        // A first leg after a group that never got its second: the engine's clock of reset
        if (zd_first && zd_more) zd_more <= 0;
        else if (!pend) begin
            go      <= 1;
            zd_more <= 0;
            zd_err  <= 0;
            {spent, zb_addr, k} <= 0;
            iv      <= 0;
            if (zd_first) begin
                lost    <= 0;
                zw_word <= zd_base;
                pos     <= 0;
                half    <= 0;
                wv      <= 0;
            end
        end
    end
    else if (go) begin
        // The stream: one byte of the bank; zb_q follows zb_addr by a clock
        if (lz_in_ready && z_in_valid) begin
            {spent, zb_addr, k} <= {zb_addr, k} + 15'd1;
            iv <= 0;
        end

        // The chunk
        if (retire) begin
            wv      <= 0;
            zw_word <= zw_word + 1'd1;
            pos     <= pos == LAST ? 11'd0 : pos + 1'd1;
        end
        if (zissue) zw_data <= 0;
        if (wtake) begin
            half <= !half;
            if (half) zw_data[15:8] <= lz_out;
            else      zw_data[7:0]  <= lz_out;
        end
        if (issue) begin
            zw_req <= !zw_req;
            wv     <= 1;
        end

        // The leg's end
        if (lz_err || (retire && pos == LAST && lz_done) || (lz_in_ready && spent)) begin
            done_i  <= zd_s[1];
            zd_err  <= lz_err;
            zd_more <= !lz_err && !lz_done;
            go      <= 0;
        end
    end
end

endmodule
