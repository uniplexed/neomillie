// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// Save state engine: answers the Pocket's save state commands (0x00A0 save, 0x00A4 load) for a design with save
// ports from tools/ss_gen.py (docs/2026-11-17-save-states-assessment.md, section 12).
//
// The blob is a view, not a copy: the console stays frozen while the Pocket reads or writes it, and each bridge
// access goes to the save ports. Only the scan chains go through a buffer (one M10K), as they can only be shifted.
// Big endian 32-bit words at bridge BASE:
//   0 magic NGSS, 1 layout (2), 2 size in bytes, 3 tag (the CRC-32 of the netlist's map), 4 to 7: 0
//   8 on: the chains, CLK_48M, then its falling edge, then CLK_96M, 32 bits a word, bit 0 the first out of ss_so
//   then each RAM whose SAVE bit is set, in save bus order: four entries a word up to 8 bits wide (entry 4 w + k in bits
//   8 k up), two up to 16 (16 k up), one otherwise
//   then the NBK bulk regions, external memory through ss_bk_*: region b is 2 ** BK_LW[b] 16-bit words of chip
//   BK_CHIP[b] (0 CRAM0, 1 CRAM1, 2 SDRAM, 3 SRAM) from word BK_BASE[b], two entries a word. The cart's one region is
//   the MVS backup RAM.
// A load is refused, before any RAM is written, unless magic, layout and tag match: layout 1 had no backup RAM.
//
// Save: the command arms the freeze, which lands at the first quiet clock (ss_quiet: the 68K between bus cycles, the
// memory mux idle) and lands on the next CLK_48M edge (see the freeze below). The chains are shifted round into the buffer, the
// command is answered done, and the Pocket reads the blob. After its last word (or ~170 ms with no access), the
// restore clock rebuilds the RAMs' read registers and the console runs on.
// Load: the first write to the blob freezes the console the same way (the Pocket may write before the command or
// after it). Chain words go to the buffer, RAM words straight to the RAMs, once words 0 and 3 have matched. When every
// word has come (or ~170 ms with no access), the chains are shifted in from the buffer, the restore clock runs and
// the console is released. A wrong magic or tag touches no RAM and answers an error.
//
// Clocks: the engine runs on CLK_96M. CLK_48M's rising edges are every other edge of CLK_96M, told apart by a toggle
// (at48). ss_freeze and ss_restore change on CLK_48M edges only. Bridge accesses cross from clk_74a by a toggle, with
// address and data held until the next one (1.18 us at least, as in apf_loader.sv). The Pocket takes a read's word
// during the next access (see rd_idx), so each word has the whole gap to be fetched.
module ss_engine #(
    parameter logic [31:0] BASE  = 32'h9000_0000,
    parameter int          N48   = 1,
    parameter int          N48N  = 1,
    parameter int          N96   = 1,
    parameter int          NRAM  = 1,
    parameter int          RAM_AW [NRAM] = '{default: 1},
    parameter int          RAM_DW [NRAM] = '{default: 1},
    parameter logic [NRAM-1:0] RAM_SAVE = '1,
    parameter logic [31:0] TAG   = 0,
    parameter int          MDW   = 26,               // the save bus's width: the netlist's widest RAM on it
    parameter int          NBK   = 0,                // bulk regions, up to 8; 0: none
    parameter int          BK_N  = NBK == 0 ? 1 : NBK,
    parameter int          BK_LW   [BK_N] = '{default: 1},   // 16-bit words, log2
    parameter int          BK_CHIP [BK_N] = '{default: 0},
    parameter int          BK_BASE [BK_N] = '{default: 0},   // first 16-bit word in the chip
    parameter int          IDLE  = 1 << 28          // CLK_96M clocks with no bridge access that end a save or a load (2.8 s:
                                                    // the Pocket pauses its reads for SD writes, past 174 ms)
) (
    input             clk_74a,
    input             CLK_96M,
    input             CLK_48M,

    input      [31:0] bridge_addr,
    input             bridge_rd,
    input             bridge_wr,
    input      [31:0] bridge_wr_data,
    output     [31:0] bridge_rd_data,

    output     [31:0] savestate_addr,
    output     [31:0] savestate_size,
    output     [31:0] savestate_maxloadsize,
    input             savestate_start,
    output reg        savestate_start_ack = 0,
    output reg        savestate_start_busy = 0,
    output reg        savestate_start_ok = 0,
    output reg        savestate_start_err = 0,
    input             savestate_load,
    output reg        savestate_load_ack = 0,
    output reg        savestate_load_busy = 0,
    output reg        savestate_load_ok = 0,
    output reg        savestate_load_err = 0,

    // The design's save ports
    input             ss_quiet,
    output reg        ss_freeze = 0,
    output reg        ss_restore = 0,
    output reg  [4:0] ss_mem_sel = 0,
    output reg [15:0] ss_mem_addr = 0,
    output reg [MDW-1:0] ss_mem_wdata = 0,
    output reg        ss_mem_we = 0,
    output reg        ss_mem_rd = 0,
    input      [MDW-1:0] ss_mem_rdata,
    output reg        ss_shift_CLK_48M = 0,
    output            ss_si_CLK_48M,
    input             ss_so_CLK_48M,
    output reg        ss_shift_CLK_48M_neg = 0,
    output            ss_si_CLK_48M_neg,
    input             ss_so_CLK_48M_neg,
    output reg        ss_shift_CLK_96M = 0,
    output            ss_si_CLK_96M,
    input             ss_so_CLK_96M,

    // The bulk regions, through pocket_mem_mux: a level request held until ack, rdata with ack
    output reg        ss_bk_req = 0,
    output reg        ss_bk_we = 0,
    output reg  [1:0] ss_bk_chip = 0,
    output reg [24:0] ss_bk_addr = 0,             // 16-bit word in the chip
    output reg [15:0] ss_bk_wdata = 0,
    input      [15:0] ss_bk_rdata,
    input             ss_bk_ack,

    input             ss_go,                // 1 on the Pocket; a bench holds the restore with it to release two cores together
    output            ss_at_go,             // waiting on ss_go
    output            ss_busy               // frozen, for the top (the Pocket's video goes blank meanwhile)
);

