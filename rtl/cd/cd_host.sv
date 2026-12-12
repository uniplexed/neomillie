// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// The command sequence follows Analogue's target command documentation and core_bridge_cmd.v; the shape
// of one owner for the target commands, the bank at bridge 0x7000_{slot}000 and the parameter struct
// layout were read in neutralinsomniac's openfpga-megacd as a design reference, no code copied.

// The one owner of the APF target commands in the CD build: data-slot read, getfile and openfile for
// cd_mount and cd_fetch, and the wait counter's slot write. One command in flight at a time. The host's
// data lands in the sector bank, and the parameter and response structs live here too.
//
// Clients:
//   mount (clk_74a)   mr_req is a level held until mr_done; mr_done stays high until mr_req falls, so a
//                     request is never taken twice. mr_err is the command's target_dataslot_err.
//   fetch (CLK_48M)   fr_req toggles, one request outstanding; fr_done takes the value fr_req had when the
//                     request was taken, once the read is over, and fr_err is set before. fr_slot, fr_offset, fr_bridge and fr_len are held from the toggle to fr_done.
//   wait (clk_74a)    ws_req is the wait counter's save_now: each rising edge asks for one write of slot
//                     0x103, offset 0, from 0x8000_0000, 4,096 bytes; ws_done pulses at its end, with ws_err.
// Order when idle: the fetch, unless a mount openfile is also pending (an openfile goes first and is never
// split from the reads that follow it); then the mount; then the slot write. A done with err != 0 is passed
// on and nothing else: the clients never mark a bank slot valid from it.
//
// Command handshake with core_bridge_cmd.v (:474-563): the command line's rising edge queues the command;
// done falls when it starts (TARG_ST_DATASLOTOP) and rises with err when the host answers. The line falls
// once done has fallen. done is high between commands, so "low, then high" is this command's answer.
// core_bridge_cmd has no reset: rst must not rise with a command in flight (core_top.v ties it low).
//
// Sector bank: 6 slots x 588 words and a landing area of 568 for compressed discs (below), in one M10K RAM of
// 4,096 words, linear (a leg of an LZMA group takes all of it, while cd_ring is the source and no slot is in use): slot s word w is s * 588 + w,
// which is what bank_rd_addr and bank_rd_addr_74 take. The host writes slot s at bridge 0x7000_s000 + 4w,
// a word {b0, b1, b2, b3} as the bridge carries it (bridge_endian_little = 0). Port A (clk_74a) takes the
// host's writes and cd_mount's reads, a write first: bank_rd_q_74 is the word of bank_rd_addr_74 one clock
// later, except after a clock that wrote, and the host writes the bank only during a read command, when
// cd_mount waits. Port B reads at CLK_48M, one clock of latency.
//
// Path buffer, two M10K RAMs of 128 words behind one port: path_addr[7] = 0 is the parameter struct at
// 0x7100_0000 (path 256 bytes, flags at 0x100, size at 0x104), written by cd_mount through path_wr and read
// by the host through the bridge; path_addr[7] = 1 is the response struct at 0x7100_0400, written by the
// host and read by cd_mount on path_q, one clock of latency. cd_mount writes all 66 words of the parameter
// struct before an openfile, so nothing of an earlier path is left. 0x7100_xxxx writes reach apf_loader's
// save path too (0x6 and 0x7), harmless in the CD build, which has no backup RAM; 0x70 and 0x71 are no slot.
// The bridge reads 0x7100_0000-0x01FF here, loaded on the strobe like core_bridge_cmd.v (bridge_bfm.sv: the host
// allows for a one-read lag); core_top.v muxes 0x71 to this module.
//
// Clock crossings: fr_req, CLK_48M to clk_74a, two flops; fr_slot, fr_offset, fr_bridge, fr_len are sampled
// after it and held by the client. fr_done, clk_74a to CLK_48M, two flops; fr_err is set a clock before
// fr_done toggles and held until the next request. bank port B is a dual-clock RAM read.
module cd_host (
    input             clk_74a,
    input             CLK_48M,
    input             rst,
    // APF, clk_74a
    output reg        target_dataslot_read = 0,
    output reg        target_dataslot_getfile = 0,
    output reg        target_dataslot_openfile = 0,
    output reg        target_dataslot_write = 0,
    input             target_dataslot_ack,
    input             target_dataslot_done,
    input       [2:0] target_dataslot_err,
    output reg [15:0] target_dataslot_id = 0,
    output reg [31:0] target_dataslot_slotoffset = 0,
    output reg [31:0] target_dataslot_bridgeaddr = 0,
    output reg [31:0] target_dataslot_length = 0,
    output     [31:0] target_buffer_param_struct,
    output     [31:0] target_buffer_resp_struct,
    input      [31:0] bridge_addr,
    input             bridge_wr,
    input      [31:0] bridge_wr_data,
    input             bridge_rd,
    output reg [31:0] bridge_rd_data = 0,
    // mount client, clk_74a
    input             mr_req,
    input       [1:0] mr_kind,          // 0 read, 1 getfile, 2 openfile
    input      [15:0] mr_slot,
    input      [31:0] mr_offset,
    input      [31:0] mr_len,
    input       [1:0] mr_bank_slot,
    output reg        mr_done = 0,
    output reg  [2:0] mr_err = 0,
    // apf_loader's save on Reset Core owns the host's commands while rs_hold, from the first clock rs_free is seen with it
    input             rs_hold,
    output            rs_free,
    // the disc's data file is an .mlcd (cd_mount, clk_74a): a fetch of slot 3 names a sector, see below
    input             cz,
    input      [18:0] cz_ix,            // its index's byte offset / 2,048
    // fetch client, CLK_48M
    input             fr_req,
    input      [15:0] fr_slot,
    input      [31:0] fr_offset,
    input      [31:0] fr_bridge,        // bridge address the data goes to
    input      [31:0] fr_len,           // bytes to read
    output            fr_done,
    output            fr_err,
    input      [23:0] fr_lba,           // CLK_48M, held as fr_offset is: cd_ring's first sector of the 16 asked for
    // cd_mlz.sv, CLK_48M: a leg of an LZMA group is in the bank, bank words 0 to 4,095
    output reg        zd_req = 0,       // toggles
    output reg        zd_first = 0,     // 1 the group's first leg, 0 its second
    input             zd_done, zd_more, zd_err,
    input             zb_sel,           // CLK_48M: port B's address is zb_addr, not bank_rd_addr
    input      [11:0] zb_addr,
`ifdef NEOGEO_WAIT_COUNTER
    // the wait counter's slot write, clk_74a
    input             ws_req,
    output reg        ws_done = 0,
    output reg  [2:0] ws_err = 0,
`endif
    // sector bank
    input      [11:0] bank_rd_addr,     // CLK_48M
    output reg [31:0] bank_rd_q,
    input      [11:0] bank_rd_addr_74,  // clk_74a
    output reg [31:0] bank_rd_q_74,
    // path buffer, clk_74a
    input       [7:0] path_addr,
    input             path_wr,
    input      [31:0] path_wdata,
    output reg [31:0] path_q
);

