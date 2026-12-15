// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// Reads a game from a .neo or an .mlz in slot 0 (cartridge core, deferred slot). After the host has loaded its slots, it asks
// for the first 1,024 bytes of slot 0, to bridge 0x8000_0000, and judges them as they arrive. If they start with NEO or MLZC,
// the regions follow in the order P, V, C, S, M. Anything else, a JSON, a header that cannot be read, or a host that does not
// answer within HDR_TIMEOUT clocks (2 s): nothing more is read and the core starts as it does with the Darksoft slots.
//
//   header   4,096 bytes: NEO and a version (.neo) or MLZC (.mlz); the sizes of P, S, M, V1, V2 and C, little-endian, at
//            bytes 4 to 24. P may hold prom and prom1 (9 MB at most). At byte 512, in both: MLZ and 1, a zero word, the stored
//            sizes of the six regions, and up to 60 pairs {register of apf_regs.svh, value} ended by a register of
//            0xFFFFFFFF. The pairs go to the loader as settings writes (0xF000_0000 + register) while the header arrives,
//            registers 0x300 to 0x5FF only. A .mlz needs the block, and a .neo may have it: without one, as other tools
//            write it, the settings come from the header (below).
//   .neo     the regions P, S, M, V1, V2, C back to back, each read by one data slot read to the bridge window where its
//            Darksoft file lands (apf_loader's), so the loader does the rest unchanged. V2 follows V1 in the V window. C has
//            its two middle bytes swapped against the Darksoft file: loader_wr_data swaps them back, while a .neo is loading.
//   .mlz     as .neo, but each region starts at a multiple of 512 bytes (zero padding, not counted by the stored size), S
//            and M are raw, and P, V and C are raw too when the stored size equals the size, and otherwise one raw LZMA1
//            stream (rtl/millielz). V1 and V2 are then one stream, V1 followed by V2, whose size is in V1's field and
//            V2's is 0. C is in the Darksoft byte order.
//   A stream goes through millielz_apf: the host writes it in pieces to a window of the bridge (WIN, 2 MB) that this module
//   copies to a ring in CRAM0 (0xD40000 to 0xF3FFFF, free in mem_map.svh) through pocket_mem_mux's backup port, and
//   the bytes it decodes are packed into words and written to the loader's bridge port at the region's window, one word
//   every PACE clocks, never in a clock in which the host writes: the loader's ring takes one block of a sprite in 18.6
//   clocks a word and never fills. The loader and the console do not change.
//
// ready is apf_loader's dataslot_allcomplete: low until the host's allcomplete and the header have been judged, and low for
// good when the file is refused (a size past its window, a V1 and V2 beyond 16 MB, a region whose read answers an error, a
// stream that is not LZMA, a size the block does not agree with), and when no word of P, C and M has reached the loader.
// A region of size 0 is skipped.
//
// Command handshake of core_bridge_cmd.v (as cd_host.sv): the line's rising edge queues the command; done falls when it
// starts and rises with err when the host answers; done is high between commands, so "low, then high" is this
// command's answer. The line falls once done has fallen. A command in flight is never dropped: a reload
// (allcomplete low) takes effect when it ends. busy is high from the command's first clock to its answer and low
// while this module waits for other_busy, so that apf_loader's Reset Core saves can go in between two commands.
//
// ld_*: what the loader sees on the bridge. The host's accesses pass through; the module's own words (settings, a decoded
// region) go in only in a clock with neither a host write nor a host read.
//
// PSRAM, CLK_96M: the ring's accesses cross from clk_74a with a toggle and two flops, and go out as ss_bk_*. While a region
// is decoded, bk_own is high and the top gives this port to the mux in place of ss_core's. It is taken only when ss_core
// is not asking (ss_asking, from the engine's clock, so synchronised here), and given back when the region ends. The loader may write CRAM0 too, so the stream's engine
// uses the ring only when the loader is drained (drained: 256 clocks since the last word sent to the loader, the mux idle).
// progress[7:0] is the stream read so far against the sum of the regions' stored sizes, 255 at the end.
module cart_file #(
    parameter HDR_TIMEOUT = 148_500_000,    // 2 s of clk_74a
    parameter PACE        = 24,             // clocks of clk_74a per decoded word given to the loader
    parameter DRAIN       = 256
) (
    input             clk_74a,
    input             CLK_96M,
    input             dataslot_allcomplete,
    output            ready,
    output            busy,
    output reg        target_read = 0,
    output reg [31:0] target_offset = 0,
    output reg [31:0] target_bridge = 0,
    output reg [31:0] target_length = 0,
    input             target_done,
    input       [2:0] target_err,
    input             other_busy,           // another target command is in flight or about to start
    input             hold,                 // apf_loader's Reset Core save is running: the ring is not used
    input      [31:0] bridge_addr,
    input             bridge_wr,
    input             bridge_rd,
    input      [31:0] bridge_wr_data,
    output     [31:0] ld_addr,
    output            ld_wr,
    output     [31:0] ld_wr_data,
    // CLK_96M: the ring, as pocket_mem_mux's ss_bk_* port, and who owns it
    input             ss_asking,
    input             quiet,                // pocket_mem_mux idle (save_quiet), any clock
    output reg        bk_own = 0,
    output reg        bk_req = 0,
    output reg        bk_we = 0,
    output reg [22:0] bk_addr = 0,
    output reg [15:0] bk_wdata = 0,
    input             bk_ack,
    input      [15:0] bk_rdata,
    output reg  [7:0] progress = 0,
    output            loading               // a file's regions are being read, or it was refused: the top shows the bar
);

