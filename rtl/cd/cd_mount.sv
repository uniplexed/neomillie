// SPDX-License-Identifier: GPL-3.0-only
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, version 3 of the License only.
//
// The TOC arithmetic is that of cdd_t::LoadCUE in megacdd.cpp of MiSTer's Main (GPL-3), as vendored in
// sim/cdd/mister/megacdd.cpp:177-231.

// The disc mount, at the bridge clock: what MiSTer's ARM does in cdd_t::Load. On cd_mount_req, sniff the
// picked file (slot 2), parse it if it is a CUE, open its BIN in slot 3 and build the TOC that cdd_drive
// reads. disc_loading is high from cd_mount_req to the end; disc_present only on success; a new cd_mount_req
// drops disc_present at once and starts again, after a command in flight has been answered.
//
// 1. Wait SWEEP_CLKS, two of apf_loader's data table sweeps, before sampling disc_size: cd_mount_req comes
//    one sweep before the size (apf_loader.sv:290-319). 0 is no disc.
// 2. Read the first min(disc_size, 2352) bytes of slot 2 into bank slot 0. MODE1 sync (00 FF x10 00) at
//    byte 0: a raw BIN, one data track of file 0 over its whole sectors (step 6, on slot 2). Else if the first 64 bytes are
//    printable ASCII, tab, CR or LF: a CUE. Else no disc (an ISO of 2,048-byte sectors, an audio BIN).
// 3. A CUE longer than MAX_CUE_BYTES, the bank's 4 x 2,352, is no disc. The rest is read in pieces of
//    min(disc_size - offset, 2352) into bank slots 1 to 3: byte i of the CUE is then bank word i / 4, lane
//    i % 4 of {b0, b1, b2, b3}. A read past the file's end is expected to fail, so none is asked for.
// 4. Parse, a line at a time, CR or LF ending a line, the last line ending with the file:
//      FILE "name" BINARY      (or an unquoted name) a second FILE, or another type, is no disc
//      TRACK nn MODE1/2352     nn must be the tracks so far + 1 and come after FILE; MODE1/2048 or any
//      TRACK nn AUDIO          other type is no disc
//      INDEX 00 mm:ss:ff       ends the track before, at mm:ss:ff + PREGAP so far, if it has no end yet
//      INDEX 01 mm:ss:ff       starts the TRACK above it: start = mm:ss:ff + PREGAP so far, file_lba =
//                              mm:ss:ff as written; ends the track before at start, if it has no end yet
//      PREGAP mm:ss:ff         adds to PREGAP so far: on the disc, not in the BIN
//    Any other line, an INDEX other than 00 and 01, and an INDEX or PREGAP line whose numbers do not parse,
//    are skipped. At most 99 tracks, all in file 1.
// 5. getfile slot 2: the picked CUE's path. Its part up to the last '/', then the FILE name, NUL-padded,
//    flags 0 and size 0, are the 66 words of the parameter struct. openfile slot 3; an error is no disc.
// 6. The last track ends at the BIN's sectors + PREGAP so far, as LoadCUE does. An .mlcd (first 12 bytes "MLZ" and a zero byte, a
//    sector count and the index's offset, big-endian) gives them in its header and sets disc_cz; for any other file they come from
//    a binary search of 2,352-byte reads of slot 3 for the last readable sector, 20 reads, up to 2^20 - 1
//    sectors (2.4 GB, so that offsets stay in 32 bits). A partial last sector is not counted. disc_bin_size
//    is not used: apf_loader captures it at every table sweep that shows slot 3, and the RTL cannot tell a
//    fresh size from a stale one. It is kept for the debug dump of Task 12. bin_sectors is that count, before PREGAP, found
//    the same way for a raw BIN on the picked file: the data file's size for cd_ring, set with disc_present and 0 without a disc.
//
// The TOC RAM: 128 entries of toc_entry_t, written here at clk_74a while disc_loading holds cdd_drive at
// TRAY, read at CLK_48M with one clock of latency. A sector of a PREGAP gap belongs to the track before and
// reads on in the BIN, so into the next track's start, as MiSTer does with one BIN: heard if an audio track has a PREGAP.
// rst must not rise with a cd_host command in flight unless cd_host is reset too.
//
// The wait counter's build times what a change of file would cost, for a CUE, before the probe, whose reads overwrite the CUE
// in the bank. 8 rounds: the BIN's openfile of step 5; a read of 2,352 bytes of it at 64 KB * round to bank slot 3, if a CUE of
// at most 3 x 2,352 bytes leaves that slot free; then, but for the last round, a getfile and an openfile of the CUE itself in
// slot 3. The BIN is what stays open. dbg_open has {BIN open, read, CUE open} per round in units of 4,096 clk_74a, 55 us: FFFF
// for a command answered with an error, FFFE for 3.6 s or more, 0 for one not run.
`include "cd_defs.svh"

module cd_mount import cd_defs::*; #(
    parameter int MAX_CUE_BYTES = 9408,
    parameter int SWEEP_CLKS    = 512
) (
    input             clk_74a,
    input             rst,
    input             mount_req,            // apf_loader's cd_mount_req, a pulse
    input      [31:0] disc_size,
    input      [31:0] disc_bin_size,        // unused, see above
    // cd_host's mount client and path buffer
    output reg        mr_req = 0,
    output reg  [1:0] mr_kind = 0,
    output reg [15:0] mr_slot = 0,
    output reg [31:0] mr_offset = 0,
    output reg [31:0] mr_len = 0,
    output reg  [1:0] mr_bank_slot = 0,
    input             mr_done,
    input       [2:0] mr_err,
    output reg  [7:0] path_addr = 0,
    output reg        path_wr = 0,
    output reg [31:0] path_wdata = 0,
    input      [31:0] path_q,
    output reg [11:0] bank_rd_addr_74 = 0,
    input      [31:0] bank_rd_q_74,
    // results
    output reg        disc_loading = 0,
    output reg        disc_present = 0,
    output reg  [6:0] track_count = 0,
    output reg [23:0] disc_end = 0,
    output reg [23:0] bin_sectors = 0,      // whole 2,352-byte sectors of the data file
    output reg        disc_cz = 0,          // the data file is an .mlcd: bin_sectors is its sector count, see cd_host.sv
    output reg [18:0] disc_cz_ix = 0,       // with disc_cz: the .mlcd index's byte offset / 2,048
    // TOC RAM
    input             CLK_48M,
    input       [6:0] toc_rd_track,
    output toc_entry_t toc_rd_entry,
`ifdef NEOGEO_WAIT_COUNTER
    output reg [0:23][15:0] dbg_open = 0,   // the times above
