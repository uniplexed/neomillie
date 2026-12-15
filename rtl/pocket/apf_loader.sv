// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Settings register map, reset action, data table size loop and save read path after apf_io.sv of
// Mazamars312's Neo Geo Overdrive for Pocket ("Free of use"), adapted. The ROM conversions are
// fix_convert and spr_convert_dbl of MiSTer's neogeo_loader.cpp (GPL), done here in hardware.

// Stands in for MiSTer's hps_io and its ARM-side loader: APF bridge traffic becomes the ioctl stream,
// settings, saves, controls and RTC that neogeo_pocket expects. See apf_regs.svh for the slots.
//
// Load path. Each bridge word goes into a ring in one M10K, behind a header {index, file offset} for
// its block: one word for raw slots and LO, 8 for fix, 32 for sprites. A block counts only when its
// last word is in, so a block left open is simply overwritten. The read side, on CLK_96M, takes
// whole blocks and emits them in destination order, out[i] = in[f(i)], one word per DL_PERIOD clocks.
// There is no ioctl_wait on the Pocket and none is needed: at DL_PERIOD 12 a sprite block takes 768
// clocks against the 3,666 of CLK_96M its 32 bridge words take to arrive (88 clocks of 74.25 MHz
// each, io_bridge_peripheral.v:49), so the ring never holds more than one block and the 6 or 7 words
// behind it. Nothing checks for overflow, and the bridge alone cannot cause it. If CLK_96M stopped
// during a load, the 4-bit block count would wrap after 16 raw blocks, about 19 us. That does not
// happen: Analogue's docs restore persistent values on boot immediately before Reset Exit (0x0011),
// after the slots, and no game JSON writes 0x00C or 0x108, so a saved AES setting relocks the PLL with
// the ROMs already in. At power-up the top holds the load off with status_setup_done until the PLL
// has taken the reset value of mvs.
//
//   fix_convert      out[i] = in[f(i)] on bytes, 32 byte blocks,  f(i) = {~i1, i0, i4, i3, i2}
//   spr_convert_dbl  out[i] = in[g(i)] on words, 64 word blocks,  g(i) = {~i1, i5, i4, i3, i2, ~i0}
//
// ioctl_* semantics are MiSTer's: ioctl_addr is the file's byte offset and steps by 2, and a word is
// {b1, b0}. They are registers on CLK_96M, and ioctl_wr is two clocks wide, so clk_sys (CLK_48M, same
// PLL at phase 0) sees it exactly once and neogeo_pocket's edge detector makes one DL_WR. Address and
// data stay still for DL_PERIOD, past that DL_WR, 4 clocks after ioctl_wr rises at the latest.
// DL_PERIOD 12 is what ran on the Pocket in the memory test; the mux's contract is 10 on CRAM, 9 on
// SDRAM. Below 9 the steps of R_WORD overlap. Keep it even: clk_sys samples ioctl_wr, so with an odd
// period the DL_WR gaps alternate one clock either side of it (9 gives 8 and 10).
//
// ioctl_download rises with the first emitted block of a slot, not at its first bridge word: nothing
// reads it before ioctl_wr. It falls after SILENCE_CLKS with nothing to emit, or for a slot change.
//
// apf_core_reset = ~reset_n | ~dataslot_allcomplete | first slot write | timer, in one down counter:
// all of these reload it, so it expires RESET_HOLD_CLKS after the last of them. A slot write reloading
// it is first_write_active: a reload without Reset Enter sends no other sign that it ended. A write to
// 0x108, or to the CD build's CD/CDZ, reloads it only if the bit changes, as the host may write menu items
// again with no change.
//
// That reset reaches MiSTer in two ways. Until it first falls it is status[0], "loading": the rising
// edge clears the ROM masks and the level smears them (neogeo.sv). After that it is status[14], the
// manual reset, which leaves them alone: Reset Core, an MVS/AES change or a BIOS reload must not lose
// them, and only a full load could rebuild them. Changing game from the menu keeps the bitstream (slot 0
// parameters 0x0D3), so a write to a game ROM slot sets first_load again: the masks of the old game are cleared
// and the new game's are built from its own writes, as on the first load.
//
// Saves: a bridge access to 0x6 or 0x7 runs two 16-bit accesses, {b1, b0} then {b3, b2}, on port B of memcard.v, or, for
// the cart's MVS backup RAM, on CRAM0 by a handshake with pocket_mem_mux. A read is started by the strobe and its word
// appears about 150 ns later on the card; on CRAM0 at most two accesses of 200 ns each, as it ranks above the 68K.
// io_bridge_peripheral.v:209-226 samples bridge_rd_data 4 clocks after the address and before the
// strobe, so the word of address N is in the transaction for N + 1, at least 1.18 us later. The host
// has to allow for that: the memory test's file came back with no lag from the same scheme.
//
// The APF menu reads a setting, changes its bits and writes it back, so 0x108, 0x200 and 0x20C read
// back, the same way: a register loaded by the strobe (apf_io.sv:779-821). 0x100 and the rest read 0.
//
// Clock crossings, source to destination:
//   reset_n, dataslot_allcomplete (core_bridge_cmd.v, clk_74a), reconfiguring (pll_mvs_cfg.sv,
//     clk_74a): same domain as the timer, which registers the result; no synchroniser there.
//   core reset, the settings of the menu, cont*_key (clk_74a) to CLK_96M: two flops per bit. Each bit stands alone: a multi-bit
//     setting can show a mix of old and new for a clock while the user changes it.
//   rtc_valid (clk_74a) to CLK_96M: two flops, rtc[64]. rtc[63:0] is a function of registers held by
//     core_bridge_cmd.v since before rtc_valid rose, and the host sends them once: no flops.
//   Block count (clk_74a) to CLK_96M: Gray coded, two flops, steps one at a time. The ring's words
//     are written before the count moves and read by CLK_96M only after.
//   Save access (clk_74a) to CLK_96M: toggle, two flops. Address and data are held until the next
//     access, 1.18 us later at least.
//   Save read word (CLK_96M) to clk_74a: no flops, it is stable from 150 ns after the strobe until
//     the next one, and the bridge samples it inside that window.
//   cfg, v2_offset, v2rom_mask (clk_74a): no flops, written by the game JSON and quiet before reset ends.
//   mvs, prom1_conflict: stay in clk_74a. pll_mvs_cfg.sv takes mvs from any domain.
// CLK_96M to clk_sys is synchronous: same PLL, no false path.
module apf_loader #(
    parameter int DL_PERIOD       = 12,         // CLK_96M clocks per ioctl word
    parameter int SILENCE_CLKS    = 6187,       // 64 us of CLK_96M
    parameter int RESET_HOLD_CLKS = 37125000,   // 0.5 s of clk_74a; the Overdrive holds 2^26, 0.9 s
    parameter bit CD_BUILD        = 0           // the Neo Geo CD core: cfg[31], the CD settings, the disc slots
) (
    input             clk_74a,
    input             CLK_96M,

    input      [31:0] bridge_addr,
    input             bridge_wr,
    input      [31:0] bridge_wr_data,
    input             bridge_rd,
    output     [31:0] bridge_rd_data,       // the top muxes in core_bridge_cmd for 0xF8xxxxxx

    input             reset_n,
    input             dataslot_allcomplete,
    input             reconfiguring,        // pll_pocket
    input             dataslot_update,      // core_bridge_cmd.v: the host (re)loaded a slot
    input      [15:0] dataslot_update_id,
    input      [31:0] dataslot_update_size,
    input             rtc_valid,
    input      [31:0] rtc_date_bcd,
    input      [31:0] rtc_time_bcd,
    output reg  [9:0] datatable_addr = 0,
    output reg        datatable_wren = 0,
    output reg [31:0] datatable_data = 0,
    input      [31:0] datatable_q,
    input      [31:0] cont1_key,
    input      [31:0] cont2_key,
    input             vblank,               // the console's, CLK_48M: the turbo's frame tick

    output reg        ioctl_download = 0,
    output reg  [7:0] ioctl_index = 0,
    output reg        ioctl_wr = 0,
    output reg [26:0] ioctl_addr = 0,
    output reg [15:0] ioctl_dout = 0,

    output     [15:0] joystick_0,           // MiSTer order: 0 R, 1 L, 2 D, 3 U, 4-7 A-D, 8 Start,
    output     [15:0] joystick_1,           // 9 Select, 10 Coin

    output     [63:0] status,
    output     [31:0] cfg,
    output     [64:0] rtc,
    output     [23:0] v2_offset,
    output     [23:0] v2rom_mask,
    output            width320,
    output      [7:0] screen_x,             // CLK_96M, signed, see video_out
    output      [7:0] screen_y,
    output      [2:0] video_slot,
    output            mvs,                  // pll_pocket: clk_74a
    output            apf_core_reset,
    output            prom1_conflict,       // clk_74a

    // CD build, clk_74a: the sizes of slots 2 and 3 in the data table, and a mount request pulse
    output     [31:0] disc_size,
    output reg [31:0] disc_bin_size = 0,
    output reg        cd_mount_req = 0,

    // Backup RAM in CRAM0, through pocket_mem_mux on CLK_96M: bk_req toggles, and bk_ack equals it when the access is over
    output     [14:0] sram_addr,
    output reg        bk_req = 0,
    output            bk_we,
    input             bk_ack,
    // Port B of memcard.v
    output     [11:0] memcard_addr,
    output reg        memcard_wr = 0,
    output reg [15:0] sd_buff_dout = 0,
    input      [15:0] sram_buff_dout,
    input      [15:0] card_buff_dout,
    // Reset Core's save, clk_74a: a data slot write of core_bridge_cmd, whose ports are these while rs_cmd
    output            rs_busy,
    output            rs_cmd,               // from RS_ISSUE: a host command that started before rs_busy has been answered
    output reg        rs_write = 0,
    output     [15:0] rs_slot,
    output     [31:0] rs_bridge,
    output     [31:0] rs_length,
    input             rs_host_free,         // no command in flight
    input             rs_host_done
);