localparam [3:0] HDR = 0, CALC = 1, RP = 2, RV1 = 3, RV2 = 4, RC = 5, RS = 6, RM = 7, OK = 8, REFUSED = 9;
localparam [1:0] WAIT = 0, REQ = 1, LOW = 2, HIGH = 3;
localparam [1:0] G_IDLE = 0, G_RUN = 1, G_FLUSH = 2;
localparam [31:0] WIN = 32'h3000_0000;          // the ring's window in the bridge
localparam        RING_LW = 21;
localparam [23:0] RING_BASE = 24'h6A0000;       // the ring in CRAM0, as a 16-bit word address (byte 0xD40000)

reg [3:0]  stage = HDR;
reg [1:0]  st = WAIT;
reg        lost = 0;            // allcomplete fell during a command
reg        is_neo = 0, is_mlz = 0, blk = 0, bad = 0, set_end = 0, cmd_mz = 0, raw_go = 0;
reg [1:0]  g = G_IDLE;
reg [31:0] sz [0:5];            // P, S, M, V1, V2, C
reg [31:0] sto [0:5];           // stored sizes
reg [31:0] off [0:5];           // where each region starts in the file
reg [31:0] run_off = 0, total = 0, acc = 0;
wire [31:0] tw = {2'd0, total[31:2]} + 32'(|total[1:0]);
reg [2:0]  ci = 0;
reg [31:0] set_reg = 0;
reg        got_p = 0, got_c = 0, got_m = 0;
reg [27:0] hto = 0;
reg        ac_d = 0;
reg  [2:0] gw = 0;

wire merged = is_mlz && !(sto[3] == sz[3] && sto[4] == sz[4]);      // V1 and V2 are one stream

assign loading = stage >= RP && stage != OK;
assign ready = stage == OK && dataslot_allcomplete && got_p && got_c && got_m;

// ---- A .neo with no block, as other tools write it ----
// Its settings come from the header: MiSTer's neo_quirks by NGH number (the port is tools/cartconv/quirks.py, from which
// sim/cartneo takes its cases) and the V2 registers from the sizes of V1 and V2. A header with no NGH number gives way
// to the one P holds at 0x108, taken as P loads: the loader only latches these registers, and the next region waits.
reg [15:0] ngh = 0;
reg        n15s = 0, n27a = 0;      // name byte 15 is "S", name byte 27 is "A"
reg  [3:0] gi = 10;                 // the next register to write; 10: none
wire       p9 = sz[0] == 32'h900000, p8 = sz[0] == 32'h800000, p5 = sz[0] == 32'h500000;
reg  [2:0] q_wait, q_sma;
reg  [1:0] q_cmc, q_cart;
reg        q_pvc, q_ms5p, q_xram;
always @* begin
    q_wait = 0; q_sma = 0; q_cmc = 0; q_cart = 0; q_pvc = 0; q_ms5p = 0; q_xram = 0;
    case (ngh)
        16'h008, 16'h3E7: q_xram = 1;
        16'h006: q_cart = 2;
        16'h047, 16'h052: q_cart = 1;
        16'h050: q_wait = 4;
        16'h055: q_wait = 5;
        16'h251, 16'h151: if (p9) begin q_sma = 1; q_wait = 1; end                // 151: the Korean '99
        16'h253: if (n27a || p9) begin q_cmc = 1; q_sma = n27a ? 3'd3 : 3'd2; end
        16'h256: if (p9) begin q_cmc = 1; q_sma = 4; end else if (p5) q_cmc = 1;     // no SMA
        16'h257: begin q_cmc = 2; if (p9) begin q_sma = 5; q_wait = 1; end end     // else no SMA
        16'h263: if (sz[1] == 32'h80000) q_cmc = 1;
        16'h266: q_cmc = 2;
        16'h268: if (p8) q_pvc = 1; else if (p5) q_ms5p = 1;
        16'h269: if (n15s) q_pvc = 1; else if (p8 || p9) begin q_pvc = 1; q_cmc = 2; end
        16'h271: if (p9) begin q_cmc = 2; q_pvc = 1; end
        default: ;
    endcase