`endif
    output      [3:0] dbg_reason            // why the last mount ended, reason_t below: the wait counter's file
);

localparam int SECTOR      = 2352;
localparam int PROBE_BITS  = 20;
localparam logic [1:0] K_READ = 0, K_GETFILE = 1, K_OPENFILE = 2;

typedef enum logic [5:0] {
    M_IDLE, M_SWEEP, M_FIRST, M_BYTE_WAIT, M_SNIFF, M_PIECE, M_PARSE_RD, M_PARSE_CH,
    M_ACT1, M_ACT2, M_PARSE_END, M_GETFILE, M_SCAN, M_BUILD, M_BUILD_WR, M_OPEN, M_PROBE, M_PROBE_MUL, M_PROBE_RD,
    M_PROBE_RES, M_FINISH, M_FAIL, M_ISSUE, M_CMD, M_CZ, M_CZ_RES, M_CZ_W1, M_CZ_W2, M_CZ_W3, M_CZ_W4
`ifdef NEOGEO_WAIT_COUNTER
    , M_T_READ, M_T_READ_RES, M_T_NEXT, M_T_COPY0, M_T_COPY, M_T_COPY_WR, M_T_CUE
`endif
} mstate_t;

typedef enum logic [3:0] {
    P_LINE, P_KW, P_SKIP, P_FSP, P_FQ, P_FU, P_FT0, P_FT, P_NUM, P_TT0, P_TT, P_MSF
} pstate_t;

typedef enum logic [1:0] { L_FILE, L_TRACK, L_INDEX, L_PREGAP } line_t;

// For the bench and the debug dump: why the last mount ended
typedef enum logic [3:0] {
    R_NONE, R_OK, R_EMPTY, R_READ, R_NOT_CUE, R_TOO_LONG, R_SYNTAX, R_FILES, R_TRACK, R_NO_TRACK,
    R_GETFILE, R_PATH, R_OPEN, R_PROBE, R_RAW
} reason_t;

mstate_t   state = M_IDLE, ret = M_IDLE, after_byte = M_IDLE;
pstate_t   pstate = P_LINE;
line_t     line = L_FILE;
reason_t   reason = R_NONE;
assign dbg_reason = reason;

reg        again = 0;               // a mount request not yet started
`ifdef NEOGEO_WAIT_COUNTER
reg  [3:0] t_n = 0;                 // the round
reg [27:0] t_op = 0;                // clocks of the last command
wire [4:0] t_i = 5'(t_n) * 5'd3;
function automatic [15:0] t16(input [27:0] t);
    return t[27:12] >= 16'hFFFE ? 16'hFFFE : t[27:12];