`include "apf_regs.svh"

// ---- Settings, clk_74a ----

reg  [2:0] dipsw = 0;           // {freeze, freeplay, settings mode}
reg        system_type = 1;
reg        memory_card_enable = 0;
reg        video_mode = 0;
reg  [2:0] apf_video_ratio = 0;
reg        pchip_main = 0;
reg  [2:0] pchip_sub = 0;
reg        use_pcm_ovd = 0;     // the inverse of MiSTer's use_pcm
reg  [1:0] cmc_chip = 0, cart_chip = 0;
reg  [2:0] c1_wait = 0;
reg        ms5p = 0, xram = 0, adpcma_ext = 0;
reg [23:0] v2_offset_r = 0, v2rom_mask_r = 0;
reg        cd_type = 0;         // CD build: 1 = CDZ
reg  [1:0] cd_region = 0;
reg        cd_lid = 0;
reg        cd_turbo = 0;
reg  [1:0] cpu_clock = 0, stereo_mix = 0, cart_region = 0, turbo_rate = 1;     // 15/s, the menu's default
reg  [2:0] lr_buttons = 0;
reg  [7:0] screen_x_r = 0, screen_y_r = 0;
reg  [3:0] snd_mute = 0;
reg  [5:0] ch_mute = 0;

wire settings_wr = bridge_wr && bridge_addr[31:12] == 20'hF0000;

always @(posedge clk_74a) if (settings_wr)
    case (bridge_addr[11:0])
        REG_DIPSW:                            dipsw              <= bridge_wr_data[2:0];
        REG_SYSTEM_TYPE_OLD, REG_SYSTEM_TYPE: system_type        <= bridge_wr_data[0];
        REG_MEMCARD_OLD, REG_MEMCARD:         memory_card_enable <= bridge_wr_data[0];
        REG_VIDEO_MODE:                       video_mode         <= bridge_wr_data[0];
        REG_VIDEO_RATIO:                      apf_video_ratio    <= bridge_wr_data[2:0];
        REG_PCHIP_MAIN_OLD, REG_PCHIP_MAIN:   pchip_main         <= bridge_wr_data[0];
        REG_PCHIP_SUB_OLD, REG_PCHIP_SUB:     pchip_sub          <= bridge_wr_data[2:0];
        REG_USE_PCM_OLD, REG_USE_PCM:         use_pcm_ovd        <= bridge_wr_data[0];
        REG_CMC_CHIP_OLD, REG_CMC_CHIP:       cmc_chip           <= bridge_wr_data[1:0];
        REG_CART_CHIP_OLD, REG_CART_CHIP:     cart_chip          <= bridge_wr_data[1:0];
        REG_C1_WAIT_OLD, REG_C1_WAIT:         c1_wait            <= bridge_wr_data[2:0];
        REG_V2_OFFSET_OLD, REG_V2_OFFSET:     v2_offset_r        <= bridge_wr_data[23:0];
        REG_V2_MASK_OLD, REG_V2_MASK:         v2rom_mask_r       <= bridge_wr_data[23:0];
        REG_MS5P:                             ms5p               <= bridge_wr_data[0];
        REG_XRAM:                             xram               <= bridge_wr_data[0];
        REG_ADPCMA_EXT:                       adpcma_ext         <= bridge_wr_data[0];
        REG_CPU_CLOCK:                        cpu_clock          <= bridge_wr_data[1:0];
        REG_LR_BUTTONS:                       lr_buttons         <= bridge_wr_data[2:0];
        REG_TURBO_RATE:                       turbo_rate         <= bridge_wr_data[1:0];
        REG_SCREEN_X:                         screen_x_r         <= bridge_wr_data[7:0];
        REG_SCREEN_Y:                         screen_y_r         <= bridge_wr_data[7:0];
        REG_CH_MUTE:                          ch_mute            <= bridge_wr_data[5:0];
        REG_SND_MUTE:                         snd_mute           <= bridge_wr_data[3:0];
        REG_STEREO_MIX:                       stereo_mix         <= bridge_wr_data[1:0];
        REG_CART_REGION:                      cart_region        <= bridge_wr_data[1:0];
        default: ;
    endcase

// The CD core's own settings, MiSTer's status[2], [11:10] and [15], and Turbo 4x, status[12]
always @(posedge clk_74a) if (CD_BUILD && settings_wr)
    case (bridge_addr[11:0])
        REG_CD_TYPE:   cd_type   <= bridge_wr_data[0];
        REG_CD_REGION: cd_region <= bridge_wr_data[1:0];
        REG_CD_LID:    cd_lid    <= bridge_wr_data[0];
        REG_CD_TURBO:  cd_turbo  <= bridge_wr_data[0];
        default: ;
    endcase

wire [2:0] cart_pchip = pchip_main ? 3'd2 : (pchip_sub >= 3'd1 && pchip_sub <= 3'd5) ? 3'd2 + pchip_sub : 3'd0;

assign cfg = {1'(CD_BUILD), c1_wait[1:0], c1_wait[2], cmc_chip, cart_chip, ~use_pcm_ovd, cart_pchip,
              adpcma_ext, xram, ms5p, 17'd0};
assign v2_offset  = v2_offset_r;
assign v2rom_mask = v2rom_mask_r;
assign mvs        = system_type & ~CD_BUILD;

// ---- Slot decode, clk_74a ----

reg        slot_hit;
reg  [4:0] w_index;
reg [25:0] w_off;

always_comb begin
    slot_hit = bridge_addr[27:26] == 0;
    w_off    = bridge_addr[25:0];
    w_index  = IDX_V;
    case (bridge_addr[31:28])
        4'h1: begin
            slot_hit = bridge_addr[27:24] == 0;
            w_off    = {6'd0, bridge_addr[19:0]};
            casez (bridge_addr[23:19])
                5'b0????,
                5'b100??: begin w_index = IDX_P; w_off = {2'd0, bridge_addr[23:0]}; end
                5'b1010?: w_index = IDX_BIOS;
                5'b1100?: w_index = IDX_SROM;
                5'b1101?: w_index = IDX_SFIX;
                5'b11111: begin w_index = IDX_M1; w_off = {7'd0, bridge_addr[18:0]}; end
                default:  slot_hit = 0;
            endcase
        end
        4'h2: w_index = IDX_V;
        4'h4: w_index = IDX_CROM;
        4'h5: begin
            w_index  = IDX_LO;
            slot_hit = bridge_addr[27:16] == 0;     // as MiSTer, which loads only 0x10000 of a larger file
        end
        default: slot_hit = 0;
    endcase
end

wire slot_wr = bridge_wr && slot_hit;

// ---- Reset Core writes the saves to the SD, clk_74a ----
// The host writes a nonvolatile slot on Quit only. Reset Core asks for the same writes: the card and, in MVS, the backup RAM. The
// core stays in reset until they end, so that the BIOS does not change what the host is reading. An error, as a file that does not
// exist yet, is left for Quit to write. A host that does not answer costs 8 reset holds, 4 s, and the core goes on.

localparam [2:0] RS_IDLE = 0, RS_FREE = 1, RS_ISSUE = 2, RS_LOW = 3, RS_DONE = 4;

reg  [2:0] rs_st = RS_IDLE;
reg        rs_backup = 0;
reg [28:0] rs_time = 0;

wire rs_start = settings_wr && bridge_addr[11:0] == REG_CORE_RESET && bridge_wr_data[0];

assign rs_busy   = rs_st != RS_IDLE;
assign rs_cmd    = rs_st == RS_ISSUE || rs_st == RS_LOW || rs_st == RS_DONE;
assign rs_slot   = rs_backup ? 16'h0102 : 16'h0101;
assign rs_bridge = rs_backup ? 32'h7000_0000 : 32'h6000_0000;
assign rs_length = rs_backup ? 32'd65536 : 32'd8192;

always @(posedge clk_74a) begin
    rs_time <= rs_time + 1'd1;
    case (rs_st)
        RS_FREE:  if (rs_host_free) rs_st <= RS_ISSUE;
        RS_ISSUE: begin                         // the parameters are on the ports since this clock; the edge follows
            rs_write <= 1;
            rs_st    <= RS_LOW;
        end
        RS_LOW:   if (!rs_host_done) begin
            rs_write <= 0;
            rs_st    <= RS_DONE;
        end
        RS_DONE:  if (rs_host_done) begin
            rs_backup <= mvs & ~rs_backup;
            rs_st     <= (mvs & ~rs_backup) ? RS_FREE : RS_IDLE;
        end
        default:  if (rs_start) begin
            rs_backup <= 0;
            rs_time   <= 0;
            rs_st     <= RS_FREE;
        end
    endcase
    if (rs_busy && rs_time == 29'(8 * RESET_HOLD_CLKS)) begin
        rs_write <= 0;
        rs_st    <= RS_IDLE;
    end
end

// ---- Core reset, clk_74a ----

reg [25:0] reset_timer = 26'(RESET_HOLD_CLKS);
reg        core_reset_74 = 1;
reg        first_load = 1;
// A write to a game ROM (P, S, M1, V, C) sets first_load again. The BIOS, SFIX and LO slots leave it alone.
wire       game_wr = slot_wr && (w_index == IDX_P || w_index == IDX_SROM || w_index == IDX_M1
                                 || w_index == IDX_V || w_index == IDX_CROM);

wire reset_restart = ~reset_n | ~dataslot_allcomplete | reconfiguring | slot_wr
                   | rs_start | rs_busy
                   | (settings_wr && bridge_addr[11:0] == REG_SYSTEM_TYPE && bridge_wr_data[0] != system_type)
                   | (settings_wr && bridge_addr[11:0] == REG_CPU_CLOCK && bridge_wr_data[1:0] != cpu_clock)
                   | (CD_BUILD && settings_wr && bridge_addr[11:0] == REG_CD_TYPE && bridge_wr_data[0] != cd_type)
                   | (CD_BUILD && settings_wr && bridge_addr[11:0] == REG_CD_TURBO && bridge_wr_data[0] != cd_turbo)
                   | (settings_wr && bridge_addr[11:0] == REG_CART_REGION && bridge_wr_data[1:0] != cart_region)
                   | (CD_BUILD && settings_wr && bridge_addr[11:0] == REG_CD_REGION && bridge_wr_data[1:0] != cd_region);

always @(posedge clk_74a) begin
    if (reset_restart) reset_timer <= 26'(RESET_HOLD_CLKS);
    else if (reset_timer != 0) reset_timer <= reset_timer - 1'd1;
    core_reset_74 <= reset_restart || reset_timer != 0;
    if (!core_reset_74) first_load <= 0;
    if (game_wr) first_load <= 1;               // a new game's ROMs: build its masks again
end

// ---- Settings the menu reads back, clk_74a ----

reg [31:0] settings_rd = 0;

always @(posedge clk_74a) if (bridge_rd && bridge_addr[31:12] == 20'hF0000)
    case (bridge_addr[11:0])
        REG_SYSTEM_TYPE: settings_rd <= 32'(system_type);
        REG_VIDEO_MODE:  settings_rd <= 32'(video_mode);
        REG_VIDEO_RATIO: settings_rd <= 32'(apf_video_ratio);
        REG_DIPSW:       settings_rd <= 32'(dipsw);
        REG_MEMCARD:     settings_rd <= 32'(memory_card_enable);
        REG_CPU_CLOCK:   settings_rd <= 32'(cpu_clock);
        REG_LR_BUTTONS:  settings_rd <= 32'(lr_buttons);
        REG_TURBO_RATE:  settings_rd <= 32'(turbo_rate);
        REG_SCREEN_X:    settings_rd <= 32'($signed(screen_x_r));
        REG_SCREEN_Y:    settings_rd <= 32'($signed(screen_y_r));
        REG_CH_MUTE:     settings_rd <= 32'(ch_mute);
        REG_SND_MUTE:    settings_rd <= 32'(snd_mute);
        REG_STEREO_MIX:  settings_rd <= 32'(stereo_mix);
        REG_CART_REGION: settings_rd <= 32'(cart_region);
        REG_CD_TYPE:     settings_rd <= 32'(cd_type);
        REG_CD_REGION:   settings_rd <= 32'(cd_region);
        REG_CD_LID:      settings_rd <= 32'(cd_lid);
        REG_CD_TURBO:    settings_rd <= 32'(cd_turbo);
        default:         settings_rd <= 0;
    endcase

// ---- Save slots in the data table, clk_74a. As memtest_top.v, with the second slot ----
// The CD build also reads the size words of the disc slots, which the host fills in when it loads them.

reg [1:0] dt_wait = 0;
reg [1:0] dt_take = 0;      // the size word at this address is slot 2's or slot 3's
reg [31:0] table_size = 0;
reg [31:0] picked_size = 0;
// A pick's own command carries the size, and the order of that command and the table's word is not known
assign disc_size = picked_size != 0 ? picked_size : table_size;
always @(posedge clk_74a) begin
    if (CD_BUILD && dataslot_update && dataslot_update_id == 16'(SLOT_DISC)) picked_size <= dataslot_update_size;
    datatable_wren <= 0;
    dt_wait <= dt_wait + 1'b1;
    if (dt_wait == 2'd3) begin
        if (datatable_addr[0]) begin
            datatable_addr <= datatable_addr + 1'b1;
            dt_take <= 0;
            if (dt_take[0]) table_size    <= datatable_q;
            if (dt_take[1]) disc_bin_size <= datatable_q;
        end
        else if (CD_BUILD && (datatable_q == SLOT_DISC || datatable_q == SLOT_DISC_BIN)) begin
            datatable_addr <= datatable_addr + 1'b1;
            dt_take <= {datatable_q == SLOT_DISC_BIN, datatable_q == SLOT_DISC};
        end
        else if (datatable_q == SLOT_MEMCARD || datatable_q == SLOT_BACKUP) begin
            datatable_addr <= datatable_addr + 1'b1;
            datatable_data <= datatable_q == SLOT_MEMCARD ? SIZE_MEMCARD : SIZE_BACKUP;
            datatable_wren <= 1;
        end
`ifdef NEOGEO_WAIT_COUNTER
        else if (datatable_q == 32'h103) begin      // wait_counter.sv
            datatable_addr <= datatable_addr + 1'b1;
            datatable_data <= 32'd8192;                         // layout 3's 8 records and timelines
            datatable_wren <= 1;
        end
`endif
        else datatable_addr <= datatable_addr >= 10'd126 ? 10'd0 : datatable_addr + 2'd2;
    end
end

// ---- Mount request, clk_74a: the host loaded slot 2, or finished a load with a disc in ----

reg allcomplete_d = 0;
always @(posedge clk_74a) begin
    allcomplete_d <= dataslot_allcomplete;
    cd_mount_req  <= CD_BUILD && ((dataslot_update && dataslot_update_id == 16'(SLOT_DISC))
                                  || (dataslot_allcomplete && !allcomplete_d && disc_size != 0));
end

// ---- The ring, write side, clk_74a ----

(* ramstyle = "M10K, no_rw_check" *) reg [31:0] ring [0:255];

wire       w_is_fix = w_index == IDX_SROM || w_index == IDX_SFIX;
wire [4:0] w_mask   = w_index == IDX_CROM ? 5'd31 : w_is_fix ? 5'd7 : 5'd0;     // bridge words per block, minus 1
wire [4:0] w_pos    = w_off[6:2] & w_mask;
wire       w_first  = w_pos == 0;

reg  [7:0] wp = 0, wp_commit = 0;
reg  [3:0] blocks = 0, blocks_gray = 0;
reg        open = 0, data_due = 0, last_due = 0;
reg  [4:0] open_index = 0;
reg [25:0] next_off = 0;
reg [31:0] data_r = 0;
reg        prom_past_8m = 0, prom1_alone = 0, reset_n_d = 0;

wire       w_seq  = w_index == open_index && w_off == next_off;
wire       w_cont = open && w_seq;

wire [3:0] blocks_next = blocks + 1'd1;
wire [7:0] wp_next     = wp + 1'd1;

// The header at the first word, the word a clock later: bridge writes are 88 clocks apart
wire        ring_hdr = slot_wr && w_first;
wire  [7:0] ring_wa  = ring_hdr ? wp_commit : wp;
wire [31:0] ring_wd  = ring_hdr ? {1'b0, w_index, w_off} : data_r;

always @(posedge clk_74a) if (ring_hdr || data_due) ring[ring_wa] <= ring_wd;

always @(posedge clk_74a) begin
    if (slot_wr) begin
        open       <= w_first || w_cont;
        open_index <= w_index;
        next_off   <= w_off + 26'd4;
        if (w_first || w_cont) begin
            data_due <= 1;
            last_due <= w_pos == w_mask;
            data_r   <= bridge_wr_data;
        end
        if (w_first) wp <= wp_commit + 1'd1;
    end

    if (data_due) begin
        data_due <= 0;
        wp       <= wp_next;
        if (last_due) begin
            wp_commit   <= wp_next;
            blocks      <= blocks_next;
            blocks_gray <= blocks_next ^ (blocks_next >> 1);
        end
    end

    // A file reaching 0x800000 runs on from below it; prom1 starts there on its own
    reset_n_d <= reset_n;
    if (slot_wr && w_index == IDX_P && w_off == 26'h800000) begin
        if (w_seq) prom_past_8m <= 1;
        else       prom1_alone  <= 1;
    end
    if (reset_n_d && !reset_n) begin
        prom_past_8m <= 0;
        prom1_alone  <= 0;
    end
end

assign prom1_conflict = prom_past_8m & prom1_alone;

// ---- Save access, clk_74a ----

reg        sv_tog = 0, sv_we = 0, sv_backup = 0;
reg [13:0] sv_addr = 0;     // in 32-bit words
reg [31:0] sv_data = 0;

always @(posedge clk_74a)
    if ((bridge_wr || bridge_rd) && bridge_addr[31:29] == 3'b011) begin
        sv_tog    <= ~sv_tog;
        sv_we     <= bridge_wr;
        sv_backup <= bridge_addr[28];
        sv_addr   <= bridge_addr[15:2];
        sv_data   <= bridge_wr_data;
    end

// ---- Crossing to CLK_96M ----

function automatic [11:0] pick_keys(input [31:0] k);
    pick_keys = {k[15:14], k[9:0]};
endfunction

localparam int SYNC_W = 3 + 24 + 3 + 3 + 3 + 4 + 1 + 4 + 8 + 16 + 10 + 4;

wire [SYNC_W-1:0] sync_in = {core_reset_74, first_load, rtc_valid,
                             pick_keys(cont2_key), pick_keys(cont1_key), apf_video_ratio, dipsw,
                             memory_card_enable, video_mode, system_type, blocks_gray, sv_tog,
                             cd_type, cd_region, cd_lid, cd_turbo,
                             cpu_clock, stereo_mix, cart_region, turbo_rate, lr_buttons, screen_x_r, screen_y_r, snd_mute, ch_mute};
reg  [SYNC_W-1:0] sync_1 = 0, sync_2 = 0;

always @(posedge CLK_96M) begin
    sync_1 <= sync_in;
    sync_2 <= sync_1;
end

wire        core_reset_s, first_load_s, rtc_valid_s, memory_card_s, video_mode_s, system_type_s, sv_tog_s;
wire        cd_type_s, cd_lid_s, cd_turbo_s;
wire  [1:0] cd_region_s;
wire [11:0] key2_s, key1_s;
wire  [1:0] cpu_clock_s, stereo_mix_s, cart_region_s, turbo_rate_s;
wire  [2:0] lr_buttons_s;
wire  [3:0] snd_mute_s;
wire  [5:0] ch_mute_s;
wire  [2:0] ratio_s, dipsw_s;
wire  [3:0] blocks_s;
assign {core_reset_s, first_load_s, rtc_valid_s, key2_s, key1_s, ratio_s, dipsw_s,
        memory_card_s, video_mode_s, system_type_s, blocks_s, sv_tog_s,
        cd_type_s, cd_region_s, cd_lid_s, cd_turbo_s,
        cpu_clock_s, stereo_mix_s, cart_region_s, turbo_rate_s, lr_buttons_s, screen_x, screen_y, snd_mute_s, ch_mute_s} = sync_2;

// {Start, Select, R1, L1, Y, X, B, A, R, L, D, U} of the APF map. L1 is the A+B button and R1 C+D, MiSTer's joystick[13:12];
// L/R Buttons can make either of them the ABC button, joystick[11], as MiSTer's J1 line has it, or the turbo key (3 L, 4 R):
// while it is held, A-D pass only in the pressed half of the turbo pulse, and the key itself presses nothing
function automatic [15:0] joy(input [11:0] k, input [2:0] lr, input pulse);
    logic turbo;
    turbo = lr == 3'd3 ? k[8] : lr == 3'd4 ? k[9] : 1'b0;
    joy = {2'd0, k[9] & lr != 3'd2 & lr != 3'd4, k[8] & lr != 3'd1 & lr != 3'd3, k[8] & lr == 3'd1 | k[9] & lr == 3'd2,
           k[10], k[10], k[11], k[7:4] & {4{pulse | ~turbo}}, k[0], k[1], k[2], k[3]};
endfunction

// The turbo pulse, a pad each: N frames pressed, N released (N = 3, 2, 1 for Turbo Rate 0, 1, 2). It moves when vblank ends,
// as far as it can be from the vblank interrupt, where games read the pads. A press of A-D or of
// either shoulder key restarts it pressed, and the partial frame of the press does not count, so it never cuts a press short
reg  [1:0] vb_s = 0;
reg        vb_d = 0;
always @(posedge CLK_96M) begin
    vb_s <= {vb_s[0], vblank};
    vb_d <= vb_s[1];
end
wire       frame = ~vb_s[1] & vb_d;
wire [1:0] turbo_n = turbo_rate_s == 2'd0 ? 2'd3 : turbo_rate_s == 2'd2 ? 2'd1 : 2'd2;

reg  [5:0] keys_d1 = 0, keys_d2 = 0;
reg  [1:0] tcnt1 = 0, tcnt2 = 0;
reg        pulse1 = 1, pulse2 = 1;
always @(posedge CLK_96M) begin
    keys_d1 <= key1_s[9:4];
    keys_d2 <= key2_s[9:4];
    if (|(key1_s[9:4] & ~keys_d1)) begin tcnt1 <= 0; pulse1 <= 1; end
    else if (frame) begin
        if (tcnt1 >= turbo_n) begin tcnt1 <= 1; pulse1 <= ~pulse1; end
        else tcnt1 <= tcnt1 + 1'd1;
    end
    if (|(key2_s[9:4] & ~keys_d2)) begin tcnt2 <= 0; pulse2 <= 1; end
    else if (frame) begin
        if (tcnt2 >= turbo_n) begin tcnt2 <= 1; pulse2 <= ~pulse2; end
        else tcnt2 <= tcnt2 + 1'd1;
    end
end

assign joystick_0 = joy(key1_s, lr_buttons_s, pulse1);
assign joystick_1 = joy(key2_s, lr_buttons_s, pulse2);

assign apf_core_reset = core_reset_s;
assign width320       = ratio_s[2];
assign video_slot     = ratio_s;

// MiSTer's bits: 0 = loading, 1 = MVS, 3 = PAL, 4 = card unplugged (neogeo.sv:1311), 5-6 stereo mix, 7-9 DIP settings, freeplay and
// freeze, 14 = manual reset (neogeo.sv:170), 16 = 304 wide (neogeo.sv:159), 25-28 FM, ADPCM-A, ADPCM-B, PSG mutes,
// 57-62 the ADPCM-A channel mutes. 45-46 are the Pocket's 68K clock, 31-32 its cart region.
// The CD build adds 2 CD/CDZ, 10-11 region, 12 Turbo 4x and 15 lid open. 29-30, MiSTer's CD speed, stay 0: the top sets the speed
// 43-44, MiSTer's multitaps, stay off: no Pocket core has them to check against, and they cannot be tested here (owner, 2026-11-11)
assign status = {1'd0, ch_mute_s, 10'd0, cpu_clock_s, 2'd0, 10'd0,
                 cart_region_s, 2'd0, snd_mute_s, 8'd0, ~ratio_s[2], cd_lid_s, core_reset_s & ~first_load_s, 1'd0, cd_turbo_s, cd_region_s,
                 dipsw_s, stereo_mix_s, memory_card_s, video_mode_s, cd_type_s, system_type_s,
                 core_reset_s & first_load_s};

// uPD4990 layout (upd4990.v:51). APF words, from the 0x0090 command in Analogue's developer docs:
// date 0xYYYYMMDD, time [27:24] weekday 0-6, [23:0] 0xHHMMSS. The docs do not say which word holds
// the weekday or which day is 0: not confirmed, see docs/hw-tests.md.
assign rtc = {rtc_valid_s, 13'd0, rtc_time_bcd[26:24] + 3'd1, rtc_date_bcd[23:16],
              3'd0, rtc_date_bcd[12:8], 2'd0, rtc_date_bcd[5:0],
              2'd0, rtc_time_bcd[21:16], 1'b0, rtc_time_bcd[14:8], 1'b0, rtc_time_bcd[6:0]};

// ---- The ring, read side, CLK_96M ----

localparam [1:0] R_IDLE = 0, R_HDR = 1, R_SLOT = 2, R_WORD = 3;

reg  [1:0] st = R_IDLE;
reg  [3:0] t = 0;
reg  [7:0] rp = 0, ra = 0;
reg  [3:0] blocks_rd = 0;
reg [31:0] rd_q = 0;
reg  [4:0] h_index = 0;
reg [25:0] h_base = 0;
reg  [5:0] i = 0;           // output word of the block
reg  [1:0] sel = 0;
reg  [7:0] lo = 0, hi = 0;
reg [12:0] silence = 0;

wire pending = (blocks_rd ^ (blocks_rd >> 1)) != blocks_s;

wire is_fix = h_index == IDX_SROM || h_index == IDX_SFIX;
wire is_spr = h_index == IDX_CROM;
wire is_lo  = h_index == IDX_LO;

wire [5:0] last_i = is_spr ? 6'd63 : is_fix ? 6'd15 : is_lo ? 6'd3 : 6'd1;
wire [7:0] rp_step = is_spr ? 8'd33 : is_fix ? 8'd9 : 8'd2;

// The byte of the block for this output word: t[1] is 0 for its low byte, 1 for its high byte
wire [4:0] fix_k = {i[3:0], t[1]};
wire [6:0] src = is_fix ? {2'd0, ~fix_k[1], fix_k[0], fix_k[4], fix_k[3], fix_k[2]}
               : is_spr ? {~i[1], i[5], i[4], i[3], i[2], ~i[0], t[1]}
               : is_lo  ? {5'd0, i[1:0]}
               :          {5'd0, i[0], t[1]};

wire [7:0] rd_byte = sel == 0 ? rd_q[31:24] : sel == 1 ? rd_q[23:16] : sel == 2 ? rd_q[15:8] : rd_q[7:0];

always @(posedge CLK_96M) begin
    rd_q <= ring[ra];

    case (st)
        R_IDLE:
            if (pending) begin
                ra <= rp;
                t  <= 0;
                st <= R_HDR;
            end else if (ioctl_download) begin
                silence <= silence + 1'd1;
                if (silence == 13'(SILENCE_CLKS - 1)) ioctl_download <= 0;
            end

        R_HDR: begin
            t <= t + 1'd1;
            if (t == 1) begin
                h_index <= rd_q[30:26];
                h_base  <= rd_q[25:0];
                i       <= 0;
                t       <= 0;
                st      <= ioctl_download && ioctl_index == 8'(rd_q[30:26]) ? R_WORD : R_SLOT;
            end
        end

        // MiSTer takes the index a clk_sys later, so each edge gets time to settle
        R_SLOT: begin
            t <= t + 1'd1;
            case (t)
                0:  ioctl_download <= 0;
                4:  ioctl_index    <= 8'(h_index);
                8:  ioctl_download <= 1;
                12: begin
                    t  <= 0;
                    st <= R_WORD;
                end
                default: ;
            endcase
        end

        // Two reads per word, a clock to load rd_q and one to see it
        default: begin
            t <= t + 1'd1;
            if (t == 0 || t == 2) begin
                ra  <= rp + 8'd1 + 8'(src[6:2]);
                sel <= src[1:0];
            end
            if (t == 2) lo <= rd_byte;
            if (t == 4) hi <= rd_byte;
            if (t == 5) begin
                ioctl_addr <= (is_lo ? {h_base, 1'b0} : {1'b0, h_base}) | {20'd0, i, 1'b0};
                ioctl_dout <= is_lo ? {8'h00, lo} : {hi, lo};
            end
            if (t == 6) ioctl_wr <= 1;
            if (t == 8) ioctl_wr <= 0;
            if (t == 4'(DL_PERIOD - 1)) begin
                t <= 0;
                i <= i + 1'd1;
                if (i == last_i) begin
                    rp        <= rp + rp_step;
                    blocks_rd <= blocks_rd + 1'd1;
                    silence   <= 0;
                    st        <= R_IDLE;
                end
            end
        end
    endcase
end

// ---- Saves, CLK_96M. Port B clocks at clk_sys: each step leaves it two clocks of CLK_96M ----

reg        sv_tog_d = 0, sv_busy = 0, sv_half = 0, sv_wait = 0;
reg  [3:0] sv_t = 0;
reg [31:0] sv_rd_word = 0;

wire        sv_cram  = sv_backup & ~CD_BUILD;
wire [15:0] sv_wr_le = sv_half ? {sv_data[7:0], sv_data[15:8]} : {sv_data[23:16], sv_data[31:24]};

assign bk_we          = sv_we;
assign sram_addr      = {sv_addr, sv_half};
assign memcard_addr   = {sv_addr[10:0], sv_half};
assign bridge_rd_data = bridge_addr[31:28] == 4'hF ? settings_rd : sv_rd_word;

always @(posedge CLK_96M) begin
    sv_tog_d <= sv_tog_s;
    if (sv_tog_d != sv_tog_s) begin
        sv_busy <= 1;
        sv_half <= 0;
        sv_t    <= 0;
    end else if (sv_busy && sv_cram) begin
        if (!sv_wait) begin
            sd_buff_dout <= sv_wr_le;
            bk_req       <= ~bk_req;
            sv_wait      <= 1;
        end else if (bk_req == bk_ack) begin
            sv_wait <= 0;
            sv_half <= 1;
            if (sv_half) begin
                sv_busy <= 0;
                if (!sv_we) sv_rd_word[15:0] <= {sram_buff_dout[7:0], sram_buff_dout[15:8]};
            end else if (!sv_we) sv_rd_word[31:16] <= {sram_buff_dout[7:0], sram_buff_dout[15:8]};
        end
    end else if (sv_busy) begin
        sv_t <= sv_t + 1'd1;
        case (sv_t)
            0, 6: sd_buff_dout <= sv_wr_le;
            1, 7: memcard_wr <= sv_we & ~sv_backup;
            3, 9: memcard_wr <= 0;
            5: begin
                if (!sv_we) sv_rd_word[31:16] <= {card_buff_dout[7:0], card_buff_dout[15:8]};
                sv_half <= 1;
            end
            11: begin
                if (!sv_we) sv_rd_word[15:0] <= {card_buff_dout[7:0], card_buff_dout[15:8]};
                sv_busy <= 0;
            end
            default: ;
        endcase
    end
end

endmodule
