// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// The CD core's compressed save state: a shim between the Pocket's bridge and an unmodified save state engine
// (rtl/ss/ss_engine.sv). To the engine it is the Pocket, reading or writing the raw blob word by word at the engine's
// pace; to the Pocket it serves and takes an LZMA-compressed blob (rtl/millielz/millielz.sv) staged in free SDRAM through the
// engine's ss_bk port. Layout 4, big-endian 32-bit bridge words:
//   0 NGSS, 1 4, 2 blob size in bytes (32 + stream bytes, a multiple of 4), 3 the engine's tag, 4 the raw blob's size,
//   5 the sum, modulo 2^32, of every 16-bit stream word, 6 and 7: 0
//   8 on: millielz's stream of raw blob bytes 32 to the end, four bytes a bridge word, the first in bits 31-24, zero-padded
//   to a whole word. In staging two stream bytes make a 16-bit word, the first in bits 7-0; the sum adds those words
// Save: the start command starts the engine; the shim reads engine words 8 on, one at least GAP apart, feeds their bytes
// to millielz (a spare word lets the next read start while the last is still going in) and writes its words to staging between two engine accesses, never during one (the engine's word must be
// ready when it is taken). Then the size is set and ok answered. A stream that would pass savestate_maxloadsize is
// staged no further: the save answers err and the console is released once every word is read, as after a save. The Pocket's reads are served from staging; keep-alives
// (a write of engine word 4, which the engine ignores in a save) hold the console frozen. A read of the last word arms
// TAIL; any later read cancels it, leaving IDLE. When either ends, the shim reads the engine's last word, which
// releases the console 256 clocks later.
// Load: a write of word 0, and nothing else, starts one; it writes the engine's word 0, which freezes the console, and
// raises the engine's load. The header is kept in registers. Once the console is frozen each stream word is staged (two
// writes), counted and summed; one word may wait while another is written, and a write that finds one still waiting
// fails the load, as does a word at or past savestate_maxloadsize or IDLE without a write. Keep-alives (a read of
// engine word 3) hold the console. When word 2's count of words has come, the magic, layout, tag, raw size and sum are
// checked. Then the shim writes engine words 1 and 3, and words 8 on from millielz, one at least GAP apart, reading
// staging only between two engine accesses. The engine answers when it has every word; the shim passes that on, to
// the load command whether it came before the writes or after. A failed load is the shim writing nothing more: the
// engine times out, releases the console untouched and answers an error (a stream that ends early leaves a partial
// state, as a cut raw load does). The rest of a failed blob starts nothing, having no word 0. A load that begins while
// a save is still served releases the console first.
// Clocks: CLK_48M for everything but the ss_bk port stage (CLK_96M) and the Pocket's bridge and acks (clk_74a, crossed by
// a toggle with its fields held, as in the engine). The engine's bridge clock is CLK_48M.
module cd_ss_mlz #(
    parameter logic [31:0] BASE     = 32'h9000_0000,
    parameter logic [24:0] STG_BASE = 25'h0400000,   // SDRAM word, past the CD ring
    parameter int          GAP      = 57,            // CLK_48M clocks between engine accesses: 1.19 us
    parameter int          IDLE     = 1 << 27,       // CLK_48M clocks, the engine's IDLE in time
    parameter int          PING     = 1 << 25,       // keep-alive period, a quarter of IDLE
    parameter int          TAIL     = 128,           // CLK_48M clocks from the last word's read to the release
    parameter logic [31:0] MAXLOAD  = 0              // savestate_maxloadsize; 0: the formula below (benches lower it)
) (
    input             clk_74a, CLK_96M, CLK_48M,
    // The Pocket
    input      [31:0] bridge_addr, bridge_wr_data,
    input             bridge_rd, bridge_wr,
    output     [31:0] bridge_rd_data,
    output     [31:0] savestate_addr, savestate_size, savestate_maxloadsize,
    input             savestate_start,
    output reg        savestate_start_ack = 0, savestate_start_busy = 0, savestate_start_ok = 0, savestate_start_err = 0,
    input             savestate_load,
    output reg        savestate_load_ack = 0,
    output reg        savestate_load_busy = 0,
    output reg        savestate_load_ok = 0, savestate_load_err = 0,
    // The engine, whose bridge clock is CLK_48M
    output     [31:0] e_addr, e_wr_data,
    output reg        e_rd = 0, e_wr = 0,
    input      [31:0] e_rd_data, e_size,
    output reg        e_start = 0,
    output reg        e_load = 0,
    input             e_start_busy, e_start_ok, e_start_err, e_load_busy, e_load_ok, e_load_err,
    input             e_frozen,                          // ss_busy
    // ss_bk: the engine's, and the console's
    input             e_bk_req, e_bk_we,
    input       [1:0] e_bk_chip,
    input      [24:0] e_bk_addr,
    input      [15:0] e_bk_wdata,
    output            e_bk_ack,
    output reg        bk_req = 0, bk_we = 0,
    output reg  [1:0] bk_chip = 0,
    output reg [24:0] bk_addr = 0,
    output reg [15:0] bk_wdata = 0,
    input      [15:0] bk_rdata,
    input             bk_ack,
    // millielz, in cd_mlz.sv
    output            z_reset, z_dec, z_in_valid, z_in_end, z_out_ready,
    output     [23:0] z_length,
    output      [7:0] z_in_data,
    input             z_in_ready, z_out_valid, z_done,
    input       [7:0] z_out_data
);