endfunction
`endif
reg [13:0] size = 0;                // disc_size, when it is at most MAX_CUE_BYTES
reg        size_big = 0;            // disc_size > MAX_CUE_BYTES
reg [13:0] i = 0;                   // byte of the CUE, of the response, of the probe count
reg        eof = 0;
reg  [2:0] cmd_err = 0;
localparam int WAIT_BITS = $clog2(SWEEP_CLKS + 1);
reg [WAIT_BITS-1:0] wait_cnt = 0;

// Sniff
reg        sync_ok = 0, printable = 0;

// Parse
reg  [6:0] kw_m = 0;                // the token so far is a prefix of keyword K_* below
reg  [3:0] kw_len = 0;              // 11 or more: too long for any keyword
reg  [9:0] num = 0;
reg  [1:0] nd = 0;                  // digits so far, 3 at most
reg  [1:0] fi = 0;                  // field of mm:ss:ff
reg  [9:0] mm = 0, ss = 0;
reg  [1:0] idx = 0;                 // the INDEX number is {1, 0}
reg        resume_eol = 0;
reg [13:0] name_off = 0;
reg  [8:0] name_len = 0;
reg        files = 0;
reg  [6:0] ntracks = 0;
reg        track_open = 0, tr_audio = 0;
reg [23:0] pregap = 0;
// The track before, waiting for its end
reg        p_valid = 0, p_audio = 0, p_stop_set = 0;
reg [23:0] p_start = 0, p_stop = 0, p_file_lba = 0;

// Path
reg  [8:0] prefix = 0;
reg  [6:0] w = 0;                   // parameter struct word
reg  [1:0] k = 0;                   // byte in the word
reg        from_resp = 0;

// The probe, a binary search by successive approximation: lo is readable, lo + 2^pb is not (2^20 at the start), and the
// low pb bits of lo are 0, so the sector halfway is lo with bit pb - 1 set
reg [PROBE_BITS-1:0] lo = 0;
reg            [4:0] pb = 0;
wire [PROBE_BITS-1:0] mid = lo | PROBE_BITS'(1) << (pb - 1'd1);

function automatic [7:0] lane(input [31:0] q, input [1:0] n);
    return q[31 - 8 * n -: 8];
endfunction

wire [7:0] bank_byte = lane(bank_rd_q_74, i[1:0]);
wire [7:0] resp_byte = lane(path_q, i[1:0]);

// The character being parsed: the bank's byte, or the LF that ends the file
wire  [7:0] c    = eof ? 8'h0A : bank_byte;
wire        sp   = c == 8'h20 || c == 8'h09;
wire        eol  = c == 8'h0D || c == 8'h0A;
wire        sep  = sp || eol;
wire        dg   = c >= "0" && c <= "9";
// The keywords a token is matched against, a character at a time: kw_m[k] stays set while the token is a prefix of
// keyword k, and with kw_len equal to its length the token is that keyword
localparam int K_FILE = 0, K_TRACK = 1, K_INDEX = 2, K_PREGAP = 3, K_BINARY = 4, K_MODE1 = 5, K_AUDIO = 6;
function automatic logic kw_char(input [79:0] key, input int len, input [3:0] n, input [7:0] ch);
    return n < len && ch == key[8 * (len - 1 - n) +: 8];
endfunction
function automatic [6:0] kw_hit(input [3:0] n, input [7:0] ch);
    return {kw_char("AUDIO", 5, n, ch), kw_char("MODE1/2352", 10, n, ch), kw_char("BINARY", 6, n, ch),
            kw_char("PREGAP", 6, n, ch), kw_char("INDEX", 5, n, ch), kw_char("TRACK", 5, n, ch), kw_char("FILE", 4, n, ch)};
endfunction
wire  [9:0] num_next = (num << 3) + (num << 1) + 10'(c - "0");      // num * 10 + digit

// One shift-and-add multiplier, a bit of the constants a clock from bit 12 down, mb, for two products that are never
// needed at once: in M_ACT1 mm:ss:ff as an LBA, mm * 4500 + ss * 75 + ff (ff, num, added at bit 0, where 4500 has
// none), into lba_r; in M_PROBE_MUL the offset of sector mid - 1 of the BIN, (mid - 1) * 2352. Neither passes 2^32:
// mm, ss and ff are under 1,000, mid under 2^20
localparam logic [12:0] C_MM = 13'd4500, C_SS = 13'd75, C_SECTOR = 13'(SECTOR);
reg  [31:0] acc = 0;
reg   [3:0] mb = 0;
wire        m_probe = state == M_PROBE_MUL;
wire [31:0] m_a     = m_probe ? (C_SECTOR[mb] ? 32'(mid - 1'd1) : 32'd0) : mb == 0 ? 32'(num) : C_MM[mb] ? 32'(mm) : 32'd0;
wire [31:0] m_b     = !m_probe && C_SS[mb] ? 32'(ss) : 32'd0;
wire [31:0] m_next  = (acc << 1) + m_a + m_b;
wire [23:0] lba_r   = acc[23:0];
// The offset of the next CUE piece. In M_PIECE i is the piece, 0 to 3, and a CUE that gets past its first piece is at
// most MAX_CUE_BYTES, so its size fits in 14 bits there and in the parse
wire [13:0] next_piece = i[1:0] == 0 ? 14'(SECTOR) : i[1:0] == 1 ? 14'(2 * SECTOR) : i[1:0] == 2 ? 14'(3 * SECTOR) :
                         14'(4 * SECTOR);
wire [13:0] cue_size   = size;
`ifdef VERILATOR
initial if (MAX_CUE_BYTES > 4 * SECTOR) $fatal(1, "cd_mount: MAX_CUE_BYTES over the bank's 4 x 2,352 bytes");
`endif

// The byte of the new path being built: the response's below prefix, the name from the CUE, then 0
wire [13:0] name_src  = name_off + (i - 14'(prefix));
wire        in_name   = 9'(i) - prefix < name_len;
wire  [7:0] build_byte = w >= 64 ? 8'd0 : from_resp ? resp_byte : in_name ? lane(bank_rd_q_74, name_src[1:0]) : 8'd0;

// PREGAP so far plus an INDEX's time, or in M_FINISH plus the BIN's sectors
wire [23:0] pg_sum    = pregap + (state == M_FINISH ? 24'(lo) : lba_r);
wire [23:0] last_stop = p_stop_set ? p_stop : pg_sum;

// The TOC RAM's write port, straight from the state, so that the M10K's own input registers hold it: the track before,
// closed by an INDEX 01 in M_ACT2, and in M_FINISH the last track or a raw BIN's one
wire        toc_raw = sync_ok && ntracks == 0;
wire        toc_we  = state == M_FINISH || (state == M_ACT2 && line != L_PREGAP && idx[1] && track_open &&
                                            ntracks != 7'd99 && p_valid);
wire  [6:0] toc_wa  = state == M_FINISH && toc_raw ? 7'd0 : ntracks - 1'd1;
toc_entry_t toc_wd;
assign toc_wd = state != M_FINISH ? {p_audio, 7'd1, p_start, p_stop_set ? p_stop : pg_sum, p_file_lba} :
                toc_raw ? {1'b0, 7'd0, 24'd0, 24'(lo), 24'd0} : {p_audio, 7'd1, p_start, last_stop, p_file_lba};

always @(posedge clk_74a) begin
    path_wr <= 0;

    case (state)
        M_IDLE: ;

        M_SWEEP:
            if (wait_cnt != 0) wait_cnt <= wait_cnt - 1'd1;
            else begin
                size     <= disc_size[13:0];
                size_big <= disc_size > MAX_CUE_BYTES;
                if (disc_size == 0) begin
                    reason <= R_EMPTY;
                    state  <= M_FAIL;
                end
                else begin
                    mr_kind      <= K_READ;
                    mr_slot      <= 16'd2;
                    mr_offset    <= 0;
                    mr_len       <= 32'(disc_size < SECTOR ? disc_size[11:0] : 12'(SECTOR));
                    mr_bank_slot <= 0;
                    ret          <= M_FIRST;
                    state        <= M_ISSUE;
                end
            end

        // The first piece is in bank slot 0: look at its first 64 bytes
        M_FIRST:
            if (cmd_err != 0) begin
                reason <= R_READ;
                state  <= M_FAIL;
            end
            else begin
                sync_ok         <= size_big || size >= 12;
                printable       <= 1;
                i               <= 0;
                bank_rd_addr_74 <= 0;
                after_byte      <= M_SNIFF;
                state           <= M_BYTE_WAIT;
            end

        // One clock for the RAM to answer the address set with the state before
        M_BYTE_WAIT: state <= after_byte;

        M_SNIFF: begin
            if (i < 12 && bank_byte != ((i == 0 || i == 11) ? 8'h00 : 8'hFF)) sync_ok <= 0;
            if (!((bank_byte >= 8'h20 && bank_byte <= 8'h7E) || bank_byte == 8'h09 || bank_byte == 8'h0A || bank_byte == 8'h0D))
                printable <= 0;
            if (i == 63 || (!size_big && i + 1'd1 == size)) begin
                after_byte <= M_PIECE;  // decided there, with this byte counted
                state      <= M_BYTE_WAIT;
                i          <= 0;
            end
            else begin
                i               <= i + 1'd1;
                bank_rd_addr_74 <= 12'((i + 1'd1) >> 2);
                state           <= M_BYTE_WAIT;
            end
        end

        // Decide, then read the CUE's pieces after the first
        M_PIECE:
            if (i == 0 && sync_ok) begin
                lo    <= 0;                 // the same search as a CUE's BIN, on the picked file
                pb    <= 5'(PROBE_BITS);
                state <= M_PROBE;
            end
            else if (i == 0 && !printable) begin
                reason <= R_NOT_CUE;
                state  <= M_FAIL;
            end
            else if (i == 0 && size_big) begin
                reason <= R_TOO_LONG;
                state  <= M_FAIL;
            end
            else if (i != 0 && cmd_err != 0) begin
                reason <= R_READ;
                state  <= M_FAIL;
            end
            else if (next_piece < cue_size) begin
                i            <= i + 1'd1;
                mr_kind      <= K_READ;
                mr_slot      <= 16'd2;
                mr_offset    <= 32'(next_piece);
                mr_len       <= cue_size - next_piece < SECTOR ? 32'(12'(cue_size - next_piece)) : SECTOR;
                mr_bank_slot <= 2'(i + 1'd1);
                ret          <= M_PIECE;
                state        <= M_ISSUE;
            end
            else begin
                i          <= 0;
                eof        <= 0;
                pstate     <= P_LINE;
                files      <= 0;
                ntracks    <= 0;
                track_open <= 0;
                pregap     <= 0;
                p_valid    <= 0;
                state      <= M_PARSE_RD;
            end

        // ---- The CUE, a character at a time ----
        M_PARSE_RD:
            if (i == cue_size) begin
                eof   <= 1;             // the file ends the last line, as an LF
                state <= M_PARSE_CH;
            end
            else begin
                bank_rd_addr_74 <= 12'(i >> 2);
                after_byte      <= M_PARSE_CH;
                state           <= M_BYTE_WAIT;
            end

        // The next state is set first: a fail or the end of an INDEX line below overrides it
        M_PARSE_CH: begin
            state <= eof ? M_PARSE_END : M_PARSE_RD;
            i     <= i + 1'd1;
            case (pstate)
                P_LINE:
                    if (!sep) begin
                        kw_m   <= kw_hit(0, c);
                        kw_len <= 1;
                        pstate <= P_KW;
                    end

                P_KW:
                    if (!sep) begin
                        kw_m   <= kw_m & kw_hit(kw_len, c);
                        kw_len <= kw_len == 4'd15 ? kw_len : kw_len + 1'd1;
                    end
                    else if (kw_len == 4 && kw_m[K_FILE]) begin
                        line   <= L_FILE;
                        pstate <= P_FSP;
                        if (eol) begin
                            reason <= R_SYNTAX;
                            state  <= M_FAIL;
                        end
                    end
                    else if (kw_len == 5 && kw_m[K_TRACK]) begin
                        line   <= L_TRACK;
                        num    <= 0;
                        nd     <= 0;
                        pstate <= P_NUM;
                        if (eol) begin
                            reason <= R_SYNTAX;
                            state  <= M_FAIL;
                        end
                    end
                    else if (kw_len == 5 && kw_m[K_INDEX]) begin
                        line   <= L_INDEX;
                        num    <= 0;
                        nd     <= 0;
                        pstate <= eol ? P_LINE : P_NUM;
                    end
                    else if (kw_len == 6 && kw_m[K_PREGAP]) begin
                        line   <= L_PREGAP;
                        num    <= 0;
                        nd     <= 0;
                        fi     <= 0;
                        pstate <= eol ? P_LINE : P_MSF;
                    end
                    else pstate <= (eol ? P_LINE : P_SKIP);

                P_SKIP: if (eol) pstate <= P_LINE;

                // FILE: the name, quoted or not, then its type
                P_FSP:
                    if (eol) begin
                        reason <= R_SYNTAX;
                        state  <= M_FAIL;
                    end
                    else if (c == "\"") begin
                        name_off <= i + 1'd1;
                        name_len <= 0;
                        pstate   <= P_FQ;
                    end
                    else if (!sp) begin
                        name_off <= i;
                        name_len <= 1;
                        pstate   <= P_FU;
                    end

                P_FQ, P_FU:
                    if (eol || name_len == 9'd255) begin
                        reason <= R_SYNTAX;
                        state  <= M_FAIL;
                    end
                    else if (pstate == P_FQ ? c == "\"" : sp) pstate <= P_FT0;
                    else name_len <= name_len + 1'd1;

                P_FT0, P_TT0:
                    if (eol) begin
                        reason <= R_SYNTAX;
                        state  <= M_FAIL;
                    end
                    else if (!sp) begin
                        kw_m   <= kw_hit(0, c);
                        kw_len <= 1;
                        pstate <= pstate == P_FT0 ? P_FT : P_TT;
                    end

                P_FT:
                    if (!sep) begin
                        kw_m   <= kw_m & kw_hit(kw_len, c);
                        kw_len <= kw_len == 4'd15 ? kw_len : kw_len + 1'd1;
                    end
                    else if (!(kw_len == 6 && kw_m[K_BINARY])) begin
                        reason <= R_SYNTAX;
                        state  <= M_FAIL;
                    end
                    else if (files) begin
                        reason <= R_FILES;
                        state  <= M_FAIL;
                    end
                    else begin
                        files  <= 1;
                        pregap <= 0;
                        pstate <= (eol ? P_LINE : P_SKIP);
                    end

                // TRACK nn or INDEX nn
                P_NUM:
                    if (dg) begin
                        num <= nd == 3 ? num : num_next;
                        nd  <= nd == 3 ? nd : nd + 1'd1;
                    end
                    else if (!(sp && nd == 0)) begin
                        if (nd == 0 || !sep) begin
                            if (line == L_TRACK) begin
                                reason <= R_SYNTAX;
                                state  <= M_FAIL;
                            end
                            else pstate <= (eol ? P_LINE : P_SKIP);
                        end
                        else if (line == L_TRACK) begin
                            if (!files || num != 10'(ntracks) + 1'd1 || eol) begin
                                reason <= R_TRACK;
                                state  <= M_FAIL;
                            end
                            else pstate <= P_TT0;
                        end
                        else begin
                            idx    <= {num == 1, num == 0};
                            num    <= 0;
                            nd     <= 0;
                            fi     <= 0;
                            pstate <= eol ? P_LINE : P_MSF;
                        end
                    end

                P_TT:
                    if (!sep) begin
                        kw_m   <= kw_m & kw_hit(kw_len, c);
                        kw_len <= kw_len == 4'd15 ? kw_len : kw_len + 1'd1;
                    end
                    else if (kw_len == 10 && kw_m[K_MODE1]) begin
                        track_open <= 1;
                        tr_audio   <= 0;
                        pstate     <= (eol ? P_LINE : P_SKIP);
                    end
                    else if (kw_len == 5 && kw_m[K_AUDIO]) begin
                        track_open <= 1;
                        tr_audio   <= 1;
                        pstate     <= (eol ? P_LINE : P_SKIP);
                    end
                    else begin
                        reason <= R_TRACK;
                        state  <= M_FAIL;
                    end

                // mm:ss:ff
                P_MSF:
                    if (dg) begin
                        num <= nd == 3 ? num : num_next;
                        nd  <= nd == 3 ? nd : nd + 1'd1;
                    end
                    else if (c == ":" && nd != 0 && fi != 2) begin
                        if (fi == 0) mm <= num;
                        else ss <= num;
                        fi  <= fi + 1'd1;
                        num <= 0;
                        nd  <= 0;
                    end
                    else if (sp && nd == 0 && fi == 0) ;
                    else if (sep && nd != 0 && fi == 2) begin
                        resume_eol <= eol;
                        acc        <= 0;
                        mb         <= 4'd12;
                        state      <= M_ACT1;
                    end
                    else pstate <= (eol ? P_LINE : P_SKIP);

                default: pstate <= P_LINE;
            endcase
        end

        // M_ACT1: an INDEX or PREGAP line is complete, num is ff: its LBA into lba_r. M_PROBE_MUL: the probe's offset
        M_ACT1, M_PROBE_MUL: begin
            acc <= m_next;
            mb  <= mb - 1'd1;
            if (mb == 0) state <= m_probe ? M_PROBE_RD : M_ACT2;
        end

        M_ACT2: begin
            pstate <= resume_eol ? P_LINE : P_SKIP;
            state  <= eof ? M_PARSE_END : M_PARSE_RD;
            if (line == L_PREGAP) pregap <= pg_sum;
            else if (idx[0]) begin
                if (p_valid && !p_stop_set) begin
                    p_stop     <= pg_sum;
                    p_stop_set <= 1;
                end
            end
            else if (idx[1]) begin
                if (!track_open || ntracks == 7'd99) begin
                    reason <= R_TRACK;
                    state  <= M_FAIL;
                end
                else begin
                    p_valid    <= 1;
                    p_audio    <= tr_audio;
                    p_start    <= pg_sum;
                    p_file_lba <= lba_r;
                    p_stop_set <= 0;
                    ntracks    <= ntracks + 1'd1;
                    track_open <= 0;
                end
            end
        end

        M_PARSE_END:
            if (!files) begin
                reason <= R_FILES;
                state  <= M_FAIL;
            end
            else if (!p_valid) begin
                reason <= R_NO_TRACK;
                state  <= M_FAIL;
            end
            else begin
                mr_kind <= K_GETFILE;
                mr_slot <= 16'd2;
                ret     <= M_GETFILE;
                state   <= M_ISSUE;
            end

        // ---- The BIN's path ----
        M_GETFILE:
            if (cmd_err != 0) begin
                reason <= R_GETFILE;
                state  <= M_FAIL;
            end
            else begin
                i          <= 0;
                prefix     <= 0;
                path_addr  <= 8'h80;
                after_byte <= M_SCAN;
                state      <= M_BYTE_WAIT;
            end

        // Find the NUL and the last '/' of the response
        M_SCAN:
            if (resp_byte == 0) begin
                state <= M_BUILD;
                w     <= 0;
                k     <= 0;
                i     <= 0;
                if (10'(prefix) + 10'(name_len) > 10'd255) begin
                    reason <= R_PATH;
                    state  <= M_FAIL;
                end
            end
            else if (i == 14'd511) begin
                reason <= R_PATH;
                state  <= M_FAIL;
            end
            else begin
                if (resp_byte == "/") prefix <= 9'(i + 1'd1);
                i          <= i + 1'd1;
                path_addr  <= {1'b1, 7'((i + 1'd1) >> 2)};
                after_byte <= M_SCAN;
                state      <= M_BYTE_WAIT;
            end

        // Byte i of the new path: the response's below prefix, then the name from the CUE in the bank, then 0.
        // The source's address goes out here, its byte is taken in M_BUILD_WR
        M_BUILD: begin
            from_resp <= 0;
            if (w < 64 && 9'(i) < prefix) begin
                from_resp <= 1;
                path_addr <= {1'b1, 7'(i >> 2)};
            end
            else if (w < 64 && in_name)
                bank_rd_addr_74 <= 12'(name_src >> 2);
            after_byte <= M_BUILD_WR;
            state      <= M_BYTE_WAIT;
        end

        M_BUILD_WR: begin
            path_wdata <= {path_wdata[23:0], build_byte};     // the word, written with its last byte
            i     <= i + 1'd1;
            k     <= k + 1'd1;
            state <= M_BUILD;
            if (k == 3) begin
                path_addr  <= {1'b0, w};
                path_wr    <= 1;
                w          <= w + 1'd1;
                if (w == 7'd65) begin
                    mr_kind <= K_OPENFILE;
                    mr_slot <= 16'd3;
                    ret     <= M_OPEN;
                    state   <= M_ISSUE;
                end
            end
        end

        M_OPEN:
            if (cmd_err != 0) begin
                reason <= R_OPEN;
                state  <= M_FAIL;
            end
            else begin
                lo    <= 0;
                pb    <= 5'(PROBE_BITS);
`ifdef NEOGEO_WAIT_COUNTER
                dbg_open[t_i] <= t16(t_op);
                state <= M_T_READ;