localparam int SECTOR = 2352;
localparam int WORDS  = SECTOR / 4;

localparam logic [31:0] PARAM_STRUCT = 32'h7100_0000;
localparam logic [31:0] RESP_STRUCT  = 32'h7100_0400;
assign target_buffer_param_struct = PARAM_STRUCT;
assign target_buffer_resp_struct  = RESP_STRUCT;

// ---- Fetch client crossing ----
reg  [1:0] fr_req_s = 0;
reg        fr_done_74 = 0, fr_err_74 = 0, fr_taken = 0;
reg  [1:0] fr_done_s = 0;
always @(posedge clk_74a) fr_req_s <= {fr_req_s[0], fr_req};
always @(posedge CLK_48M) fr_done_s <= {fr_done_s[0], fr_done_74};
assign fr_done = fr_done_s[1];
assign fr_err  = fr_err_74;
wire fr_pending = fr_req_s[1] != fr_done_74;

`ifdef NEOGEO_WAIT_COUNTER
reg ws_req_d = 0, ws_pending = 0;
`else
wire ws_pending = 0;
`endif

// ---- Commands ----
typedef enum logic [3:0] {
    S_IDLE, S_ISSUE, S_WAIT_LOW, S_WAIT_DONE, S_FETCH_DONE,
    Z_START, Z_ENT, Z_ENT2, Z_ENT3, Z_ZERO, Z_LEG, D_RD0, D_RD1, D_RD2, D_RUN
} state_t;
typedef enum logic [1:0] { C_FETCH, C_MOUNT, C_WAIT } client_t;
localparam logic [1:0] K_READ = 0, K_GETFILE = 1, K_OPENFILE = 2, K_WRITE = 3;

state_t     state = S_IDLE;
client_t    client = C_FETCH;
reg   [1:0] kind = K_READ;

wire mount_pending = mr_req && !mr_done;
wire mount_open    = mount_pending && mr_kind == K_OPENFILE;

assign rs_free = state == S_IDLE;

function automatic [11:0] slot_base(input [2:0] slot);     // slot * 588
    return 12'(slot) * 12'd588;
endfunction

// ---- Compressed discs (.mlcd, tools/disc_lz_measure.py) ----
// With cz, a fetch of slot 3 into the bank (cd_fetch's reads, whose fr_offset is then the sector's file LBA, not its byte
// offset) is a sector to put in the bank slot of fr_bridge; cd_ring's reads (bridge 0x7400_0000 up) are groups, below.
// The index block of 512 entries holding the sector, at
// cz_ix * 2,048 + 2,048 * (LBA / 512) in the file, is read into the index RAM (bridge 0x7000_7000) unless it is there
// already; its entry {kind, offset} says the rest: 0 a zero sector, written here with no read; 1 the raw sector, read
// into the slot; 2 an audio sector, read into the landing area
// (bridge 0x7000_6000, bank words 3,528 to 4,095, which keep the block's first 2,272 bytes, all of a coded block) and
// decoded by millielz_audio into the slot. Every read is 2,352 bytes, the file being padded for it. Then fr_done, as for a plain
// read. A failed read ends it with fr_err. cd_fetch's toggles and save state handling see no difference: this is one
// long read to them.
//
// With cz, a fetch of slot 3 into the ring (cd_ring's, fr_bridge[26]) is a group: the 16 sectors from fr_lba, whose low 4
// bits are taken as 0. The index entry of its first sector says how it is stored. Kind 3, an LZMA stream: 16,384 bytes
// at the entry's offset are read into the bank, words 0 to 4,095 (bridge 0x7001_0000, a leg), and cd_mlz decodes them
// into the ring's chunk; if it uses them up (zd_more) the next 16,384 bytes are a second leg, and there is no third.
// zd_err, or a second zd_more, ends the fetch with fr_err. Any other kind: the 16 sectors whole, 37,632 bytes at the
// entry's offset, read into the chunk at fr_bridge as a plain read. cd_ring's outputs are read in S_IDLE only (they
// shift while the console is frozen): the chunk's bridge address waits in zslot and ziw, which a group does not use.
localparam int          LAND_WORDS = 568;
localparam logic [11:0] LAND_BASE  = 12'(6 * WORDS);
localparam logic [31:0] LEG_BRIDGE = 32'h7001_0000;

reg        zop = 0;             // the fetch being served is compressed
reg        zgrp = 0;            // and it is a group for the ring
reg  [1:0] zd_done_s = 0;
reg        ix_valid = 0;
reg [14:0] ix_tag = 0;
reg [23:0] zlba = 0;
reg  [2:0] zslot = 0;
reg  [1:0] zstep = 0;           // what the host read in flight is: 0 the index, 1 the sector or a raw group, 2 the audio
                                // block, 3 a leg of an LZMA group
reg  [9:0] zw = 0, ziw = 0;     // bank word written, landing word read
reg        z_we = 0;
reg [11:0] z_wa = 0, z_ra = 0;
reg [31:0] ix_q = 0;
reg [31:0] z_wd = 0, zib = 0;
reg  [1:0] zih = 0;             // 16-bit halves of zib left
reg [15:0] zl = 0;              // the frame's left sample
reg        zhalf = 0, zwpend = 0;

wire        zdec = state == D_RD0 || state == D_RD1 || state == D_RD2 || state == D_RUN;
wire        zact = state == Z_ZERO || zdec;
wire [15:0] ad_in = zih == 2 ? {zib[23:16], zib[31:24]} : {zib[7:0], zib[15:8]};
wire [15:0] ad_out;
wire        ad_in_ready, ad_out_valid, ad_done;

millielz_audio adec (
    .clk(clk_74a), .reset(!zdec),
    .in_data(ad_in), .in_valid(state == D_RUN && zih != 0), .in_ready(ad_in_ready),
    .out_data(ad_out), .out_valid(ad_out_valid), .out_ready(state == D_RUN && !zwpend), .done(ad_done)
);

function automatic [31:0] bank_bridge(input [2:0] slot);
    return 32'h7000_0000 | {17'd0, slot, 12'd0};
endfunction

always @(posedge clk_74a) begin
`ifdef NEOGEO_WAIT_COUNTER
    ws_done  <= 0;
    ws_req_d <= ws_req;
    if (ws_req && !ws_req_d) ws_pending <= 1;