localparam logic [31:0] MAGIC = 32'h4E47_5353;   // NGSS
localparam int PW = $clog2(PING + 1), IW = $clog2(IDLE + 1), TW = $clog2(TAIL + 1);

assign savestate_addr = BASE;

// The bound: 9 bits a raw byte, in whole bridge words. Data that does not compress costs LZMA a little over 8
wire [31:0] lit16 = ((e_size - 32'd32) * 32'd9 + 32'd15) >> 4;
assign savestate_maxloadsize = MAXLOAD != 0 ? MAXLOAD : 32'd32 + (((lit16 + 32'd1) >> 1) << 2);
wire [22:0] lim16 = 23'((savestate_maxloadsize - 32'd32) >> 1);         // stream words staging may take

// ---- The Pocket's side, clk_74a ----

wire        in_blob = bridge_addr[31:28] == BASE[31:28];
wire [21:0] widx    = bridge_addr[23:2];

reg         br_tog = 0, br_we = 0;
reg  [21:0] br_idx = 0;
reg  [31:0] br_data = 0;
always @(posedge clk_74a) if ((bridge_rd || bridge_wr) && in_blob) begin
    br_tog <= ~br_tog;
    br_we  <= bridge_wr;
    br_idx <= widx;
    br_data <= bridge_wr_data;
end

// The acks stay up while the command does, as in the engine
reg start_q = 0, load_q = 0, start_tog = 0, load_tog = 0;
always @(posedge clk_74a) begin
    start_q <= savestate_start;
    load_q  <= savestate_load;
    savestate_start_ack <= savestate_start;
    savestate_load_ack  <= savestate_load;
    if (savestate_start && !start_q) start_tog <= ~start_tog;
    if (savestate_load && !load_q)   load_tog  <= ~load_tog;
end

// The word answered is the last read's, held until the next one (see ss_engine.sv's rd_idx). The header's registers
// are set before the ok and hold until the next save's command
reg  [21:0] rd_idx = 0;
always @(posedge clk_74a) if (bridge_rd && in_blob) rd_idx <= widx;
reg  [31:0] rd_word = 0, tag = 0, sum = 0;
reg  [22:0] n16 = 0;                              // stream words staged
reg         sz_ok = 0;                            // n16 is final and even: the size is known
wire [31:0] blob_size = 32'd32 + {8'd0, n16, 1'b0};
assign savestate_size = sz_ok ? blob_size : savestate_maxloadsize;
reg  [31:0] hdr;
always_comb
    case (rd_idx[2:0])
        0:       hdr = MAGIC;
        1:       hdr = 32'd4;
        2:       hdr = blob_size;
        3:       hdr = tag;
        4:       hdr = e_size;
        5:       hdr = sum;
        default: hdr = 0;
    endcase
assign bridge_rd_data = rd_idx < 22'd8 ? hdr : rd_word;

// ---- The ss_bk port stage, CLK_96M ----