`else
                state <= M_CZ;
`endif
            end

`ifdef NEOGEO_WAIT_COUNTER
        // ---- The openfile test, see the top of this file ----
        M_T_READ:
            if (disc_size > 32'(3 * SECTOR)) state <= M_T_NEXT;
            else begin
                mr_kind      <= K_READ;
                mr_slot      <= 16'd3;
                mr_offset    <= 32'(t_n) << 16;
                mr_len       <= SECTOR;
                mr_bank_slot <= 2'd3;
                ret          <= M_T_READ_RES;
                state        <= M_ISSUE;
            end

        M_T_READ_RES: begin
            dbg_open[t_i + 1'd1] <= cmd_err != 0 ? 16'hFFFF : t16(t_op);
            state                <= M_T_NEXT;
        end

        M_T_NEXT:
            if (t_n == 4'd7) state <= M_CZ;
            else begin
                mr_kind <= K_GETFILE;
                mr_slot <= 16'd2;
                ret     <= M_T_COPY0;
                state   <= M_ISSUE;
            end

        M_T_COPY0: begin
            w     <= 0;
            state <= M_T_COPY;
        end

        // The response's path into the parameter struct, flags and size 0: the CUE's own path
        M_T_COPY: begin
            path_addr  <= {1'b1, w};
            after_byte <= M_T_COPY_WR;
            state      <= M_BYTE_WAIT;
        end

        M_T_COPY_WR: begin
            path_addr  <= {1'b0, w};
            path_wdata <= w < 7'd64 ? path_q : 32'd0;
            path_wr    <= 1;
            w          <= w + 1'd1;
            state      <= M_T_COPY;
            if (w == 7'd65) begin
                mr_kind <= K_OPENFILE;
                mr_slot <= 16'd3;
                ret     <= M_T_CUE;
                state   <= M_ISSUE;
            end
        end

        // The BIN again, through M_GETFILE and M_OPEN: a failure there is a failed mount, as for the first
        M_T_CUE: begin
            dbg_open[t_i + 2'd2] <= cmd_err != 0 ? 16'hFFFF : t16(t_op);
            t_n     <= t_n + 1'd1;
            mr_kind <= K_GETFILE;
            mr_slot <= 16'd2;
            ret     <= M_GETFILE;
            state   <= M_ISSUE;
        end

`endif
        // ---- An .mlcd names its sector count and its index in its first 12 bytes: "MLZ" and a zero byte, the count and the index's
        // byte offset, big-endian ----
        M_CZ: begin
            mr_kind      <= K_READ;
            mr_slot      <= 16'd3;
            mr_offset    <= 0;
            mr_len       <= 32'd12;
            mr_bank_slot <= 0;
            ret          <= M_CZ_RES;
            state        <= M_ISSUE;
        end

        // A file shorter than 12 bytes fails the read: not an .mlcd
        M_CZ_RES:
            if (cmd_err != 0) state <= M_PROBE;
            else begin
                bank_rd_addr_74 <= 0;
                state           <= M_CZ_W1;
            end

        // cd_host's port A reads word 0 on this clock, word 1 on the next, word 2 on the one after
        M_CZ_W1: begin
            bank_rd_addr_74 <= 12'd1;
            state           <= M_CZ_W2;
        end

        M_CZ_W2: begin
            bank_rd_addr_74 <= 12'd2;
            state           <= bank_rd_q_74 == 32'h4D4C_5A00 ? M_CZ_W3 : M_PROBE;
        end

        M_CZ_W3:
            if (bank_rd_q_74 == 0 || bank_rd_q_74[31:PROBE_BITS] != 0) begin
                reason <= R_PROBE;
                state  <= M_FAIL;
            end
            else begin
                lo    <= PROBE_BITS'(bank_rd_q_74);
                state <= M_CZ_W4;
            end

        // The index at a multiple of 2,048 bytes, under 2^30
        M_CZ_W4:
            if (bank_rd_q_74[10:0] != 0 || bank_rd_q_74[31:30] != 0) begin
                reason <= R_PROBE;
                state  <= M_FAIL;
            end
            else begin
                disc_cz_ix <= bank_rd_q_74[29:11];
                disc_cz    <= 1;
                state      <= M_FINISH;
            end

        // ---- The BIN's sectors: lo readable for sure, lo + 2^pb not ----
        M_PROBE:
            if (pb == 0) begin
                if (lo == 0) begin
                    reason <= R_PROBE;
                    state  <= M_FAIL;
                end
                else state <= M_FINISH;
            end
            else begin
                acc   <= 0;
                mb    <= 4'd12;
                state <= M_PROBE_MUL;
            end

        // Sector mid - 1
        M_PROBE_RD: begin
            mr_kind      <= K_READ;
            mr_slot      <= sync_ok ? 16'd2 : 16'd3;    // a raw BIN is the picked file
            mr_offset    <= acc;
            mr_len       <= SECTOR;
            mr_bank_slot <= 0;
            ret          <= M_PROBE_RES;
            state        <= M_ISSUE;
        end

        M_PROBE_RES: begin
            if (cmd_err == 0) lo <= mid;
            pb    <= pb - 1'd1;
            state <= M_PROBE;
        end

        // ---- Results ----
        M_FINISH: begin
            state  <= M_IDLE;
            reason <= R_OK;
            if (toc_raw) begin
                // A raw BIN: file 0 is the picked file itself
                track_count  <= 1;
                disc_end     <= 24'(lo);
                bin_sectors  <= 24'(lo);
                disc_present <= 1;
                disc_loading <= 0;
            end
            else begin
                track_count  <= ntracks;
                disc_end     <= last_stop;
                bin_sectors  <= 24'(lo);
                disc_present <= 1;
                disc_loading <= 0;
            end
        end

        M_FAIL: begin
            disc_present <= 0;
            disc_loading <= 0;
            track_count  <= 0;
            disc_end     <= 0;
            bin_sectors  <= 0;
            disc_cz      <= 0;
            state        <= M_IDLE;
        end

        // ---- A cd_host command: mr_done has fallen since the last one ----
        M_ISSUE:
            if (!mr_done) begin
                mr_req <= 1;
                state  <= M_CMD;