localparam logic [31:0] MAGIC = 32'h4E47_5353;    // NGSS
localparam logic [31:0] LAYOUT = 32'd2;
localparam int HDR = 8;
localparam int W48 = (N48 + 31) / 32, W48N = (N48N + 31) / 32, W96 = (N96 + 31) / 32;
localparam int WCH = W48 + W48N + W96;            // chain words, buffer words 0 to WCH - 1

// Entries of RAM r a word, as a power of two (4 up to 8 bits wide, 2 up to 16, else 1), its words in the blob, its
// first word, and the blob's size (Quartus takes scalar constant functions only)
function automatic int rlg(input int r);
    rlg = RAM_DW[r] <= 8 ? 2 : RAM_DW[r] <= 16 ? 1 : 0;
endfunction
function automatic int rwords(input int r);
    rwords = !RAM_SAVE[r] ? 0 : (1 << RAM_AW[r]) >> rlg(r);
endfunction
function automatic int rstart(input int r);
    rstart = HDR + WCH;
    for (int i = 0; i < r; i++) rstart += rwords(i);
endfunction
localparam int BKSTART = rstart(NRAM);              // the bulk regions' first word
function automatic int bstart(input int b);
    bstart = BKSTART;
    for (int i = 0; i < b && i < NBK; i++) bstart += 1 << (BK_LW[i] - 1);
endfunction
localparam int WORDS = bstart(NBK);
`ifdef VERILATOR
initial for (int r = 0; r < NRAM; r++)           // a RAM wider than the bus would lose its high bits in a save
    if (RAM_SAVE[r] && RAM_DW[r] > MDW) $fatal(1, "ss_engine: RAM %0d is %0d bits, the save bus %0d", r, RAM_DW[r], MDW);
`endif
localparam int      IW     = $clog2(WORDS + 1);   // word index width

assign savestate_addr        = BASE;
assign savestate_size        = 32'(WORDS * 4);
assign savestate_maxloadsize = 32'(WORDS * 4);

// ---- Bridge side, clk_74a ----