// The shim's own access: a toggle from CLK_48M with its fields held, answered by o_done and o_rdata. The engine wins a
// tie; an access in hand runs to its ack, and bk_req falls on that clock (the mux takes no request on it)
reg        o_tog = 0, o_we = 0, o_done = 0, own = 0;
reg [24:0] o_addr = 0;
reg [15:0] o_wdata = 0, o_rdata = 0;
wire       o_busy = o_tog != o_done;
always @(posedge CLK_96M) begin
    if (bk_req) begin
        if (bk_ack) begin
            bk_req <= 0;
            if (own) begin
                o_rdata <= bk_rdata;
                o_done  <= o_tog;
            end
        end
    end else if (!bk_ack) begin
        if (e_bk_req) begin
            own      <= 0;
            bk_req   <= 1;
            bk_we    <= e_bk_we;
            bk_chip  <= e_bk_chip;
            bk_addr  <= e_bk_addr;
            bk_wdata <= e_bk_wdata;
        end else if (o_busy) begin
            own      <= 1;
            bk_req   <= 1;
            bk_we    <= o_we;
            bk_chip  <= 2'd2;
            bk_addr  <= o_addr;
            bk_wdata <= o_wdata;
        end
    end
end
assign e_bk_ack = bk_ack & ~own;

// ---- CLK_48M ----

reg [2:0] br_s = 0, st_s = 0, ld_s = 0;           // two flops and the previous value, for each toggle
always @(posedge CLK_48M) begin
    br_s <= {br_s[1:0], br_tog};
    st_s <= {st_s[1:0], start_tog};
    ld_s <= {ld_s[1:0], load_tog};
end
wire br_new = br_s[2] != br_s[1];
wire st_new = st_s[2] != st_s[1];
wire ld_new = ld_s[2] != ld_s[1];

// The coder, fed a raw word's four bytes from hold; its bytes paired into 16-bit words (ob holds the first) and queued
// in a FIFO until they can be staged. ovf: the stream reached the bound, nothing more is staged
reg         lz_rst = 1, lz_end = 0, ovf = 0, oh = 0;
reg  [31:0] hold = 0, sp = 0;                     // sp: a word taken while hold still has bytes
reg         sp_v = 0;
reg   [2:0] hcnt = 0;
reg   [7:0] ob = 0;
reg  [15:0] fifo [4];
reg   [1:0] f_rd = 0, f_wr = 0;
reg   [2:0] f_n = 0;

// S_: save. L_: load, L_STAGE on while the engine is loading
typedef enum logic [4:0] {S_IDLE, S_START, S_ISSUE, S_GAP, S_FREE, S_END, S_SIZE, S_SIZE2, S_SERVE, S_FETCH, S_REL,
                          S_RELW, L_ARM, L_STAGE, L_CHK, L_CHK2, L_W1, L_W3, L_UNP, L_WAIT} state_t;
state_t st = S_IDLE;

reg  [21:0] e_idx = 0;                            // the engine word of the last access
assign e_addr = BASE + {8'd0, e_idx, 2'b00};
reg [PW-1:0] since = 0;                           // CLK_48M clocks since the last engine access, held at PING
reg          taken = 0, ka = 0, ka_first = 0, rq = 0, half = 0, bseen = 0, tail_on = 0;
reg    [3:0] cnt8 = 0;
reg [IW-1:0] idle_t = 0;
reg [TW-1:0] tail_t = 0;
reg   [15:0] w0 = 0;

// A load. l_open: blob writes are being taken. pd, pa: the stream word waiting for staging; w1: its second half
reg          l_open = 0, l_bad = 0, l_cmd = 0, l_done = 0, got2 = 0, ok_magic = 0, ok_layout = 0, ok_raw = 0;
reg          pv = 0, sec = 0, rp = 0, sb_v = 0;      // rp: a staging read in flight; sb_v: sbuf holds a stream word
reg   [31:0] pd = 0, h_sum = 0;
reg   [21:0] pa = 0, h_words = 0;                    // h_words: word 2 / 4
reg   [22:0] l_cnt = 0;                              // blob writes taken; then stream words read back
reg   [15:0] w1 = 0, sbuf = 0;
reg          sbh = 0;                                // the high byte of sbuf goes next