`ifdef NEOGEO_WAIT_COUNTER
                t_op   <= 0;
`endif
            end

        M_CMD:
            if (mr_done) begin
                cmd_err <= mr_err;
                mr_req  <= 0;
                state   <= ret;
            end

        default: state <= M_IDLE;
    endcase

`ifdef NEOGEO_WAIT_COUNTER
    if (state == M_CMD && !(&t_op)) t_op <= t_op + 1'd1;
`endif
    // A new request: drop the disc now, start once no command is in flight
    if (mount_req) begin
        again        <= 1;
        disc_present <= 0;
        disc_loading <= 1;
    end
    // Not in M_ISSUE either: it may raise mr_req on this very clock, which the restart would leave high
    if ((again || mount_req) && !mr_req && state != M_CMD && state != M_ISSUE) begin
        again        <= 0;
        disc_present <= 0;
        disc_cz      <= 0;
        disc_loading <= 1;
        sync_ok      <= 0;
        ntracks      <= 0;
        reason       <= R_NONE;
        wait_cnt     <= WAIT_BITS'(SWEEP_CLKS);
        state        <= M_SWEEP;
`ifdef NEOGEO_WAIT_COUNTER
        t_n          <= 0;
        dbg_open     <= 0;
`endif
    end

    if (rst) begin
        state        <= M_IDLE;
        again        <= 0;
        mr_req       <= 0;
        disc_present <= 0;
        disc_loading <= 0;
        track_count  <= 0;
        disc_end     <= 0;
        bin_sectors  <= 0;
        disc_cz      <= 0;
    end
end

// ---- TOC RAM ----
(* ramstyle = "M10K, no_rw_check" *) toc_entry_t toc [0:127];

always @(posedge clk_74a) if (toc_we) toc[toc_wa] <= toc_wd;
always @(posedge CLK_48M) toc_rd_entry <= toc[toc_rd_track];

endmodule