wire          in_blob = bridge_addr[31:28] == BASE[31:28];
wire [IW-1:0] widx    = bridge_addr[IW+1:2];

reg          br_tog = 0, br_we = 0;
reg [IW-1:0] br_idx = 0;
reg   [31:0] br_data = 0;
always @(posedge clk_74a) if ((bridge_rd || bridge_wr) && in_blob) begin
    br_tog  <= ~br_tog;
    br_we   <= bridge_wr;
    br_idx  <= widx;
    br_data <= bridge_wr_data;
end

// A load's header, checked here: its words may come while the console is still being frozen
reg hdr_magic = 0, hdr_layout = 0, hdr_tag = 0;
always @(posedge clk_74a) if (bridge_wr && in_blob) begin
    if (widx == 0) hdr_magic  <= bridge_wr_data == MAGIC;
    if (widx == 1) hdr_layout <= bridge_wr_data == LAYOUT;
    if (widx == 3) hdr_tag    <= bridge_wr_data == TAG;
end
wire hdr_ok = hdr_magic & hdr_layout & hdr_tag;

reg start_q = 0, load_q = 0, start_tog = 0, load_tog = 0;
// The acks stay up while the command does, on clk_74a: core_bridge_cmd.v holds the command until it sees one, and a
// CLK_96M pulse can fall between two of its clocks
always @(posedge clk_74a) begin
    start_q <= savestate_start;
    load_q  <= savestate_load;
    savestate_start_ack <= savestate_start;
    savestate_load_ack  <= savestate_load;
    if (savestate_start && !start_q) start_tog <= ~start_tog;
    if (savestate_load && !load_q)   load_tog  <= ~load_tog;
end

// Words read: the header is made here, the rest comes from CLK_96M
reg   [31:0] rd_word = 0;
reg   [31:0] hdr;
// The Pocket's bridge (io_bridge_peripheral.v in Analogue's template) samples a read's word 4 clk_74a after its address,
// before that read's bridge_rd pulse, and it is the word of the previous read that reaches the file: the word answered
// is the last bridge_rd's, held until the next one, as rtl/test/ss_probe.sv does (proven on the Pocket, 2026-11-17)
reg [IW-1:0] rd_idx = 0;
always @(posedge clk_74a) if (bridge_rd && in_blob) rd_idx <= widx;
always_comb
    case (rd_idx)
        0:       hdr = MAGIC;
        1:       hdr = LAYOUT;
        2:       hdr = 32'(WORDS * 4);
        3:       hdr = TAG;
        default: hdr = 0;
    endcase
assign bridge_rd_data = rd_idx < IW'(HDR) ? hdr : rd_word;

// ---- CLK_96M ----

// CLK_48M's rising edges: at48 is high in the CLK_96M cycle that ends on one
reg t48 = 0, t48_q = 0;
always @(posedge CLK_48M) t48 <= ~t48;
always @(posedge CLK_96M) t48_q <= t48;
wire at48 = t48_q == t48;

reg [2:0] br_s = 0, st_s = 0, ld_s = 0;           // two flops and the previous value, for each toggle
always @(posedge CLK_96M) begin
    br_s <= {br_s[1:0], br_tog};
    st_s <= {st_s[1:0], start_tog};
    ld_s <= {ld_s[1:0], load_tog};
end
wire br_new = br_s[2] != br_s[1];
wire st_new = st_s[2] != st_s[1];
wire ld_new = ld_s[2] != ld_s[1];
// The access fields were held since before the toggle moved
wire          acc_we   = br_we;
wire [IW-1:0] acc_idx  = br_idx;
wire   [31:0] acc_data = br_data;

// The chain buffer
reg [31:0] cbuf [0:WCH-1];
reg [31:0] cb_q;
reg  [8:0] cb_a = 0;
reg [31:0] cb_d = 0;
reg        cb_w = 0;
always @(posedge CLK_96M) begin
    if (cb_w) cbuf[cb_a] <= cb_d;
    cb_q <= cbuf[cb_a];
end