// The engine: codes a save (lz_rst low from the start command to the release), decodes a load. A load releases its
// reset from L_STAGE, so that its table is clear (2,048 clocks) long before L_UNP; it waits there for the first byte
wire         lz_dec = st >= L_ARM;
wire         lz_ld  = st >= L_STAGE && st <= L_UNP;
wire         lz_in_ready, lz_out_valid, lz_done;
wire   [7:0] lz_out;
// The engine itself is in cd_mlz.sv, which lends it to this module while the console is frozen
assign       z_reset     = lz_rst && !lz_ld;
assign       z_dec       = lz_dec;
assign       z_length    = 24'(e_size - 32'd32);
assign       z_in_data   = lz_dec ? (sbh ? sbuf[15:8] : sbuf[7:0]) : hold[31:24];
assign       z_in_valid  = lz_dec ? sb_v : hcnt != 0;
assign       z_in_end    = lz_end;
assign       z_out_ready = lz_dec ? hcnt != 3'd4 : f_n != 3'd4;
assign       lz_in_ready = z_in_ready, lz_out_valid = z_out_valid, lz_done = z_done, lz_out = z_out_data;
wire         lz_take  = !lz_dec && lz_out_valid && f_n != 3'd4;
wire         pad_push = st == S_END && lz_done && oh && f_n != 3'd4;      // a last odd byte, with a zero
wire         f_push   = (lz_take && oh) || pad_push;
wire         can_arm = st == S_IDLE || st == S_SERVE || st == S_FETCH || st == S_REL || st == S_RELW;
wire         l_end   = st >= L_STAGE && bseen && !e_load_busy && !e_frozen;     // the engine has answered
wire  [22:0] halves  = {h_words - 22'd8, 1'b0};
assign e_wr_data = e_idx == 22'd0 ? MAGIC : e_idx == 22'd1 ? 32'd2 : e_idx == 22'd3 ? tag : hold;

wire  [21:0] last_idx   = e_size[23:2] - 22'd1;
wire  [21:0] blob_words = blob_size[23:2];