end
wire v2on = sz[4] != 0 && sz[3] != 0 && sz[3] < 32'h1000000;
reg [23:0] v2m;                     // the next power of two of V2's size, less one
always @* begin
    v2m = sz[4][23:0] - 24'd1;
    v2m = v2m | v2m >> 1;
    v2m = v2m | v2m >> 2;
    v2m = v2m | v2m >> 4;
    v2m = v2m | v2m >> 8;
    v2m = v2m | v2m >> 16;
end
reg [11:0] g_reg;
reg [23:0] g_val;
always @* case (gi)
    0:       begin g_reg = 12'h30C; g_val = 24'(v2on); end
    1:       begin g_reg = 12'h310; g_val = v2on ? sz[3][23:0] : 24'd0; end
    2:       begin g_reg = 12'h314; g_val = v2on ? v2m : 24'd0; end
    3:       begin g_reg = 12'h400; g_val = 24'(q_wait); end
    4:       begin g_reg = 12'h404; g_val = 24'(q_pvc); end
    5:       begin g_reg = 12'h408; g_val = 24'(q_sma); end
    6:       begin g_reg = 12'h40C; g_val = 24'(q_cmc); end
    7:       begin g_reg = 12'h410; g_val = 24'(q_cart); end
    8:       begin g_reg = 12'h500; g_val = 24'(q_ms5p); end
    default: begin g_reg = 12'h504; g_val = 24'(q_xram); end
endcase

// ---- The header's words, as they arrive ----
wire        hdr_wr = bridge_wr && stage == HDR && st != WAIT && bridge_addr[31:10] == 22'h20_0000;
wire  [7:0] hw     = bridge_addr[9:2];
wire [31:0] sw     = {bridge_wr_data[7:0], bridge_wr_data[15:8], bridge_wr_data[23:16], bridge_wr_data[31:24]};

// Words of the module's own for the loader: one waiting, given in a clock the host leaves free
reg         s_pend = 0;
reg  [31:0] s_addr = 0, s_data = 0;
reg         pw = 0;                     // a decoded word is waiting
reg  [31:0] pdata = 0;
reg   [1:0] ocnt = 0;
reg  [23:0] obuf = 0;
reg  [31:0] oaddr = 0;
reg  [7:0]  pace = 0;
reg  [8:0]  dr_cnt = 0;
reg  [1:0]  qs = 0;