`endif
    if (!mr_req) mr_done <= 0;
    z_we <= 0;
    zd_done_s <= {zd_done_s[0], zd_done};
    if (!cz || mount_pending) ix_valid <= 0;     // a mount may change the file

    case (state)
        S_IDLE:
            if (rs_hold) state <= S_IDLE;
            else if (fr_pending && !mount_open && cz && fr_slot == 16'd3) begin
                fr_taken <= fr_req_s[1];
                zop      <= 1;
                zgrp     <= fr_bridge[26];
                zlba     <= fr_bridge[26] ? {fr_lba[23:4], 4'd0} : fr_offset[23:0];
                zslot    <= fr_bridge[14:12];
                ziw[8:0] <= {fr_bridge[19:15], fr_bridge[11:8]};      // a chunk's address is a multiple of 256
                zd_first <= 1;
                state    <= Z_START;
            end
            else if (fr_pending && !mount_open) begin
                fr_taken                   <= fr_req_s[1];     // the done answers this request, not a later toggle
                zop                        <= 0;
                client                     <= C_FETCH;
                kind                       <= K_READ;
                target_dataslot_id         <= fr_slot;
                target_dataslot_slotoffset <= fr_offset;
                target_dataslot_bridgeaddr <= fr_bridge;
                target_dataslot_length     <= fr_len;
                state                      <= S_ISSUE;
            end
            else if (mount_pending) begin
                client                     <= C_MOUNT;
                kind                       <= mr_kind == 2'd3 ? K_READ : mr_kind;
                target_dataslot_id         <= mr_slot;
                target_dataslot_slotoffset <= mr_offset;
                target_dataslot_bridgeaddr <= bank_bridge({1'b0, mr_bank_slot});
                target_dataslot_length     <= mr_len;
                state                      <= S_ISSUE;
            end
`ifdef NEOGEO_WAIT_COUNTER
            else if (ws_pending) begin
                ws_pending                 <= 0;
                client                     <= C_WAIT;
                kind                       <= K_WRITE;
                target_dataslot_id         <= 16'h0103;
                target_dataslot_slotoffset <= 0;
                target_dataslot_bridgeaddr <= 32'h8000_0000;
                target_dataslot_length     <= 32'd8192;    // wait_counter.sv, layout 3: its 8 records and its timelines
                state                      <= S_ISSUE;
            end