// Freeze and restore, registered on CLK_48M edges. Quiet is seen in the state after one CLK_48M edge (k) and the
// mux's half clock after it; the freeze lands on the next CLK_48M edge (k + 1): CLK_96M flops hold from k + 1.5,
// CLK_48M flops from k + 2. The controllers, which are not frozen, sampled the idle mux at k + 1 and see its requests
// forced idle (ss_gen.py --quiet) from k + 1.5, so nothing reaches them; the release is the same in reverse. Every path
// has a full clock: 10.4 ns to CLK_96M flops, 20.8 ns to CLK_48M flops (a multicycle in the build's SDC).
reg arm = 0, hold = 0, rest_req = 0;
always @(posedge CLK_96M) if (at48) begin
    ss_freeze  <= hold | (arm & ss_quiet);
    ss_restore <= rest_req;
end
assign ss_busy = ss_freeze;


typedef enum logic [3:0] {
    S_RUN, S_FREEZE, S_GAP, S_CHAIN, S_WAIT, S_ACC, S_DEC, S_BUF1, S_BUF2, S_RAM, S_BDEC, S_BK, S_DELIVER, S_RESTORE,
    S_RELEASE
} state_t;
state_t st = S_RUN;

reg        loading = 0;                        // the freeze is a load's
reg        br_pend = 0;                        // a bridge access not yet taken (its fields held in br_*)
reg        ld_bad = 0, ld_cmd = 0, ld_done = 0;
reg [IW:0] ld_count = 0;
reg [28:0] idle = 0;
reg [21:0] wait_q = 0;                         // freeze timeout: about 44 ms

// The chain mover: chain ch (0: CLK_48M, 1: its falling edge, 2: CLK_96M), bit ch_i
reg  [1:0] ch = 0;
reg [13:0] ch_i = 0;
reg [31:0] ch_acc = 0;
reg        ch_in = 0;                          // shifting in from the buffer (a load), not round (a save)
reg        si_bit = 0;
reg  [1:0] gap = 0;
wire [13:0] ch_n    = ch == 0 ? 14'(N48) : ch == 1 ? 14'(N48N) : 14'(N96);
wire  [8:0] ch_base = ch == 0 ? 9'd0 : ch == 1 ? 9'(W48) : 9'(W48 + W48N);
wire        ch_so   = ch == 0 ? ss_so_CLK_48M : ch == 1 ? ss_so_CLK_48M_neg : ss_so_CLK_96M;
// A chain's bits move on its act edges: for CLK_48M and CLK_96M the CLK_96M edge between two CLK_48M edges (the shift
// lands on the next CLK_48M edge), for the falling edge chain the CLK_48M edges (it shifts on the next fall)
wire        ch_act  = ch == 1 ? at48 : !at48;

assign ss_si_CLK_48M     = ch_in ? si_bit : ss_so_CLK_48M;
assign ss_si_CLK_48M_neg = ch_in ? si_bit : ss_so_CLK_48M_neg;
assign ss_si_CLK_96M     = ch_in ? si_bit : ss_so_CLK_96M;

// The access in hand: a word of the blob, read or written
reg [IW-1:0] cur_idx = 0;
reg          cur_we = 0;
reg   [31:0] cur_data = 0, rw_word = 0;
reg    [4:0] rw_ram = 0;
reg   [16:0] rw_off = 0;
reg    [1:0] rw_lg = 0, rw_k = 0;            // entries a word (log2), and the entry in hand
reg    [1:0] rw_t = 0;