wire        free_clk = !bridge_wr && !bridge_rd;
wire        fire_w   = pw && pace >= 8'(PACE) && free_clk;
wire        fire_s   = s_pend && free_clk && !fire_w;
assign ld_wr      = bridge_wr | fire_w | fire_s;
assign ld_addr    = fire_w ? oaddr : fire_s ? s_addr : bridge_addr;
assign ld_wr_data = fire_w ? pdata : fire_s ? s_data
                  : is_neo && bridge_addr[31:28] == 4'h4
                    ? {bridge_wr_data[31:24], bridge_wr_data[15:8], bridge_wr_data[23:16], bridge_wr_data[7:0]}
                    : bridge_wr_data;

wire drained = dr_cnt >= 9'(DRAIN) && qs[1] && !pw;

// ---- The region in hand ----
function automatic [3:0] after(input [3:0] s);
    // the first region present after stage s, the stages being in the order P, V1, V2, C, S, M
    after = OK;
    if (sz[2] != 0 && s < RM) after = RM;
    if (sz[1] != 0 && s < RS) after = RS;
    if (sz[5] != 0 && s < RC) after = RC;
    if (!merged && sz[4] != 0 && s < RV2) after = RV2;
    if ((merged ? sz[3] + sz[4] : sz[3]) != 0 && s < RV1) after = RV1;
    if (sz[0] != 0 && s < RP) after = RP;
endfunction

reg [2:0] r;                            // region of the stage
always @* begin
    case (stage)
        RP: r = 0; RS: r = 1; RM: r = 2; RV1: r = 3; RV2: r = 4; default: r = 5;
    endcase
end

reg  [31:0] dst;
always @* begin
    case (stage)
        RP: dst = 32'h1000_0000; RS: dst = 32'h10C0_0000; RM: dst = 32'h10F8_0000;
        RV1: dst = 32'h2000_0000; RV2: dst = 32'h2000_0000 + sz[3]; default: dst = 32'h4000_0000;
    endcase
end
wire        comp = is_mlz && (r == 3 ? merged : sto[r] != sz[r]);    // the stream of this region
wire [31:0] dlen = r == 3 && merged ? sz[3] + sz[4] : sz[r];

// The region's parameters a clock later: the muxes above are too long to go on into millielz_apf. They are the stage's once
// stage_d is the stage (settled), and a region starts only then
reg   [3:0] stage_d = HDR;
reg  [31:0] p_off = 0, p_sto = 0, p_len = 0, p_dst = 0;
reg         p_comp = 0;
wire        settled = stage_d == stage;
always @(posedge clk_74a) begin
    stage_d <= stage;
    p_off   <= off[r];
    p_sto   <= sto[r];
    p_len   <= dlen;
    p_dst   <= dst;
    p_comp  <= comp;
end

// ---- The stream reader ----
reg         mz_start = 0, mz_abort = 0, mz_ack = 0, mz_done = 0;
reg   [2:0] mz_derr = 0;
wire        mz_busy, mz_fin, mz_err, mz_req, mz_wait, mz_mreq, mz_mwe;
wire [31:0] mz_off, mz_len;
wire [RING_LW-1:0] mz_at;
wire [RING_LW-1:1] mz_maddr;
wire [15:0] mz_mwd;
reg         mz_mack = 0;
reg  [15:0] mz_mrd = 0;
wire        mz_valid;
wire  [7:0] mz_data;
wire        mz_ready = !pw;
wire        ring_win = bridge_addr[31:RING_LW] == WIN[31:RING_LW];

millielz_apf #(.PIECE_LW(19), .RING_LW(RING_LW), .LEN_W(27)) mz (
    .clk(clk_74a), .start(mz_start), .abort(mz_abort), .excl(stage == RP), .offset(p_off), .stored(p_sto),
    .length(p_len[26:0]), .busy(mz_busy), .done(mz_fin), .err(mz_err),
    .rd_req(mz_req), .rd_offset(mz_off), .rd_length(mz_len), .rd_at(mz_at), .rd_ack(mz_ack), .rd_done(mz_done),
    .rd_err(mz_derr), .rd_wait(mz_wait),
    .host_wr(bridge_wr && ring_win), .host_at(bridge_addr[RING_LW-1:2]), .host_data(bridge_wr_data),
    .mem_req(mz_mreq), .mem_we(mz_mwe), .mem_addr(mz_maddr), .mem_wdata(mz_mwd), .mem_ack(mz_mack), .mem_rdata(mz_mrd),
    .hold(hold), .drained(drained),
    .out_data(mz_data), .out_valid(mz_valid), .out_ready(mz_ready), .fifo_peak()
);