// The engine's word is taken once GAP has passed since it was asked; word 3 is the tag, the others go to the compressor
wire take = st == S_FREE && !taken && (e_idx == 22'd3 || !sp_v);
// A stream word to staging, only between engine accesses
wire pop  = (st == S_FREE || st == S_END) && f_n != 0 && !o_busy && !take;
// Keep-alives. A save: from the last raw word's on, the first within the engine's 256 clocks, then every PING. A load:
// the first once the console is frozen, then every PING. A load's first goes out even when the load has already failed:
// the engine enters its wait with the last command's idle count, which an access clears (without one it would take up to
// twice IDLE to give up)
wire ka_due = ka && e_frozen && since >= (ka_first ? PW'(GAP) : PW'(PING)) && st != S_REL && (ka_first || st != L_WAIT);

always @(posedge CLK_48M) begin
    e_rd    <= 0;
    e_wr    <= 0;
    e_start <= 0;
    e_load  <= 0;
    if (since != PW'(PING)) since <= since + 1'd1;

    if (!lz_dec && hcnt != 0 && lz_in_ready) begin
        hold <= hold << 8;
        hcnt <= hcnt - 1'd1;
    end
    if (!lz_dec && sp_v && hcnt == 0) begin
        hold <= sp;
        hcnt <= 3'd4;
        sp_v <= 0;
    end
    if (lz_take) begin
        ob <= lz_out;
        oh <= !oh;
    end
    if (pad_push) oh <= 0;
    if (f_push) begin
        fifo[f_wr] <= {pad_push ? 8'h00 : lz_out, ob};
        f_wr <= f_wr + 1'd1;
    end
    if (pop) begin
        f_rd <= f_rd + 1'd1;
        if (ovf || n16 == lim16) ovf <= 1;              // past the bound: dropped
        else begin
            o_tog   <= ~o_tog;
            o_we    <= 1;
            o_addr  <= STG_BASE + 25'(n16);
            o_wdata <= fifo[f_rd];
            sum     <= sum + 32'(fifo[f_rd]);
            n16     <= n16 + 1'd1;
        end
    end
    f_n <= f_n + 3'(f_push) - 3'(pop);

    if (ka_due) begin
        if (st >= L_ARM) e_rd <= 1;
        else             e_wr <= 1;
        e_idx <= st >= L_ARM ? 22'd3 : 22'd4;
        since <= 0;
        ka_first <= 0;
    end

    if (st == S_SERVE || st == S_FETCH) begin
        if (idle_t != IW'(IDLE)) idle_t <= idle_t + 1'd1;
        if (tail_t != TW'(TAIL)) tail_t <= tail_t + 1'd1;
    end

    case (st)
    S_IDLE: if (l_open) st <= L_ARM;

    // The engine's answer is read once its busy was seen, or 8 clocks on: the last command's ok stays until then
    S_START: begin
        if (e_start_busy) bseen <= 1;
        if (cnt8 != 4'd8) cnt8 <= cnt8 + 1'd1;
        if (bseen || cnt8 == 4'd8) begin
            if (e_start_ok) begin
                e_idx <= 22'd3;
                st <= S_ISSUE;
            end else if (e_start_err) begin
                savestate_start_busy <= 0;
                savestate_start_err  <= 1;
                lz_rst <= 1;
                st <= S_IDLE;
            end
        end
    end

    S_ISSUE: if (since >= PW'(GAP)) begin
        e_rd  <= 1;
        since <= 0;
        taken <= 0;
        st <= S_GAP;
    end

    S_GAP: if (since >= PW'(GAP - 1)) st <= S_FREE;

    // Take the word, stage what the compressor made, then ask for the next word
    S_FREE:
        if (take) begin
            taken <= 1;
            if (e_idx == 22'd3) tag <= e_rd_data;
            else if (hcnt == 0) begin
                hold <= e_rd_data;
                hcnt <= 3'd4;
            end else begin
                sp   <= e_rd_data;
                sp_v <= 1;
            end
            if (e_idx == last_idx) begin
                ka <= 1;
                ka_first <= 1;
            end
        end else if (taken && f_n == 0 && !o_busy && !sp_v) begin
            // A word is asked for only with the spare free, so that it is taken GAP after its read whatever the coder
            // does: the engine releases the console 256 CLK_96M after the last word's read
            if (ka) st <= S_END;                   // the last word's (a keep-alive may have moved e_idx since)
            else begin
                e_idx <= e_idx == 22'd3 ? 22'd8 : e_idx + 1'd1;
                st <= S_ISSUE;
            end
        end

    // The coder's tail, the last odd byte, then the pad word if the count is odd. Past the bound: err, and the release
    S_END: begin
        if (hcnt == 0) lz_end <= 1;
        if (lz_done && !oh && f_n == 0 && !o_busy) begin
            if (ovf) begin
                savestate_start_busy <= 0;
                savestate_start_err  <= 1;
                st <= S_REL;
            end else if (n16[0]) begin
                o_tog   <= ~o_tog;
                o_we    <= 1;
                o_addr  <= STG_BASE + 25'(n16);
                o_wdata <= 0;
                n16     <= n16 + 1'd1;
            end else begin
                sz_ok <= 1;
                st <= S_SIZE;
            end
        end
    end

    // The size two clocks before the ok; ok rises as busy falls
    S_SIZE: st <= S_SIZE2;
    S_SIZE2: begin
        savestate_start_ok   <= 1;
        savestate_start_busy <= 0;
        idle_t  <= 0;
        tail_on <= 0;
        st <= S_SERVE;
    end

    // The Pocket's reads: two staging words a blob word past the header, 0 past the end
    S_SERVE:
        if (rq) begin
            rq      <= 0;
            idle_t  <= 0;
            tail_t  <= 0;
            tail_on <= br_idx == blob_words - 1'd1;
            if (br_idx >= 22'd8 && br_idx < blob_words) begin
                o_tog  <= ~o_tog;
                o_we   <= 0;
                o_addr <= STG_BASE + 25'({br_idx - 22'd8, 1'b0});
                half   <= 0;
                st <= S_FETCH;
            end else if (br_idx >= blob_words) rd_word <= 0;
        end else if (l_open || idle_t == IW'(IDLE) || (tail_on && tail_t == TW'(TAIL))) st <= S_REL;

    S_FETCH: if (!o_busy) begin
        if (!half) begin
            w0     <= o_rdata;
            half   <= 1;
            o_tog  <= ~o_tog;
            o_addr <= o_addr + 1'd1;
        end else begin
            rd_word <= {w0[7:0], w0[15:8], o_rdata[7:0], o_rdata[15:8]};
            st <= S_SERVE;
        end
    end

    // Release: the engine's last word, then no more accesses; later reads get the held word
    S_REL: if (since >= PW'(GAP)) begin
        e_rd  <= 1;
        e_idx <= last_idx;
        since <= 0;
        ka    <= 0;
        st <= S_RELW;
    end

    S_RELW: if (!e_frozen) begin
        lz_rst <= 1;
        st <= S_IDLE;
    end

    L_ARM: if (since >= PW'(GAP)) begin
        e_wr     <= 1;
        e_load   <= 1;
        e_idx    <= 0;
        since    <= 0;
        ka       <= 1;
        ka_first <= 1;
        bseen    <= 0;
        sb_v     <= 0;                       // the decoder runs from L_STAGE: nothing of the last load may reach it
        sbh      <= 0;
        st <= L_STAGE;
    end

    // Two staging writes a stream word, once the console is frozen
    L_STAGE: begin
        if (pv && e_frozen && !sec && !o_busy) begin
            o_tog   <= ~o_tog;
            o_we    <= 1;
            o_addr  <= STG_BASE + 25'({pa, 1'b0});
            o_wdata <= {pd[23:16], pd[31:24]};
            w1      <= {pd[7:0], pd[15:8]};
            sum     <= sum + 32'({pd[23:16], pd[31:24]});
            sec     <= 1;
            pv      <= 0;
        end else if (sec && !o_busy) begin
            o_tog   <= ~o_tog;
            o_addr  <= o_addr + 1'd1;
            o_wdata <= w1;
            sum     <= sum + 32'(w1);
            sec     <= 0;
        end
        if (idle_t != IW'(IDLE)) idle_t <= idle_t + 1'd1;
        if (l_bad || idle_t == IW'(IDLE)) begin
            l_open <= 0;
            st <= L_WAIT;
        end else if (got2 && l_cnt == 23'(h_words) && !pv && !sec && !o_busy && e_frozen) begin
            l_open <= 0;
            ka     <= 0;
            st <= L_CHK;
        end
    end

    // The engine's tag, then every check
    L_CHK: if (since >= PW'(GAP)) begin
        e_rd  <= 1;
        e_idx <= 22'd3;
        since <= 0;
        st <= L_CHK2;
    end
    L_CHK2: if (since >= PW'(GAP))
        st <= ok_magic && ok_layout && ok_raw && tag == e_rd_data && sum == h_sum ? L_W1 : L_WAIT;

    // The engine's header words 1 and 3, so that it takes the RAM words
    L_W1: if (since >= PW'(GAP)) begin
        e_wr  <= 1;
        e_idx <= 22'd1;
        since <= 0;
        st <= L_W3;
    end
    L_W3: if (since >= PW'(GAP)) begin
        e_wr  <= 1;
        e_idx <= 22'd3;
        since <= 0;
        hcnt  <= 0;
        l_cnt <= 0;
        sb_v  <= 0;
        rp    <= 0;
        st <= L_UNP;
    end

    // Unpack. The decompressor fills hold at any time; staging is read, and the engine written, only GAP after the last
    // write. A stream that ends early leaves the engine waiting until it times out
    L_UNP: begin
        if (lz_out_valid && hcnt != 3'd4) begin
            hold <= {hold[23:0], lz_out};
            hcnt <= hcnt + 1'd1;
        end
        if (sb_v && lz_in_ready) begin                   // the low byte, then the high one
            sbh <= !sbh;
            if (sbh) sb_v <= 0;
        end
        if (rp && !o_busy) begin
            sbuf <= o_rdata;
            sb_v <= 1;
            sbh  <= 0;
            rp   <= 0;
        end
        if (e_idx == last_idx) st <= L_WAIT;
        else if (since >= PW'(GAP) && !rp && !o_busy) begin
            if (!sb_v && l_cnt != halves) begin
                o_tog  <= ~o_tog;
                o_we   <= 0;
                o_addr <= STG_BASE + 25'(l_cnt);
                l_cnt  <= l_cnt + 1'd1;
                rp     <= 1;
            end else if (hcnt == 3'd4) begin
                e_wr  <= 1;
                e_idx <= e_idx == 22'd3 ? 22'd8 : e_idx + 1'd1;
                since <= 0;
                hcnt  <= 0;
            end
        end
    end

    L_WAIT: ;

    default: st <= S_IDLE;
    endcase

    // The Pocket's writes of a blob. After the case, whose idle count and states they override
    if (br_new && br_we) begin
        if (!l_open && can_arm && br_idx == 0) begin
            l_open    <= 1;
            l_bad     <= 0;
            l_done    <= 0;
            got2      <= 0;
            pv        <= 0;
            ok_magic  <= br_data == MAGIC;
            ok_layout <= 0;
            ok_raw    <= 0;
            tag       <= 0;
            sum       <= 0;
            h_sum     <= 0;
            l_cnt     <= 23'd1;
            idle_t    <= 0;
        end else if (l_open) begin
            l_cnt  <= l_cnt + 1'd1;
            idle_t <= 0;
            // The bound is checked before the index can become a staging address
            if (pv || br_idx >= savestate_maxloadsize[23:2]) l_bad <= 1;
            else if (br_idx >= 22'd8) begin
                pv <= 1;
                pd <= br_data;
                pa <= br_idx - 22'd8;
            end else
                case (br_idx[2:0])
                    1: ok_layout <= br_data == 32'd4;
                    2: begin
                        got2    <= 1;
                        h_words <= br_data[23:2];
                        if (br_data > savestate_maxloadsize || br_data < 32'd36 || br_data[1:0] != 0) l_bad <= 1;
                    end
                    3: tag    <= br_data;
                    4: ok_raw <= br_data == e_size;
                    5: h_sum  <= br_data;
                    default: ;
                endcase
        end
    end

    if (st >= L_STAGE && e_load_busy) bseen <= 1;
    if (l_end) begin
        l_open <= 0;
        ka     <= 0;
        pv     <= 0;
        sec    <= 0;
        st <= S_IDLE;
        if (l_cmd) begin
            savestate_load_busy <= 0;
            savestate_load_ok   <= e_load_ok;
            savestate_load_err  <= !e_load_ok;
            l_cmd <= 0;
        end else l_done <= 1;                      // answered when the command comes
    end

    // A save whose console is released while it is read or coded (an engine fault) answers err: the coder went back to
    // the disc with the release and would never finish
    if (st >= S_ISSUE && st <= S_END && !e_frozen) begin
        savestate_start_busy <= 0;
        savestate_start_err  <= 1;
        lz_rst <= 1;
        ka <= 0;
        st <= S_IDLE;
    end

    if (br_new && !br_we && (st == S_SERVE || st == S_FETCH)) rq <= 1;

    if (st_new) begin
        savestate_start_ok  <= 0;
        savestate_start_err <= 0;
        if (st == S_IDLE && !l_open) begin
            savestate_start_busy <= 1;
            e_start <= 1;
            lz_rst  <= 0;
            lz_end  <= 0;
            ovf     <= 0;
            oh      <= 0;
            sz_ok   <= 0;
            n16     <= 0;
            sum     <= 0;
            hcnt    <= 0;
            sp_v    <= 0;
            f_rd    <= 0;
            f_wr    <= 0;
            f_n     <= 0;
            ka      <= 0;
            cnt8    <= 0;
            bseen   <= 0;
            st <= S_START;
        end else savestate_start_err <= 1;
    end
    if (ld_new) begin
        savestate_load_ok  <= 0;
        savestate_load_err <= 0;
        if (l_done || (l_end && !l_cmd)) begin     // every word came before the command
            savestate_load_ok  <= e_load_ok;
            savestate_load_err <= !e_load_ok;
            l_done <= 0;
        end else begin
            savestate_load_busy <= 1;
            l_cmd <= 1;
        end
    end
end

endmodule