function automatic logic [4:0] ram_of(input logic [IW-1:0] w);
    ram_of = 0;
    for (int r = 0; r < NRAM; r++) if (rwords(r) != 0 && w >= IW'(rstart(r))) ram_of = 5'(r);
endfunction
function automatic logic [IW-1:0] start_of(input logic [4:0] r);
    start_of = 0;
    for (int i = 0; i < NRAM; i++) if (r == 5'(i)) start_of = IW'(rstart(i));
endfunction
function automatic logic [1:0] lg_of(input logic [4:0] r);
    lg_of = 0;
    for (int i = 0; i < NRAM; i++) if (r == 5'(i)) lg_of = 2'(rlg(i));
endfunction

// The bulk region of the access in hand, and the word's offset in it
reg [2:0] rw_bk = 0;
reg [IW-1:0] bk_off = 0;
function automatic logic [2:0] bk_of(input logic [IW-1:0] w);
    bk_of = 0;
    for (int b = 0; b < NBK; b++) if (w >= IW'(bstart(b))) bk_of = 3'(b);
endfunction
function automatic logic [IW-1:0] bstart_of(input logic [2:0] b);
    bstart_of = 0;
    for (int i = 0; i < NBK; i++) if (b == 3'(i)) bstart_of = IW'(bstart(i));
endfunction
function automatic logic [1:0] chip_of(input logic [2:0] b);
    chip_of = 0;
    for (int i = 0; i < NBK; i++) if (b == 3'(i)) chip_of = 2'(BK_CHIP[i]);
endfunction
function automatic logic [24:0] base_of(input logic [2:0] b);
    base_of = 0;
    for (int i = 0; i < NBK; i++) if (b == 3'(i)) base_of = 25'(BK_BASE[i]);
endfunction

assign ss_at_go = st == S_RESTORE && !rest_req && !ss_restore;

// ss_shift_CLK_48M enables every flop of the CLK_48M chain: too wide for the one CLK_96M period from an act edge to
// the CLK_48M edge it shifts on. So it is registered a CLK_96M cycle early, on the CLK_48M edge before, with the value
// the act edge would give it, and has two periods (a multicycle in the build's SDC). The CLK_48M flops see it on the
// same edges as an enable registered on the act edge; the engine's own work stays on the act edge. S_GAP with gap 3
// on a CLK_48M edge goes to S_CHAIN, which shifts on the act edge right after
always @(posedge CLK_96M) if (at48)
    ss_shift_CLK_48M <= ch == 0 && ((st == S_CHAIN && ch_i != ch_n) || (st == S_GAP && gap == 3));

wire [17:0] rw_ent  = {1'b0, rw_off} << rw_lg | 18'(rw_k);
wire        rw_last = rw_k == (2'd1 << rw_lg) - 2'd1;
wire  [4:0] rw_sh   = {rw_k, 3'd0} << (rw_lg == 2 ? 0 : 1);   // the entry's bit offset in the word: 8 k or 16 k

always @(posedge CLK_96M) begin
    cb_w <= 0;

    if (st_new) begin
        savestate_start_ok  <= 0;
        savestate_start_err <= 0;
        if (st == S_RUN) begin
            savestate_start_busy <= 1;
            arm <= 1;
            loading <= 0;
            wait_q <= 0;
            st <= S_FREEZE;
        end else savestate_start_err <= 1;
    end
    if (ld_new) begin
        savestate_load_ok  <= 0;
        savestate_load_err <= 0;
        if (ld_done) begin                     // every word came before the command
            savestate_load_ok  <= !ld_bad;
            savestate_load_err <= ld_bad;
            ld_done <= 0;
        end else begin
            savestate_load_busy <= 1;
            ld_cmd <= 1;
        end
    end

    case (st)
    S_RUN: if (br_pend) begin
        br_pend <= 0;
        if (acc_we) begin                      // a load's first write: freeze, then take it
        arm <= 1;
        loading <= 1;
        ld_bad <= 0;
        ld_count <= 0;
        ld_done <= 0;
        wait_q <= 0;
        cur_idx <= acc_idx;
        cur_we <= 1;
        cur_data <= acc_data;
        st <= S_FREEZE;
        end
    end

    S_FREEZE: begin
        wait_q <= wait_q + 1'd1;
        if (ss_freeze) begin
            hold <= 1;
            arm  <= 0;
            if (loading) st <= S_ACC;          // the write that froze it
            else begin
                ch <= 0; ch_in <= 0; ch_acc <= 0; gap <= 0;
                st <= S_GAP;
            end
        end else if (&wait_q) begin            // never quiet: give up, nothing touched
            arm <= 0;
            savestate_start_busy <= 0;
            savestate_start_err  <= !loading;
            if (loading) begin
                ld_bad <= 1;
                st <= S_RELEASE;
            end else st <= S_RUN;
        end
    end

    // Before each chain: its first buffer word on the RAM's output
    S_GAP: begin
        cb_a <= ch_base;
        ch_i <= 0;
        gap <= gap + 1'd1;
        if (gap == 3) st <= S_CHAIN;
    end

    // Shift a chain round into the buffer (a save) or in from it (a load)
    S_CHAIN: if (ch_act) begin
        if (ch_i != ch_n) begin
            {ss_shift_CLK_96M, ss_shift_CLK_48M_neg} <= {ch == 2, ch == 1};
            if (!ch_in) begin
                ch_acc[ch_i[4:0]] <= ch_so;
                if (ch_i[4:0] == 31 || ch_i == ch_n - 1'd1) begin
                    cb_a <= ch_base + 9'(ch_i >> 5);
                    cb_d <= ch_acc | (32'(ch_so) << ch_i[4:0]);
                    cb_w <= 1;
                    ch_acc <= 0;
                end
            end else begin
                si_bit <= cb_q[ch_i[4:0]];
                cb_a   <= ch_base + 9'((ch_i + 1'd1) >> 5);   // the next bit's word, on cb_q by the next act edge
            end
            ch_i <= ch_i + 1'd1;
        end else begin
            {ss_shift_CLK_96M, ss_shift_CLK_48M_neg} <= 0;
            gap <= 0;
            if (ch != 2) begin
                ch <= ch + 1'd1;
                st <= S_GAP;
            end else if (ch_in) st <= S_RESTORE;
            else begin
                savestate_start_busy <= 0;     // saved: the Pocket reads the blob now
                savestate_start_ok   <= 1;
                idle <= 0;
                st <= S_WAIT;
            end
        end
    end else if (ch == 2) ss_shift_CLK_96M <= 0;   // CLK_96M's chain moves once per CLK_48M clock

    // Frozen, waiting for the Pocket's reads (a save) or writes (a load)
    S_WAIT: begin
        idle <= idle + 1'd1;
        if (br_pend) begin
            br_pend <= 0;
            idle <= 0;
            cur_idx <= acc_idx;
            cur_we <= acc_we;
            cur_data <= acc_data;
            st <= loading == acc_we ? S_ACC : S_WAIT;   // a write in a save or a read in a load is ignored
        end else if (loading && (ld_count == (IW+1)'(WORDS - HDR) || idle == 29'(IDLE))) begin
            if (hdr_ok && !ld_bad && ld_count == (IW+1)'(WORDS - HDR)) begin
                ch <= 0; ch_in <= 1; gap <= 0;
                st <= S_GAP;
            end else begin
                ld_bad <= 1;                   // a partial state, or none: released as it is, answered an error
                st <= S_RESTORE;
            end
        end else if (!loading && idle == 29'(IDLE)) st <= S_RESTORE;
    end

    S_ACC: begin
        rw_word <= 0;
        if (cur_idx < IW'(HDR)) st <= cur_we ? S_WAIT : S_DELIVER;     // the header: checked and made at clk_74a
        else if (cur_idx < IW'(HDR + WCH)) begin
            cb_a <= 9'(cur_idx - IW'(HDR));
            if (cur_we) begin
                cb_d <= cur_data;
                cb_w <= 1;
                ld_count <= ld_count + 1'd1;
                st <= S_WAIT;
            end else st <= S_BUF1;
        end else if (cur_idx < IW'(WORDS)) begin
            if (cur_we && !hdr_ok) begin
                ld_bad <= 1;                   // no RAM is written before a good header
                st <= S_WAIT;
            end else if (NBK != 0 && cur_idx >= IW'(BKSTART)) begin
                rw_bk <= bk_of(cur_idx);
                st <= S_BDEC;
            end else begin
                rw_ram <= ram_of(cur_idx);
                st <= S_DEC;
            end
        end else st <= cur_we ? S_WAIT : S_DELIVER;
    end

    S_DEC: begin
        rw_off  <= 17'(cur_idx - start_of(rw_ram));
        rw_lg   <= lg_of(rw_ram);
        rw_k    <= 0;
        rw_t    <= 0;
        rw_word <= cur_data;
        st <= S_RAM;
    end

    S_BUF1: st <= S_BUF2;
    S_BUF2: begin
        rw_word <= cb_q;
        st <= S_DELIVER;
    end

    // One or two entries over the save bus, each move on the CLK_96M edge between two CLK_48M edges: a read holds
    // ss_mem_rd two CLK_48M clocks (a cache on CLK_96M reads too), a write ss_mem_we one, as sim/ssxfer does
    S_RAM: if (!at48) begin
        rw_t <= rw_t + 1'd1;
        case (rw_t)
        0: begin
            ss_mem_sel   <= rw_ram;
            ss_mem_addr  <= rw_ent[15:0];
            ss_mem_wdata <= rw_lg == 0 ? cur_data[MDW-1:0] : rw_lg == 1 ? MDW'(cur_data[rw_sh +: 16]) : MDW'(cur_data[rw_sh +: 8]);
            ss_mem_rd    <= !cur_we;
            ss_mem_we    <= cur_we;
        end
        1: if (cur_we) begin
            ss_mem_we <= 0;
            rw_t <= 0;
            rw_k <= rw_k + 1'd1;
            if (rw_last) begin
                ld_count <= ld_count + 1'd1;
                st <= S_WAIT;
            end
        end
        2: begin
            ss_mem_rd <= 0;
            rw_t <= 0;
            rw_k <= rw_k + 1'd1;
            if (rw_lg == 0) rw_word <= 32'(ss_mem_rdata);
            else if (rw_lg == 1) rw_word[rw_sh +: 16] <= ss_mem_rdata[15:0];
            else rw_word[rw_sh +: 8] <= ss_mem_rdata[7:0];
            if (rw_last) st <= S_DELIVER;
        end
        default: ;
        endcase
    end

    S_BDEC: begin
        bk_off  <= cur_idx - bstart_of(rw_bk);
        rw_k    <= 0;
        rw_word <= cur_data;
        st <= S_BK;
    end

    // A bulk region: two 16-bit words a blob word, low half first. The mux ends an access with one clock of ack, and
    // takes no request on that clock
    S_BK: if (!ss_bk_req) begin
        ss_bk_req   <= 1;
        ss_bk_we    <= cur_we;
        ss_bk_chip  <= chip_of(rw_bk);
        ss_bk_addr  <= base_of(rw_bk) + 25'({bk_off, rw_k[0]});
        ss_bk_wdata <= rw_k[0] ? cur_data[31:16] : cur_data[15:0];
    end else if (ss_bk_ack) begin
        ss_bk_req <= 0;
        if (!cur_we) begin
            if (rw_k[0]) rw_word[31:16] <= ss_bk_rdata;
            else         rw_word[15:0]  <= ss_bk_rdata;
        end
        rw_k <= rw_k + 1'd1;
        if (rw_k[0]) begin
            if (cur_we) begin
                ld_count <= ld_count + 1'd1;
                st <= S_WAIT;
            end else st <= S_DELIVER;
        end
    end

    // A read's word, held until the next read's: the Pocket takes it during the next access, 1.18 us on
    S_DELIVER: begin
        rd_word <= rw_word;
        if (cur_idx == IW'(WORDS - 1)) idle <= 29'(IDLE) - 29'd256;   // the last word: release soon after
        st <= S_WAIT;
    end

    // The restore clock: one CLK_48M clock, from the falling edge after one CLK_48M edge to the next
    S_RESTORE: if (ss_go) begin
        rest_req <= 1;
        if (ss_restore) begin
            rest_req <= 0;
            st <= S_RELEASE;
        end
    end

    S_RELEASE: if (!ss_restore) begin
        hold <= 0;
        ch_in <= 0;
        if (loading) begin
            if (ld_cmd) begin
                savestate_load_busy <= 0;
                savestate_load_ok   <= !ld_bad;
                savestate_load_err  <= ld_bad;
                ld_cmd <= 0;
            end else ld_done <= 1;             // answered when the command comes
        end
        st <= S_RUN;
    end

    default: st <= S_RUN;
    endcase

    // Last, so an access arriving on the clock one is taken stays pending. A second one before the first is taken has
    // overwritten its fields: lost, which only a load can suffer (the freeze is still landing)
    if (br_new) begin
        br_pend <= 1;
        if (br_pend && loading && st != S_RUN) ld_bad <= 1;
    end
end

endmodule