assign busy = st != WAIT || mz_wait;

// ---- The command and the stages, clk_74a ----
reg [31:0] c_off, c_br, c_len;
always @* begin
    c_off = p_off;
    c_br  = p_dst;
    c_len = p_len;
    if (stage == HDR) begin c_off = 0; c_br = 32'h8000_0000; c_len = 1024; end
end

always @(posedge clk_74a) begin
    mz_start <= 0;
    mz_abort <= 0;
    mz_ack   <= 0;
    mz_done  <= 0;
    qs <= {qs[0], quiet};
    if (!dataslot_allcomplete) lost <= 1;

    // Flags of words that reached the loader, cleared when the host starts a load
    ac_d <= dataslot_allcomplete;
    if (ac_d && !dataslot_allcomplete) begin
        got_p <= 0; got_c <= 0; got_m <= 0;
    end
    if (ld_wr) begin
        if (ld_addr[31:24] == 8'h10 && (!ld_addr[23] || ld_addr[23:21] == 3'b100)) got_p <= 1;
        if (ld_addr[31:28] == 4'h4) got_c <= 1;
        if (ld_addr[31:19] == 13'h21F) got_m <= 1;
    end

    // The loader's quiet: clocks since a word went to a memory window
    if (fire_w || (bridge_wr && !ring_win && bridge_addr[31:28] != 4'h8 && bridge_addr[31:28] != 4'hF)) dr_cnt <= 0;
    else if (dr_cnt != 9'h1FF) dr_cnt <= dr_cnt + 1'd1;

    // Progress: the host's words of the regions against the stored sizes, in words
    if (bridge_wr && bridge_addr[31:28] >= 4'h1 && bridge_addr[31:28] <= 4'h5 && stage > CALC && stage < OK)
        acc <= acc + 32'd255;
    else if (acc >= tw && tw != 0 && progress != 8'd255) begin
        acc      <= acc - tw;
        progress <= progress + 1'd1;
    end
    if (stage == OK) progress <= 8'd255;

    // The header
    if (hdr_wr) begin
        if (hw == 0) begin
            is_neo <= bridge_wr_data[31:8] == 24'h4E454F;
            is_mlz <= bridge_wr_data == 32'h4D4C5A43;
        end
        if (hw >= 1 && hw <= 6) begin
            sz[hw - 1] <= sw;
            case (hw)
                1: if (sw > 32'h900000)   bad <= 1;
                2: if (sw > 32'h80000)    bad <= 1;
                3: if (sw > 32'h80000)    bad <= 1;
                4: if (sw > 32'h1000000)  bad <= 1;
                5: if (sw > 32'h1000000)  bad <= 1;
                default: if (sw > 32'h4000000) bad <= 1;
            endcase
        end
        if (hw == 10) ngh <= sw[31:16] == 0 ? sw[15:0] : 16'd0;
        if (hw == 14) n15s <= sw[31:24] == "S";
        if (hw == 17) n27a <= sw[31:24] == "A";
        if (hw == 128) blk <= bridge_wr_data == 32'h4D4C5A01;
        if (hw >= 130 && hw <= 135) sto[hw - 130] <= sw;
        if (hw >= 136 && blk && !set_end) begin
            if (!hw[0]) set_reg <= sw;
            else if (set_reg == 32'hFFFF_FFFF) set_end <= 1;
            else if (set_reg >= 32'h300 && set_reg <= 32'h5FF) begin
                s_pend <= 1;
                s_addr <= 32'hF000_0000 + set_reg;
                s_data <= sw;
            end
        end
    end
    if (fire_s) s_pend <= 0;
    if (gi != 10 && !s_pend) begin      // only what is not zero: a new game reloads the bitstream
        if (g_val != 0) begin
            s_pend <= 1;
            s_addr <= {20'hF0000, g_reg};
            s_data <= {8'd0, g_val};
        end
        gi <= gi + 1'd1;
    end
    if (stage == RP && bridge_wr && bridge_addr == 32'h1000_0108 && is_neo && !blk && ngh == 0) begin
        ngh <= sw[15:0];
        gi  <= 3;                       // the V2 registers are done; nothing else was written for NGH 0
    end

    // The words of a decoded region, packed, one every PACE clocks
    if (mz_valid && mz_ready) begin
        obuf <= {obuf[15:0], mz_data};
        ocnt <= ocnt + 1'd1;
        if (ocnt == 2'd3) begin
            pw    <= 1;
            pdata <= {obuf, mz_data};
        end
    end
    if (g == G_FLUSH && ocnt != 0 && !pw) begin
        pw    <= 1;
        pdata <= ocnt == 2'd1 ? {obuf[7:0], 24'd0} : ocnt == 2'd2 ? {obuf[15:0], 16'd0} : {obuf, 8'd0};
        ocnt  <= 0;
    end
    if (fire_w) begin
        pw    <= 0;
        pace  <= 0;
        oaddr <= oaddr + 32'd4;
    end else if (pace != 8'hFF) pace <= pace + 1'd1;

    case (st)
        WAIT: if (!dataslot_allcomplete) begin
            stage <= HDR;
            gi    <= 10;
            s_pend <= 0;
            lost  <= 0;
            is_neo <= 0; is_mlz <= 0;
            g <= G_IDLE;
            mz_abort <= 1;
            raw_go <= 0;
            ocnt <= 0; pw <= 0;
            hto <= 0;
            acc <= 0; progress <= 0;
        end else if (!other_busy && (stage == HDR || raw_go || mz_req)) begin
            st <= REQ;
            cmd_mz <= stage != HDR && !raw_go;
            if (stage != HDR && !raw_go) begin
                target_offset <= mz_off;
                target_bridge <= WIN + {11'd0, mz_at};
                target_length <= mz_len;
                mz_ack        <= 1;
            end else begin
                target_offset <= c_off;
                target_bridge <= c_br;
                target_length <= c_len;
                raw_go <= 0;
                if (stage == HDR) begin
                    is_neo <= 0; is_mlz <= 0; blk <= 0; bad <= 0; set_end <= 0;
                    for (int i = 0; i < 6; i++) begin sz[i] <= 0; end
                    hto <= 0;
                end
            end
        end
        REQ: begin
            target_read <= 1;
            st          <= LOW;
        end
        LOW: if (!target_done) begin
            target_read <= 0;
            st          <= HIGH;
        end
        HIGH: if (target_done) begin
            st <= WAIT;
            if (lost) begin
                stage <= HDR;
                gi    <= 10;
                s_pend <= 0;
                lost  <= 0;
                is_neo <= 0; is_mlz <= 0;
                g <= G_IDLE;
                mz_abort <= 1;
                ocnt <= 0; pw <= 0;
            end else if (cmd_mz) begin
                mz_done <= 1;
                mz_derr <= target_err;
            end else if (stage == HDR) begin
                if (target_err != 0 || !(is_neo || is_mlz)) stage <= OK;
                else if (bad || (is_mlz && !blk)) stage <= REFUSED;
                else begin
                    stage  <= CALC;
                    ci     <= 0;
                    run_off <= 4096;
                    total  <= 0;
                    acc    <= 0; progress <= 0;
                end
            end else if (target_err != 0) begin
                stage <= REFUSED;
            end else begin
                stage <= after(stage);
            end
        end
    endcase

    // A header that is not answered
    if (stage == HDR && st != WAIT) begin
        hto <= hto + 1'd1;
        if (hto == 28'(HDR_TIMEOUT)) begin
            stage       <= OK;
            st          <= WAIT;
            target_read <= 0;
        end
    end

    // The offsets, one region a clock
    if (stage == CALC) begin
        sto[ci] <= is_mlz ? sto[ci] : sz[ci];
        off[ci] <= run_off;
        run_off <= run_off + (is_mlz ? (sto[ci] + 32'd511) & ~32'd511 : sz[ci]);
        total   <= total + (is_mlz ? sto[ci] : sz[ci]);
        if (is_mlz && (ci == 1 || ci == 2) && sto[ci] != sz[ci]) bad <= 1;
        if (ci == 5) begin
            if (sz[3] + sz[4] > 32'h1000000 || (is_mlz && merged && sto[4] != 0)) stage <= REFUSED;
            else stage <= after(CALC);
            g <= G_IDLE;
            gi <= is_neo && !blk && !bad && sz[3] + sz[4] <= 32'h1000000 ? 4'd0 : 4'd10;
        end
        ci <= ci + 1'd1;
    end
    if (stage == CALC && ci == 5 && bad) stage <= REFUSED;

    // A region, a stream or a plain read, when the loader is drained and the host is free
    if (stage >= RP && stage <= RM && st == WAIT && dataslot_allcomplete && !lost) begin
        case (g)
            G_IDLE: if (gi == 10 && !s_pend && settled && drained && !other_busy && !raw_go && (!p_comp || (own74 && uw[3]))) begin
                oaddr <= p_dst;
                pace  <= 0;
                if (p_comp) begin
                    mz_start <= 1;
                    gw       <= 0;
                    g        <= G_RUN;
                end else begin
                    raw_go <= 1;
                end
            end
            G_RUN: if (gw != 3'd7) gw <= gw + 1'd1;
                   else if (mz_fin) begin
                if (mz_err) stage <= REFUSED;
                else g <= G_FLUSH;
            end
            default: if (ocnt == 0 && !pw) begin
                g     <= G_IDLE;
                stage <= after(stage);
            end
        endcase
    end
end

// The port's use: asked when a stream is next, kept through it and its last memory access. A stream starts once the port is
// ours, as its host piece cannot wait for ss_core (the 128 word FIFO would overflow)
reg        use74 = 0;
reg  [3:0] uw = 0;
reg  [1:0] os = 0;
wire       own74 = os[1];
wire       want  = stage >= RP && stage <= RM && settled && p_comp && dataslot_allcomplete && !lost && g == G_IDLE;
always @(posedge clk_74a) begin
    os <= {os[0], bk_own};
    if (want || g == G_RUN || ((mz_wait || mz_mreq) && use74)) use74 <= 1;
    else use74 <= 0;
    uw <= use74 ? (uw[3] ? uw : uw + 1'd1) : 4'd0;
end

// ---- PSRAM, clk_74a to CLK_96M ----
reg        m_tog = 0, mq_d = 0;
always @(posedge clk_74a) begin
    mq_d <= mz_mreq;
    if (mz_mreq && !mq_d) m_tog <= ~m_tog;
end

reg  [2:0] ts = 0;
reg  [1:0] us = 0, sa = 0;
reg        lt = 0, a_tog = 0;
reg [15:0] rdat = 0;
always @(posedge CLK_96M) begin
    ts <= {ts[1:0], m_tog};
    us <= {us[0], use74};
    sa <= {sa[0], ss_asking};
    if (!bk_own) begin
        if (us[1] && !sa[1] && !ss_asking) bk_own <= 1;
    end else if (!us[1] && !bk_req && ts[1] == lt) begin
        bk_own <= 0;
    end
    if (bk_req) begin
        if (bk_ack) begin
            bk_req <= 0;
            rdat   <= bk_rdata;
            a_tog  <= ~a_tog;
        end
    end else if (bk_own && ts[1] != lt) begin
        lt       <= ts[1];
        bk_req   <= 1;
        bk_we    <= mz_mwe;
        bk_addr  <= RING_BASE[22:0] + 23'(mz_maddr);
        bk_wdata <= mz_mwd;
    end
end

reg  [2:0] as = 0;
always @(posedge clk_74a) begin
    as <= {as[1:0], a_tog};
    mz_mack <= as[2] != as[1];
    mz_mrd  <= rdat;
end

endmodule