`endif

        // The parameters are on the ports since the last clock; now the rising edge
        S_ISSUE: begin
            target_dataslot_read     <= kind == K_READ;
            target_dataslot_getfile  <= kind == K_GETFILE;
            target_dataslot_openfile <= kind == K_OPENFILE;
            target_dataslot_write    <= kind == K_WRITE;
            state                    <= S_WAIT_LOW;
        end

        S_WAIT_LOW:
            if (!target_dataslot_done) begin
                {target_dataslot_read, target_dataslot_getfile, target_dataslot_openfile, target_dataslot_write} <= 0;
                state <= S_WAIT_DONE;
            end

        S_WAIT_DONE:
            if (target_dataslot_done) begin
                state <= S_IDLE;
                case (client)
                    C_FETCH: begin
                        fr_err_74 <= target_dataslot_err != 0;
                        state     <= S_FETCH_DONE;
                        if (zop && target_dataslot_err == 0) begin
                            if (zstep == 0) begin
                                ix_valid <= 1;
                                ix_tag   <= zlba[23:9];
                                state    <= Z_ENT;
                            end
                            else if (zstep == 2) begin
                                zw    <= 0;
                                ziw   <= 0;
                                zhalf <= 0;
                                state <= D_RD0;
                            end
                            else if (zstep == 3) begin
                                zd_req <= !zd_req;
                                state  <= Z_LEG;
                            end
                        end
                    end
                    C_MOUNT: begin
                        mr_err  <= target_dataslot_err;
                        mr_done <= 1;
                    end
                    default: begin
`ifdef NEOGEO_WAIT_COUNTER
                        ws_err  <= target_dataslot_err;
                        ws_done <= 1;
`endif
                    end
                endcase
            end

        // ---- A compressed fetch ----
        Z_START: begin
            client                     <= C_FETCH;
            kind                       <= K_READ;
            target_dataslot_id         <= 16'd3;
            target_dataslot_slotoffset <= {2'd0, cz_ix + 19'(zlba[23:9]), 11'd0};
            target_dataslot_bridgeaddr <= bank_bridge(3'd7);
            target_dataslot_length     <= 32'd2048;
            zstep                      <= 0;
            state                      <= ix_valid && ix_tag == zlba[23:9] ? Z_ENT : S_ISSUE;
        end

        // ix_q follows zlba by a clock; the index RAM's last write is a clock behind fr_done's
        Z_ENT: state <= Z_ENT2;
        Z_ENT2: state <= Z_ENT3;
        Z_ENT3: begin
            // a second leg starts 16,384 bytes on; zd_first is high for every other read
            target_dataslot_slotoffset <= {2'd0, ix_q[29:14] + 16'(!zd_first), ix_q[13:0]};
            target_dataslot_length     <= 32'(SECTOR);
            zstep                      <= ix_q[31:30] == 2'd2 ? 2'd2 : 2'd1;
            zw                         <= 0;
            if (zgrp) begin
                state <= S_ISSUE;
                if (ix_q[31:30] == 2'd3) begin
                    target_dataslot_bridgeaddr <= LEG_BRIDGE;
                    target_dataslot_length     <= 32'd16384;
                    zstep                      <= 2'd3;
                end
                else begin
                    target_dataslot_bridgeaddr <= {12'h740, ziw[8:4], zslot, ziw[3:0], 8'd0};
                    target_dataslot_length     <= 32'd37632;
                    zstep                      <= 2'd1;
                end
            end
            else case (ix_q[31:30])
                2'd0: state <= Z_ZERO;
                2'd2: begin
                    target_dataslot_bridgeaddr <= bank_bridge(3'd6);
                    state <= S_ISSUE;
                end
                default: begin
                    target_dataslot_bridgeaddr <= bank_bridge(zslot);
                    state <= S_ISSUE;
                end
            endcase
        end

        // cd_mlz has the leg. zd_more and zd_err have settled when its done gets here
        Z_LEG:
            if (zd_done_s[1] == zd_req) begin
                fr_err_74 <= zd_err || (zd_more && !zd_first);
                zd_first  <= 0;
                state     <= zd_more && !zd_err && zd_first ? Z_ENT3 : S_FETCH_DONE;
            end

        Z_ZERO: begin
            z_we <= 1;
            z_wa <= slot_base(zslot) + 12'(zw);
            z_wd <= 0;
            zw   <= zw + 1'd1;
            if (zw == 10'(WORDS - 1)) begin
                fr_err_74 <= 0;
                state     <= S_FETCH_DONE;
            end
        end

        // ---- millielz_audio from the landing area into the sector's slot. Port A reads a landing word in D_RD1, so nothing
        // writes then; past the area's 568 words it reads zeros, so a bad block still ends
        D_RD0: begin
            z_ra  <= LAND_BASE + 12'(ziw);
            state <= D_RD1;
        end
        D_RD1: state <= D_RD2;
        D_RD2: begin
            zib   <= ziw < 10'(LAND_WORDS) ? bank_rd_q_74 : 32'd0;
            zih   <= 2;
            ziw   <= ziw + 1'd1;
            state <= D_RUN;
        end
        D_RUN: begin
            if (ad_in_ready && zih != 0) zih <= zih - 1'd1;
            if (ad_out_valid && !zwpend) begin
                zhalf <= !zhalf;
                if (!zhalf) zl <= ad_out;
                else begin
                    z_wd   <= {zl[7:0], zl[15:8], ad_out[7:0], ad_out[15:8]};
                    zwpend <= 1;
                end
            end
            if (zwpend) begin
                z_we   <= 1;
                z_wa   <= slot_base(zslot) + 12'(zw);
                zw     <= zw + 1'd1;
                zwpend <= 0;
            end
            if (ad_done && !zwpend) begin
                fr_err_74 <= 0;
                state     <= S_FETCH_DONE;
            end
            else if (!zwpend && (zih == 0 || (zih == 1 && ad_in_ready))) state <= D_RD0;
        end

        // fr_err has settled: now the toggle
        S_FETCH_DONE: begin
            fr_done_74 <= fr_taken;
            state      <= S_IDLE;
        end

        default: state <= S_IDLE;
    endcase

    if (rst) begin
        state <= S_IDLE;
        ix_valid <= 0;
        zwpend <= 0;
        {target_dataslot_read, target_dataslot_getfile, target_dataslot_openfile, target_dataslot_write} <= 0;
        mr_done    <= 0;
`ifdef NEOGEO_WAIT_COUNTER
        ws_pending <= 0;
`endif
    end
end

// ---- Bridge writes, clk_74a: registered, then the bank's linear address ----
reg        b_wr = 0;
reg [31:0] b_addr = 0, b_data = 0;
reg        bank_we = 0;
reg [11:0] bank_wa = 0;
reg        ix_we = 0;
reg  [8:0] ix_wa = 0;
reg [31:0] bank_wd = 0;

wire [9:0] b_word = b_addr[11:2];
wire [2:0] b_slot = b_addr[14:12];
wire       b_leg  = b_addr[31:14] == LEG_BRIDGE[31:14];       // a leg, 0x7001_0000-0x7001_3FFF: the whole bank, linear

always @(posedge clk_74a) begin
    b_wr    <= bridge_wr;
    b_addr  <= bridge_addr;
    b_data  <= bridge_wr_data;
    bank_we <= b_wr && (b_leg || (b_addr[31:15] == 17'h0_E000 && (b_slot < 3'd6 ? b_word < 10'(WORDS) :    // 0x7000_0000-0x7000_5FFF
               b_slot == 3'd6 && b_word < 10'(LAND_WORDS))));                                  // the landing area
    bank_wa <= slot_base(b_leg ? 3'd0 : b_slot) + {b_leg ? b_addr[13:12] : 2'd0, b_word};
    ix_we   <= b_wr && b_addr[31:15] == 17'h0_E000 && b_slot == 3'd7 && b_word < 10'd512;     // the index, 0x7000_7000
    ix_wa   <= b_word[8:0];
    bank_wd <= b_data;
end

// ---- Sector bank ----
(* ramstyle = "M10K, no_rw_check" *) reg [31:0] bank [0:4095];
(* ramstyle = "M10K, no_rw_check" *) reg [31:0] ixram [0:511];

always @(posedge clk_74a) begin
    if (ix_we) ixram[ix_wa] <= bank_wd;
    ix_q <= ixram[zlba[8:0]];
end

// One address on this port: with two, a write's and a read's, Quartus makes two RAMs, 20 M10K for 10
// A compressed fetch writes and reads here only between host commands, when the bridge does not write
wire        a_we   = bank_we | z_we;
wire [11:0] bank_a = bank_we ? bank_wa : z_we ? z_wa : zact ? z_ra : bank_rd_addr_74;

always @(posedge clk_74a) begin
    if (a_we) bank[bank_a] <= bank_we ? bank_wd : z_wd;
    else bank_rd_q_74 <= bank[bank_a];
end

// cd_mlz reads a leg here: the mux is ahead of the one address register, for the same reason
always @(posedge CLK_48M) bank_rd_q <= bank[zb_sel ? zb_addr : bank_rd_addr];

// ---- Parameter and response structs ----
(* ramstyle = "M10K, no_rw_check" *) reg [31:0] param [0:127];
(* ramstyle = "M10K, no_rw_check" *) reg [31:0] resp  [0:127];

wire resp_we = b_wr && b_addr[31:9] == RESP_STRUCT[31:9];      // 0x7100_0400-0x7100_05FF
reg [31:0] param_q = 0;

always @(posedge clk_74a) begin
    if (path_wr && !path_addr[7]) param[path_addr[6:0]] <= path_wdata;
    param_q <= param[bridge_addr[8:2]];        // the address is on the bus 4 clocks before the host samples
    if (resp_we) resp[b_addr[8:2]] <= b_data;
    path_q <= resp[path_addr[6:0]];
    // Loaded on the strobe, as core_bridge_cmd.v and every target here: the host allows for that lag
    if (bridge_rd) bridge_rd_data <= bridge_addr[31:9] == PARAM_STRUCT[31:9] ? param_q : 32'd0;
end

endmodule
