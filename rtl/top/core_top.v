//
// User core top-level
//
// Instantiated by the real top-level: apf_top
//
// Two parts, under different terms. Analogue's, under its EULA: the port list, the pin tie-offs and the host
// command wiring with the core_bridge_cmd instance, from core_top.v of its core template v1.3.0 (the template's
// src/fpga/apf files name the EULA). This project's: the edits among those, and all from "// Clocks" on, which
// join the PLL, loader, Neo Geo core, video and audio, are free software under the GNU General Public License, v3 or later.
//

`default_nettype none

module core_top #(
    parameter RESET_HOLD_CLKS = 37125000    // of apf_loader, 0.5 s of clk_74a; benches shorten it
) (

//
// physical connections
//

///////////////////////////////////////////////////
// clock inputs 74.25mhz. not phase aligned, so treat these domains as asynchronous

input   wire            clk_74a, // mainclk1
input   wire            clk_74b, // mainclk1 

///////////////////////////////////////////////////
// cartridge interface
// switches between 3.3v and 5v mechanically
// output enable for multibit translators controlled by pic32

// GBA AD[15:8]
inout   wire    [7:0]   cart_tran_bank2,
output  wire            cart_tran_bank2_dir,

// GBA AD[7:0]
inout   wire    [7:0]   cart_tran_bank3,
output  wire            cart_tran_bank3_dir,

// GBA A[23:16]
inout   wire    [7:0]   cart_tran_bank1,
output  wire            cart_tran_bank1_dir,

// GBA [7] PHI#
// GBA [6] WR#
// GBA [5] RD#
// GBA [4] CS1#/CS#
//     [3:0] unwired
inout   wire    [7:4]   cart_tran_bank0,
output  wire            cart_tran_bank0_dir,

// GBA CS2#/RES#
inout   wire            cart_tran_pin30,
output  wire            cart_tran_pin30_dir,
// when GBC cart is inserted, this signal when low or weak will pull GBC /RES low with a special circuit
// the goal is that when unconfigured, the FPGA weak pullups won't interfere.
// thus, if GBC cart is inserted, FPGA must drive this high in order to let the level translators
// and general IO drive this pin.
output  wire            cart_pin30_pwroff_reset,

// GBA IRQ/DRQ
inout   wire            cart_tran_pin31,
output  wire            cart_tran_pin31_dir,

// infrared
input   wire            port_ir_rx,
output  wire            port_ir_tx,
output  wire            port_ir_rx_disable, 

// GBA link port
inout   wire            port_tran_si,
output  wire            port_tran_si_dir,
inout   wire            port_tran_so,
output  wire            port_tran_so_dir,
inout   wire            port_tran_sck,
output  wire            port_tran_sck_dir,
inout   wire            port_tran_sd,
output  wire            port_tran_sd_dir,
 
///////////////////////////////////////////////////
// cellular psram 0 and 1, two chips (64mbit x2 dual die per chip)

output  wire    [21:16] cram0_a,
inout   wire    [15:0]  cram0_dq,
input   wire            cram0_wait,
output  wire            cram0_clk,
output  wire            cram0_adv_n,
output  wire            cram0_cre,
output  wire            cram0_ce0_n,
output  wire            cram0_ce1_n,
output  wire            cram0_oe_n,
output  wire            cram0_we_n,
output  wire            cram0_ub_n,
output  wire            cram0_lb_n,

output  wire    [21:16] cram1_a,
inout   wire    [15:0]  cram1_dq,
input   wire            cram1_wait,
output  wire            cram1_clk,
output  wire            cram1_adv_n,
output  wire            cram1_cre,
output  wire            cram1_ce0_n,
output  wire            cram1_ce1_n,
output  wire            cram1_oe_n,
output  wire            cram1_we_n,
output  wire            cram1_ub_n,
output  wire            cram1_lb_n,

///////////////////////////////////////////////////
// sdram, 512mbit 16bit

output  wire    [12:0]  dram_a,
output  wire    [1:0]   dram_ba,
inout   wire    [15:0]  dram_dq,
output  wire    [1:0]   dram_dqm,
output  wire            dram_clk,
output  wire            dram_cke,
output  wire            dram_ras_n,
output  wire            dram_cas_n,
output  wire            dram_we_n,

///////////////////////////////////////////////////
// sram, 1mbit 16bit

output  wire    [16:0]  sram_a,
inout   wire    [15:0]  sram_dq,
output  wire            sram_oe_n,
output  wire            sram_we_n,
output  wire            sram_ub_n,
output  wire            sram_lb_n,

///////////////////////////////////////////////////
// vblank driven by dock for sync in a certain mode

input   wire            vblank,

///////////////////////////////////////////////////
// i/o to 6515D breakout usb uart

output  wire            dbg_tx,
input   wire            dbg_rx,

///////////////////////////////////////////////////
// i/o pads near jtag connector user can solder to

output  wire            user1,
input   wire            user2,

///////////////////////////////////////////////////
// RFU internal i2c bus 

inout   wire            aux_sda,
output  wire            aux_scl,

///////////////////////////////////////////////////
// RFU, do not use
output  wire            vpll_feed,


//
// logical connections
//

///////////////////////////////////////////////////
// video, audio output to scaler
output  wire    [23:0]  video_rgb,
output  wire            video_rgb_clock,
output  wire            video_rgb_clock_90,
output  wire            video_de,
output  wire            video_skip,
output  wire            video_vs,
output  wire            video_hs,
    
output  wire            audio_mclk,
input   wire            audio_adc,
output  wire            audio_dac,
output  wire            audio_lrck,

///////////////////////////////////////////////////
// bridge bus connection
// synchronous to clk_74a
output  wire            bridge_endian_little,
input   wire    [31:0]  bridge_addr,
input   wire            bridge_rd,
output  wire    [31:0]  bridge_rd_data,
input   wire            bridge_wr,
input   wire    [31:0]  bridge_wr_data,

///////////////////////////////////////////////////
// controller data
// 
// key bitmap:
//   [0]    dpad_up
//   [1]    dpad_down
//   [2]    dpad_left
//   [3]    dpad_right
//   [4]    face_a
//   [5]    face_b
//   [6]    face_x
//   [7]    face_y
//   [8]    trig_l1
//   [9]    trig_r1
//   [10]   trig_l2
//   [11]   trig_r2
//   [12]   trig_l3
//   [13]   trig_r3
//   [14]   face_select
//   [15]   face_start
//   [31:28] type
// joy values - unsigned
//   [ 7: 0] lstick_x
//   [15: 8] lstick_y
//   [23:16] rstick_x
//   [31:24] rstick_y
// trigger values - unsigned
//   [ 7: 0] ltrig
//   [15: 8] rtrig
//
input   wire    [31:0]  cont1_key,
input   wire    [31:0]  cont2_key,
input   wire    [31:0]  cont3_key,
input   wire    [31:0]  cont4_key,
input   wire    [31:0]  cont1_joy,
input   wire    [31:0]  cont2_joy,
input   wire    [31:0]  cont3_joy,
input   wire    [31:0]  cont4_joy,
input   wire    [15:0]  cont1_trig,
input   wire    [15:0]  cont2_trig,
input   wire    [15:0]  cont3_trig,
input   wire    [15:0]  cont4_trig
    
);

// not using the IR port, so turn off both the LED, and
// disable the receive circuit to save power
assign port_ir_tx = 0;
assign port_ir_rx_disable = 1;

// bridge endianness
assign bridge_endian_little = 0;

// cart is unused, so set all level translators accordingly
// directions are 0:IN, 1:OUT
assign cart_tran_bank3 = 8'hzz;
assign cart_tran_bank3_dir = 1'b0;
assign cart_tran_bank2 = 8'hzz;
assign cart_tran_bank2_dir = 1'b0;
assign cart_tran_bank1 = 8'hzz;
assign cart_tran_bank1_dir = 1'b0;
assign cart_tran_bank0 = 4'hf;
assign cart_tran_bank0_dir = 1'b1;
assign cart_tran_pin30 = 1'b0;      // reset or cs2, we let the hw control it by itself
assign cart_tran_pin30_dir = 1'bz;
assign cart_pin30_pwroff_reset = 1'b0;  // hardware can control this
assign cart_tran_pin31 = 1'bz;      // input
assign cart_tran_pin31_dir = 1'b0;  // input

// link port is unused, set to input only to be safe
// each bit may be bidirectional in some applications
assign port_tran_so = 1'bz;
assign port_tran_so_dir = 1'b0;     // SO is output only
assign port_tran_si = 1'bz;
assign port_tran_si_dir = 1'b0;     // SI is input only
assign port_tran_sck = 1'bz;
assign port_tran_sck_dir = 1'b0;    // clock direction can change
assign port_tran_sd = 1'bz;
assign port_tran_sd_dir = 1'b0;     // SD is input and not used

// tie off the rest of the pins we are not using
assign dbg_tx = 1'bZ;
assign user1 = 1'bZ;
assign aux_scl = 1'bZ;
assign vpll_feed = 1'bZ;


// Host commands and the data table, as the template

    wire            reset_n;
    wire    [31:0]  cmd_bridge_rd_data;

    wire            clk_96m, clk_48m, clk_pix, clk_pix_90, pll_locked, pll_reconfiguring;
    wire            pll_locked_s;
synch_3 s01(pll_locked, pll_locked_s, clk_74a);

    // The host starts writing data slots after setup is done. Hold that until the PLL has taken the
    // reset value of mvs and the SDRAM has left its 125 us startup after lock (2^15 clocks): the
    // loader has no way to wait. Both flags stay up once set: core_bridge_cmd.v sends "ready to run"
    // on every rising edge of setup done, and an MVS/AES relock with a game running must not.
    reg     [15:0]  setup_cnt = 0;
    reg             status_boot_done = 0;
    reg             status_setup_done = 0;
always @(posedge clk_74a) begin
    if (!pll_locked_s || pll_reconfiguring) setup_cnt <= 0;
    else if (!setup_cnt[15]) setup_cnt <= setup_cnt + 1'b1;
    if (pll_locked_s) status_boot_done <= 1;
    if (setup_cnt[15]) status_setup_done <= 1;
end
    wire            status_running = reset_n;

    wire            dataslot_requestread;
    wire    [15:0]  dataslot_requestread_id;
    wire            dataslot_requestread_ack = 1;
    wire            dataslot_requestread_ok = 1;

    wire            dataslot_requestwrite;
    wire    [15:0]  dataslot_requestwrite_id;
    wire    [31:0]  dataslot_requestwrite_size;
    wire            dataslot_requestwrite_ack = 1;
    wire            dataslot_requestwrite_ok = 1;

    wire            dataslot_update;
    wire    [15:0]  dataslot_update_id;
    wire    [31:0]  dataslot_update_size;

    wire            dataslot_allcomplete;

    wire     [31:0] rtc_epoch_seconds;
    wire     [31:0] rtc_date_bcd;
    wire     [31:0] rtc_time_bcd;
    wire            rtc_valid;

`ifdef NEOGEO_SS
    // Save states: the console is the save state netlist of neogeo_pocket (tools/ss_gen.py) and rtl/ss/ss_engine.sv
    // answers the Pocket's commands (docs/2026-11-17-save-states-assessment.md, section 12)
    wire            savestate_supported = 1;
    wire    [31:0]  savestate_addr, savestate_size, savestate_maxloadsize, ss_rd_data;
    wire            savestate_start, savestate_start_ack, savestate_start_busy, savestate_start_ok, savestate_start_err;
    wire            savestate_load, savestate_load_ack, savestate_load_busy, savestate_load_ok, savestate_load_err;
    wire            save_quiet, ss_freeze, ss_restore, ss_mem_we, ss_mem_rd, ss_busy;
    wire     [4:0]  ss_mem_sel;
    wire    [15:0]  ss_mem_addr;
`ifdef NEOGEO_CD
    wire    [31:0]  ss_mem_wdata, ss_mem_rdata;        // ss_core.sv's SS_MEM_DW
`else
    wire    [25:0]  ss_mem_wdata, ss_mem_rdata;
`endif
    wire            ss_shift_48, ss_si_48, ss_so_48, ss_shift_48n, ss_si_48n, ss_so_48n, ss_shift_96, ss_si_96, ss_so_96;
    wire            ss_bk_req, ss_bk_we, ss_bk_ack;
    wire    [1:0]   ss_bk_chip;
    wire    [24:0]  ss_bk_addr;
    wire    [15:0]  ss_bk_wdata, ss_bk_rdata;
`ifndef NEOGEO_CD
    // ss_core's own side of the backup port, which cart_file takes while it decodes a stream
    wire            ssc_bk_req, ssc_bk_we, ssc_bk_ack;
    wire    [1:0]   ssc_bk_chip;
    wire    [24:0]  ssc_bk_addr;
    wire    [15:0]  ssc_bk_wdata;
`endif
`ifdef NEOGEO_CD
    // The engine's side of the compressor shim (rtl/cd/cd_ss_mlz.sv); ss_bk_* above are then the shim's, to the console
    wire    [31:0]  lz_addr, lz_wr_data, lz_rd_data, lz_size;
    wire            lz_rd, lz_wr, lz_start, lz_load;
    wire            lz_start_busy, lz_start_ok, lz_start_err, lz_load_busy, lz_load_ok, lz_load_err;
    wire            lz_bk_req, lz_bk_we, lz_bk_ack;
    wire    [1:0]   lz_bk_chip;
    wire    [24:0]  lz_bk_addr;
    wire    [15:0]  lz_bk_wdata;
`endif
`elsif NEOGEO_SS_PROBE
    // The save state probe answers with a dummy blob (rtl/test/ss_probe.sv), debug builds only
    wire            savestate_supported = 1;
    wire    [31:0]  savestate_addr, savestate_size, savestate_maxloadsize, ss_probe_rd_data;
    wire            savestate_start, savestate_start_ack, savestate_start_busy, savestate_start_ok;
    wire            savestate_start_err = 0;
    wire            savestate_load, savestate_load_ack, savestate_load_busy, savestate_load_ok, savestate_load_err;
`else
    wire            savestate_supported = 0;
    wire    [31:0]  savestate_addr = 0;
    wire    [31:0]  savestate_size = 0;
    wire    [31:0]  savestate_maxloadsize = 0;

    wire            savestate_start;
    wire            savestate_start_ack = 0;
    wire            savestate_start_busy = 0;
    wire            savestate_start_ok = 0;
    wire            savestate_start_err = 0;

    wire            savestate_load;
    wire            savestate_load_ack = 0;
    wire            savestate_load_busy = 0;
    wire            savestate_load_ok = 0;
    wire            savestate_load_err = 0;
`endif

    wire            osnotify_inmenu;

    wire            target_dataslot_ack;
    wire            target_dataslot_done;
    wire    [2:0]   target_dataslot_err;
    wire            rs_busy, rs_cmd, rs_write, rs_host_free;    // apf_loader: Reset Core writes the saves
`ifdef NEOGEO_CD
`define LOADER_ALLCOMPLETE dataslot_allcomplete
`define LOADER_ADDR bridge_addr
`define LOADER_WR bridge_wr
`define LOADER_WR_DATA bridge_wr_data
`else
    // cart_file reads a .neo or an .mlz picked in slot 0 (rtl/pocket/cart_file.sv): it owns the target read, the
    // loader's allcomplete is its ready, and the loader's bridge is the host's with the file's own words added
    wire            cart_ready, cart_busy, cart_read, cart_ld_wr, cart_loading;
    wire    [31:0]  cart_offset, cart_bridge, cart_length, cart_ld_addr, cart_wr_data;
    wire    [7:0]   cart_progress;
    // The ring of a compressed file, in CRAM0 through pocket_mem_mux's backup port, on CLK_96M
    wire            cart_own, cart_bk_req, cart_bk_we, cart_bk_ack, cart_ss_asking, cart_quiet;
    wire    [22:0]  cart_bk_addr;
    wire    [15:0]  cart_bk_wdata, cart_bk_rdata;
`define LOADER_ALLCOMPLETE cart_ready
`define LOADER_ADDR cart_ld_addr
`define LOADER_WR cart_ld_wr
`define LOADER_WR_DATA cart_wr_data
    assign          rs_host_free = ~target_dataslot_ack & ~cart_busy;
`endif
    wire    [15:0]  rs_slot;
    wire    [31:0]  rs_bridge, rs_length;
`ifdef NEOGEO_CD
    // cd_host owns the target commands (rtl/cd/cd_host.sv), the wait counter's slot write included
    wire            target_dataslot_read, target_dataslot_write, target_dataslot_getfile, target_dataslot_openfile;
    wire    [15:0]  target_dataslot_id;
    wire    [31:0]  target_dataslot_slotoffset, target_dataslot_bridgeaddr, target_dataslot_length;
    wire    [31:0]  target_buffer_param_struct, target_buffer_resp_struct;
`else
    wire    [31:0]  target_buffer_param_struct = 0;
    wire    [31:0]  target_buffer_resp_struct = 0;
`endif

`ifdef NEOGEO_WAIT_COUNTER
    wire            wait_save_now;
`endif

    wire    [9:0]   datatable_addr;
    wire            datatable_wren;
    wire    [31:0]  datatable_data;
    wire    [31:0]  datatable_q;

core_bridge_cmd icb (
    .clk                ( clk_74a ),
    .reset_n            ( reset_n ),

    .bridge_endian_little   ( bridge_endian_little ),
    .bridge_addr            ( bridge_addr ),
    .bridge_rd              ( bridge_rd ),
    .bridge_rd_data         ( cmd_bridge_rd_data ),
    .bridge_wr              ( bridge_wr ),
    .bridge_wr_data         ( bridge_wr_data ),

    .status_boot_done       ( status_boot_done ),
    .status_setup_done      ( status_setup_done ),
    .status_running         ( status_running ),

    .dataslot_requestread       ( dataslot_requestread ),
    .dataslot_requestread_id    ( dataslot_requestread_id ),
    .dataslot_requestread_ack   ( dataslot_requestread_ack ),
    .dataslot_requestread_ok    ( dataslot_requestread_ok ),

    .dataslot_requestwrite      ( dataslot_requestwrite ),
    .dataslot_requestwrite_id   ( dataslot_requestwrite_id ),
    .dataslot_requestwrite_size ( dataslot_requestwrite_size ),
    .dataslot_requestwrite_ack  ( dataslot_requestwrite_ack ),
    .dataslot_requestwrite_ok   ( dataslot_requestwrite_ok ),

    .dataslot_update            ( dataslot_update ),
    .dataslot_update_id         ( dataslot_update_id ),
    .dataslot_update_size       ( dataslot_update_size ),

    .dataslot_allcomplete   ( dataslot_allcomplete ),

    .rtc_epoch_seconds      ( rtc_epoch_seconds ),
    .rtc_date_bcd           ( rtc_date_bcd ),
    .rtc_time_bcd           ( rtc_time_bcd ),
    .rtc_valid              ( rtc_valid ),

    .savestate_supported    ( savestate_supported ),
    .savestate_addr         ( savestate_addr ),
    .savestate_size         ( savestate_size ),
    .savestate_maxloadsize  ( savestate_maxloadsize ),

    .savestate_start        ( savestate_start ),
    .savestate_start_ack    ( savestate_start_ack ),
    .savestate_start_busy   ( savestate_start_busy ),
    .savestate_start_ok     ( savestate_start_ok ),
    .savestate_start_err    ( savestate_start_err ),

    .savestate_load         ( savestate_load ),
    .savestate_load_ack     ( savestate_load_ack ),
    .savestate_load_busy    ( savestate_load_busy ),
    .savestate_load_ok      ( savestate_load_ok ),
    .savestate_load_err     ( savestate_load_err ),

    .osnotify_inmenu        ( osnotify_inmenu ),

`ifdef NEOGEO_CD
    .target_dataslot_read       ( target_dataslot_read ),
    .target_dataslot_write      ( target_dataslot_write | rs_write ),
    .target_dataslot_getfile    ( target_dataslot_getfile ),
    .target_dataslot_openfile   ( target_dataslot_openfile ),
`else
    .target_dataslot_read       ( cart_read ),
`ifdef NEOGEO_WAIT_COUNTER
    .target_dataslot_write      ( wait_save_now | rs_write ),
`else
    .target_dataslot_write      ( rs_write ),
`endif
    .target_dataslot_getfile    ( 1'b0 ),
    .target_dataslot_openfile   ( 1'b0 ),
`endif

    .target_dataslot_ack        ( target_dataslot_ack ),
    .target_dataslot_done       ( target_dataslot_done ),
    .target_dataslot_err        ( target_dataslot_err ),

`ifdef NEOGEO_CD
    .target_dataslot_id         ( rs_cmd ? rs_slot : target_dataslot_id ),
    .target_dataslot_slotoffset ( rs_cmd ? 32'd0 : target_dataslot_slotoffset ),
    .target_dataslot_bridgeaddr ( rs_cmd ? rs_bridge : target_dataslot_bridgeaddr ),
    .target_dataslot_length     ( rs_cmd ? rs_length : target_dataslot_length ),
`elsif NEOGEO_WAIT_COUNTER
    .target_dataslot_id         ( cart_busy ? 16'd0 : rs_cmd ? rs_slot : 16'h0103 ),
    .target_dataslot_slotoffset ( cart_busy ? cart_offset : 32'd0 ),
    .target_dataslot_bridgeaddr ( cart_busy ? cart_bridge : rs_cmd ? rs_bridge : 32'h8000_0000 ),
    .target_dataslot_length     ( cart_busy ? cart_length : rs_cmd ? rs_length : 32'd8192 ),    // wait_counter.sv, layout 3
`else
    .target_dataslot_id         ( cart_busy ? 16'd0 : rs_slot ),
    .target_dataslot_slotoffset ( cart_busy ? cart_offset : 32'd0 ),
    .target_dataslot_bridgeaddr ( cart_busy ? cart_bridge : rs_bridge ),
    .target_dataslot_length     ( cart_busy ? cart_length : rs_length ),
`endif

    .target_buffer_param_struct ( target_buffer_param_struct ),
    .target_buffer_resp_struct  ( target_buffer_resp_struct ),

    .datatable_addr         ( datatable_addr ),
    .datatable_wren         ( datatable_wren ),
    .datatable_data         ( datatable_data ),
    .datatable_q            ( datatable_q )
);

// Clocks

    wire            mvs;

pll_pocket pll (
    .refclk        ( clk_74a ),
    .rst           ( 1'b0 ),
    .mvs           ( mvs ),
    .CLK_96M       ( clk_96m ),
    .CLK_48M       ( clk_48m ),
    .CLK_PIX       ( clk_pix ),
    .CLK_PIX_90    ( clk_pix_90 ),
    .locked        ( pll_locked ),
    .reconfiguring ( pll_reconfiguring )
);

// The loader: slots, settings, saves, controls and RTC

    wire            ioctl_wr, ioctl_download, bk_req, bk_we, bk_ack, memcard_wr, apf_core_reset, width320, prom1_conflict;
    wire    [26:0]  ioctl_addr;
    wire    [15:0]  ioctl_dout, save_din, joystick_0, joystick_1;
    wire     [7:0]  screen_x, screen_y;
    wire    [7:0]   ioctl_idx;
    wire    [63:0]  status;
    wire    [31:0]  cfg, loader_rd_data;
    wire    [64:0]  rtc;
    wire    [23:0]  v2_offset, v2rom_mask;
    wire    [14:0]  sram_addr;
    wire    [11:0]  memcard_addr;
    wire    [2:0]   video_slot;
    wire    [15:0]  sram_buff_dout, card_buff_dout;
`ifdef NEOGEO_CD
    wire            cd_mount_req;
    wire    [31:0]  disc_size;
`ifdef NEOGEO_WAIT_COUNTER
    wire    [31:0]  disc_bin_size;
`endif
`endif

    wire            core_vblank;     // the console's, also the turbo's frame tick in apf_loader

`ifdef NEOGEO_CD
apf_loader #(.RESET_HOLD_CLKS(RESET_HOLD_CLKS), .CD_BUILD(1)) loader (
`else
apf_loader #(.RESET_HOLD_CLKS(RESET_HOLD_CLKS)) loader (
`endif
    .clk_74a(clk_74a), .CLK_96M(clk_96m),
    .bridge_addr(`LOADER_ADDR), .bridge_wr(`LOADER_WR), .bridge_wr_data(`LOADER_WR_DATA),
    .bridge_rd(bridge_rd), .bridge_rd_data(loader_rd_data),
    .reset_n(reset_n), .dataslot_allcomplete(`LOADER_ALLCOMPLETE), .reconfiguring(pll_reconfiguring),
    .dataslot_update(dataslot_update), .dataslot_update_id(dataslot_update_id), .dataslot_update_size(dataslot_update_size),
    .rtc_valid(rtc_valid), .rtc_date_bcd(rtc_date_bcd), .rtc_time_bcd(rtc_time_bcd),
    .datatable_addr(datatable_addr), .datatable_wren(datatable_wren), .datatable_data(datatable_data),
    .datatable_q(datatable_q),
    .cont1_key(cont1_key), .cont2_key(cont2_key), .vblank(core_vblank),
    .ioctl_download(ioctl_download), .ioctl_index(ioctl_idx), .ioctl_wr(ioctl_wr),
    .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout),
    .joystick_0(joystick_0), .joystick_1(joystick_1),
    .status(status), .cfg(cfg), .rtc(rtc), .v2_offset(v2_offset), .v2rom_mask(v2rom_mask),
    .width320(width320), .screen_x(screen_x), .screen_y(screen_y), .video_slot(video_slot), .mvs(mvs),
    .rs_busy(rs_busy), .rs_cmd(rs_cmd), .rs_write(rs_write), .rs_slot(rs_slot), .rs_bridge(rs_bridge), .rs_length(rs_length),
    .rs_host_free(rs_host_free), .rs_host_done(target_dataslot_done),
    .apf_core_reset(apf_core_reset), .prom1_conflict(prom1_conflict),
    .sram_addr(sram_addr), .bk_req(bk_req), .bk_we(bk_we), .bk_ack(bk_ack), .memcard_addr(memcard_addr), .memcard_wr(memcard_wr),
    .sd_buff_dout(save_din), .sram_buff_dout(sram_buff_dout), .card_buff_dout(card_buff_dout)
`ifdef NEOGEO_CD
    , .disc_size(disc_size), .cd_mount_req(cd_mount_req)
`ifdef NEOGEO_WAIT_COUNTER
    , .disc_bin_size(disc_bin_size)
`endif
`endif
);

`ifndef NEOGEO_CD
`ifndef NEOGEO_SS
    assign cart_ss_asking = 1'b0;               // no save states: nobody else uses the port
    assign cart_quiet     = 1'b1;
`endif
cart_file cart (
    .clk_74a(clk_74a), .CLK_96M(clk_96m), .dataslot_allcomplete(dataslot_allcomplete), .ready(cart_ready), .busy(cart_busy),
    .target_read(cart_read), .target_offset(cart_offset), .target_bridge(cart_bridge), .target_length(cart_length),
    .target_done(target_dataslot_done), .target_err(target_dataslot_err),
    .other_busy(rs_busy | target_dataslot_ack), .hold(rs_busy),
    .bridge_addr(bridge_addr), .bridge_wr(bridge_wr), .bridge_rd(bridge_rd), .bridge_wr_data(bridge_wr_data),
    .ld_addr(cart_ld_addr), .ld_wr(cart_ld_wr), .ld_wr_data(cart_wr_data),
    .ss_asking(cart_ss_asking), .quiet(cart_quiet), .bk_own(cart_own), .bk_req(cart_bk_req), .bk_we(cart_bk_we),
    .bk_addr(cart_bk_addr), .bk_wdata(cart_bk_wdata), .bk_ack(cart_bk_ack), .bk_rdata(cart_bk_rdata), .progress(cart_progress), .loading(cart_loading)
);
`endif

`ifdef NEOGEO_CD
// The target commands: the disc's data-slot reads for cd_mount and for cd_fetch (in the core), the wait counter's
// slot write. rst stays low: core_bridge_cmd.v has no reset, see cd_host.sv
    wire    [31:0]  cd_host_rd_data, fr_offset, bank_rd_q;
    wire            fr_req, fr_done, fr_err, mr_req, mr_done, path_wr;
    wire    [15:0]  fr_slot, mr_slot;
    wire    [31:0]  fr_bridge, fr_len;
    wire    [1:0]   mr_kind, mr_bank_slot;
    wire    [31:0]  mr_offset, mr_len, path_wdata, path_q, bank_rd_q_74;
    wire    [2:0]   mr_err;
    wire    [7:0]   path_addr;
    wire    [11:0]  bank_rd_addr, bank_rd_addr_74;
    wire            disc_present, disc_loading;
    wire    [6:0]   track_count, toc_rd_track;
    wire    [23:0]  disc_end, bin_sectors;
    wire            disc_cz;
    wire    [18:0]  disc_cz_ix;
// MLZ groups: cd_host's group port, cd_mlz's reads of the bank and writes to the ring, and the engine it lends to the
// save state shim
    wire    [23:0]  fr_lba;
    wire            zd_req, zd_first, zd_done, zd_more, zd_err, zb_sel, zw_req, zw_done;
    wire    [11:0]  zb_addr;
    wire    [18:0]  zw_word;
    wire    [15:0]  zw_data;
    wire            z_reset, z_dec, z_in_valid, z_in_end, z_out_ready, z_in_ready, z_out_valid, z_done;
    wire    [23:0]  z_length;
    wire    [7:0]   z_in_data, z_out_data;
`ifndef NEOGEO_SS
    assign z_reset = 1'b1;
    assign {z_dec, z_in_valid, z_in_end, z_out_ready} = 4'd0;
    assign z_length  = 24'd0;
    assign z_in_data = 8'd0;
`endif
    wire    [79:0]  toc_rd_entry;
    wire    [3:0]   disc_reason;
`ifdef NEOGEO_SS
// While the console is frozen for a save state its chains shift through fr_req, and cd_host, which runs on, would take
// every change for a request. So cd_host sees fr_req as it was before the freeze until a clock after the release; on
// that clock cd_resync has the core's fetch clients forget the bank and line fr_req up with fr_done (cd_fetch.sv)
    reg             fr_req_held = 0, ss_busy_d = 0;
    always @(posedge clk_48m) begin
        ss_busy_d <= ss_busy;
        if (!ss_busy && !ss_busy_d) fr_req_held <= fr_req;
    end
    wire            fr_req_host = ss_busy | ss_busy_d ? fr_req_held : fr_req;
    wire            cd_resync = ss_busy_d & ~ss_busy;
`else
    wire            fr_req_host = fr_req;
    wire            cd_resync = 1'b0;
`endif
`ifdef NEOGEO_WAIT_COUNTER
    wire            wait_save_done;
    wire    [2:0]   wait_save_err;
    wire    [383:0] dbg_open;
`endif
cd_host cd_host (
    .clk_74a(clk_74a), .CLK_48M(clk_48m), .rst(1'b0),
    .target_dataslot_read(target_dataslot_read), .target_dataslot_getfile(target_dataslot_getfile),
    .target_dataslot_openfile(target_dataslot_openfile), .target_dataslot_write(target_dataslot_write),
    .target_dataslot_ack(target_dataslot_ack), .target_dataslot_done(target_dataslot_done),
    .target_dataslot_err(target_dataslot_err),
    .target_dataslot_id(target_dataslot_id), .target_dataslot_slotoffset(target_dataslot_slotoffset),
    .target_dataslot_bridgeaddr(target_dataslot_bridgeaddr), .target_dataslot_length(target_dataslot_length),
    .target_buffer_param_struct(target_buffer_param_struct), .target_buffer_resp_struct(target_buffer_resp_struct),
    .bridge_addr(bridge_addr), .bridge_wr(bridge_wr), .bridge_wr_data(bridge_wr_data),
    .bridge_rd(bridge_rd), .bridge_rd_data(cd_host_rd_data),
    .mr_req(mr_req), .mr_kind(mr_kind), .mr_slot(mr_slot), .mr_offset(mr_offset), .mr_len(mr_len), .mr_bank_slot(mr_bank_slot),
    .mr_done(mr_done), .mr_err(mr_err), .rs_hold(rs_busy), .rs_free(rs_host_free), .cz(disc_cz), .cz_ix(disc_cz_ix),
    .fr_req(fr_req_host), .fr_slot(fr_slot), .fr_offset(fr_offset), .fr_bridge(fr_bridge), .fr_len(fr_len), .fr_done(fr_done), .fr_err(fr_err),
`ifdef NEOGEO_WAIT_COUNTER
    .ws_req(wait_save_now), .ws_done(wait_save_done), .ws_err(wait_save_err),
`endif
    .fr_lba(fr_lba), .zd_req(zd_req), .zd_first(zd_first), .zd_done(zd_done), .zd_more(zd_more), .zd_err(zd_err),
    .zb_sel(zb_sel), .zb_addr(zb_addr),
    .bank_rd_addr(bank_rd_addr), .bank_rd_q(bank_rd_q), .bank_rd_addr_74(bank_rd_addr_74), .bank_rd_q_74(bank_rd_q_74),
    .path_addr(path_addr), .path_wr(path_wr), .path_wdata(path_wdata), .path_q(path_q)
);

// The CD core's one LZMA engine: it decodes the MLZ groups, and is the save state's while the console is frozen
cd_mlz cd_mlz (
    .CLK_48M(clk_48m),
`ifdef NEOGEO_SS
    .ss_busy(ss_busy),
`else
    .ss_busy(1'b0),
`endif
    .zd_req(zd_req), .zd_first(zd_first), .zd_base(fr_bridge[19:1]), .zd_done(zd_done), .zd_more(zd_more), .zd_err(zd_err),
    .zb_sel(zb_sel), .zb_addr(zb_addr), .zb_q(bank_rd_q),
    .zw_req(zw_req), .zw_word(zw_word), .zw_data(zw_data), .zw_done(zw_done),
    .s_reset(z_reset), .s_dec(z_dec), .s_in_valid(z_in_valid), .s_in_end(z_in_end), .s_out_ready(z_out_ready),
    .s_length(z_length), .s_in_data(z_in_data), .s_in_ready(z_in_ready), .s_out_valid(z_out_valid), .s_done(z_done),
    .s_out_data(z_out_data)
);

cd_mount cdmount (
    .clk_74a(clk_74a), .rst(1'b0),
    .mount_req(cd_mount_req), .disc_size(disc_size), .disc_bin_size(32'd0),
    .mr_req(mr_req), .mr_kind(mr_kind), .mr_slot(mr_slot), .mr_offset(mr_offset), .mr_len(mr_len), .mr_bank_slot(mr_bank_slot),
    .mr_done(mr_done), .mr_err(mr_err),
    .path_addr(path_addr), .path_wr(path_wr), .path_wdata(path_wdata), .path_q(path_q),
    .bank_rd_addr_74(bank_rd_addr_74), .bank_rd_q_74(bank_rd_q_74),
    .disc_loading(disc_loading), .disc_present(disc_present), .track_count(track_count), .disc_end(disc_end),
    .bin_sectors(bin_sectors), .disc_cz(disc_cz), .disc_cz_ix(disc_cz_ix),
    .CLK_48M(clk_48m), .toc_rd_track(toc_rd_track), .toc_rd_entry(toc_rd_entry),
`ifdef NEOGEO_WAIT_COUNTER
    .dbg_open(dbg_open),
`endif
    .dbg_reason(disc_reason)
);

// The CD ring's write path: bridge writes to 0x7400_0000 up become SDRAM word writes, through the mux
    wire            rw_valid, rw_take;
    wire    [24:0]  rw_word;
    wire    [15:0]  rw_data;
cd_ring_wr cd_ring_wr (
    .clk_74a(clk_74a), .bridge_wr(bridge_wr), .bridge_addr(bridge_addr), .bridge_wr_data(bridge_wr_data),
    .CLK_96M(clk_96m), .rw_valid(rw_valid), .rw_word(rw_word), .rw_data(rw_data), .rw_take(rw_take),
`ifdef NEOGEO_SS
    .flush(ss_busy | ss_busy_d),
`else
    .flush(1'b0),
`endif
    .zw_req(zw_req), .zw_word(zw_word), .zw_data(zw_data), .zw_done(zw_done)
);
    wire    [31:0]  pocket_rd_data = bridge_addr[31:24] == 8'h71 ? cd_host_rd_data : loader_rd_data;
`else
    wire    [31:0]  pocket_rd_data = loader_rd_data;
`endif

`ifdef NEOGEO_SS_PROBE
ss_probe ss_probe (
    .clk_74a(clk_74a), .bridge_addr(bridge_addr), .bridge_rd(bridge_rd), .bridge_wr(bridge_wr),
    .bridge_wr_data(bridge_wr_data), .bridge_rd_data(ss_probe_rd_data),
    .savestate_addr(savestate_addr), .savestate_size(savestate_size), .savestate_maxloadsize(savestate_maxloadsize),
    .savestate_start(savestate_start), .savestate_start_ack(savestate_start_ack), .savestate_start_busy(savestate_start_busy),
    .savestate_start_ok(savestate_start_ok),
    .savestate_load(savestate_load), .savestate_load_ack(savestate_load_ack), .savestate_load_busy(savestate_load_busy),
    .savestate_load_ok(savestate_load_ok), .savestate_load_err(savestate_load_err)
);
`endif

`ifdef NEOGEO_SS
`ifdef NEOGEO_CD
// The CD's save state is compressed: the shim answers the Pocket and drives the engine, whose bridge clock is then clk_48m
cd_ss_mlz cd_ss_mlz (
    .clk_74a(clk_74a), .CLK_96M(clk_96m), .CLK_48M(clk_48m),
    .bridge_addr(bridge_addr), .bridge_wr_data(bridge_wr_data), .bridge_rd(bridge_rd), .bridge_wr(bridge_wr),
    .bridge_rd_data(ss_rd_data),
    .savestate_addr(savestate_addr), .savestate_size(savestate_size), .savestate_maxloadsize(savestate_maxloadsize),
    .savestate_start(savestate_start), .savestate_start_ack(savestate_start_ack), .savestate_start_busy(savestate_start_busy),
    .savestate_start_ok(savestate_start_ok), .savestate_start_err(savestate_start_err),
    .savestate_load(savestate_load), .savestate_load_ack(savestate_load_ack), .savestate_load_busy(savestate_load_busy),
    .savestate_load_ok(savestate_load_ok), .savestate_load_err(savestate_load_err),
    .e_addr(lz_addr), .e_wr_data(lz_wr_data), .e_rd(lz_rd), .e_wr(lz_wr), .e_rd_data(lz_rd_data), .e_size(lz_size),
    .e_start(lz_start), .e_load(lz_load), .e_start_busy(lz_start_busy), .e_start_ok(lz_start_ok), .e_start_err(lz_start_err),
    .e_load_busy(lz_load_busy), .e_load_ok(lz_load_ok), .e_load_err(lz_load_err), .e_frozen(ss_busy),
    .e_bk_req(lz_bk_req), .e_bk_we(lz_bk_we), .e_bk_chip(lz_bk_chip), .e_bk_addr(lz_bk_addr), .e_bk_wdata(lz_bk_wdata),
    .e_bk_ack(lz_bk_ack),
    .bk_req(ss_bk_req), .bk_we(ss_bk_we), .bk_chip(ss_bk_chip), .bk_addr(ss_bk_addr), .bk_wdata(ss_bk_wdata),
    .bk_rdata(ss_bk_rdata), .bk_ack(ss_bk_ack),
    .z_reset(z_reset), .z_dec(z_dec), .z_in_valid(z_in_valid), .z_in_end(z_in_end), .z_out_ready(z_out_ready),
    .z_length(z_length), .z_in_data(z_in_data), .z_in_ready(z_in_ready), .z_out_valid(z_out_valid), .z_done(z_done),
    .z_out_data(z_out_data)
);
ss_core ss_core (
    .clk_74a(clk_48m), .CLK_96M(clk_96m), .CLK_48M(clk_48m),
    .bridge_addr(lz_addr), .bridge_rd(lz_rd), .bridge_wr(lz_wr), .bridge_wr_data(lz_wr_data),
    .bridge_rd_data(lz_rd_data),
    .savestate_addr(), .savestate_size(lz_size), .savestate_maxloadsize(),
    .savestate_start(lz_start), .savestate_start_ack(), .savestate_start_busy(lz_start_busy),
    .savestate_start_ok(lz_start_ok), .savestate_start_err(lz_start_err),
    .savestate_load(lz_load), .savestate_load_ack(), .savestate_load_busy(lz_load_busy),
    .savestate_load_ok(lz_load_ok), .savestate_load_err(lz_load_err),
    .ss_quiet(save_quiet), .ss_freeze(ss_freeze), .ss_restore(ss_restore), .ss_mem_sel(ss_mem_sel),
    .ss_mem_addr(ss_mem_addr), .ss_mem_wdata(ss_mem_wdata), .ss_mem_we(ss_mem_we), .ss_mem_rd(ss_mem_rd),
    .ss_mem_rdata(ss_mem_rdata),
    .ss_shift_CLK_48M(ss_shift_48), .ss_si_CLK_48M(ss_si_48), .ss_so_CLK_48M(ss_so_48),
    .ss_shift_CLK_48M_neg(ss_shift_48n), .ss_si_CLK_48M_neg(ss_si_48n), .ss_so_CLK_48M_neg(ss_so_48n),
    .ss_shift_CLK_96M(ss_shift_96), .ss_si_CLK_96M(ss_si_96), .ss_so_CLK_96M(ss_so_96),
    .ss_bk_req(lz_bk_req), .ss_bk_we(lz_bk_we), .ss_bk_chip(lz_bk_chip), .ss_bk_addr(lz_bk_addr), .ss_bk_wdata(lz_bk_wdata),
    .ss_bk_rdata(ss_bk_rdata), .ss_bk_ack(lz_bk_ack),
`else
ss_core ss_core (
    .clk_74a(clk_74a), .CLK_96M(clk_96m), .CLK_48M(clk_48m),
    .bridge_addr(bridge_addr), .bridge_rd(bridge_rd), .bridge_wr(bridge_wr), .bridge_wr_data(bridge_wr_data),
    .bridge_rd_data(ss_rd_data),
    .savestate_addr(savestate_addr), .savestate_size(savestate_size), .savestate_maxloadsize(savestate_maxloadsize),
    .savestate_start(savestate_start), .savestate_start_ack(savestate_start_ack), .savestate_start_busy(savestate_start_busy),
    .savestate_start_ok(savestate_start_ok), .savestate_start_err(savestate_start_err),
    .savestate_load(savestate_load), .savestate_load_ack(savestate_load_ack), .savestate_load_busy(savestate_load_busy),
    .savestate_load_ok(savestate_load_ok), .savestate_load_err(savestate_load_err),
    .ss_quiet(save_quiet), .ss_freeze(ss_freeze), .ss_restore(ss_restore), .ss_mem_sel(ss_mem_sel),
    .ss_mem_addr(ss_mem_addr), .ss_mem_wdata(ss_mem_wdata), .ss_mem_we(ss_mem_we), .ss_mem_rd(ss_mem_rd),
    .ss_mem_rdata(ss_mem_rdata),
    .ss_shift_CLK_48M(ss_shift_48), .ss_si_CLK_48M(ss_si_48), .ss_so_CLK_48M(ss_so_48),
    .ss_shift_CLK_48M_neg(ss_shift_48n), .ss_si_CLK_48M_neg(ss_si_48n), .ss_so_CLK_48M_neg(ss_so_48n),
    .ss_shift_CLK_96M(ss_shift_96), .ss_si_CLK_96M(ss_si_96), .ss_so_CLK_96M(ss_so_96),
    .ss_bk_req(ssc_bk_req), .ss_bk_we(ssc_bk_we), .ss_bk_chip(ssc_bk_chip), .ss_bk_addr(ssc_bk_addr), .ss_bk_wdata(ssc_bk_wdata),
    .ss_bk_rdata(ss_bk_rdata), .ss_bk_ack(ssc_bk_ack),
`endif
    .ss_busy(ss_busy)
);
`ifndef NEOGEO_CD
assign ss_bk_req   = cart_own ? cart_bk_req : ssc_bk_req;
assign ss_bk_we    = cart_own ? cart_bk_we : ssc_bk_we;
assign ss_bk_chip  = cart_own ? 2'd0 : ssc_bk_chip;
assign ss_bk_addr  = cart_own ? {2'd0, cart_bk_addr} : ssc_bk_addr;
assign ss_bk_wdata = cart_own ? cart_bk_wdata : ssc_bk_wdata;
assign ssc_bk_ack  = ss_bk_ack & ~cart_own;
assign cart_bk_ack = ss_bk_ack;
assign cart_bk_rdata = ss_bk_rdata;
assign cart_ss_asking = ssc_bk_req;
assign cart_quiet  = save_quiet;
`endif
assign bridge_rd_data = bridge_addr[31:24] == 8'hF8 ? cmd_bridge_rd_data :
                        bridge_addr[31:28] == 4'h9  ? ss_rd_data :
                        pocket_rd_data;
`elsif NEOGEO_WAIT_COUNTER
    wire    [31:0]  wait_rd_data;
assign bridge_rd_data = bridge_addr[31:24] == 8'hF8 ? cmd_bridge_rd_data :
                        bridge_addr[31:28] == 4'h8  ? wait_rd_data :
`ifdef NEOGEO_SS_PROBE
                        bridge_addr[31:28] == 4'h9  ? ss_probe_rd_data :
`endif
                        pocket_rd_data;
`else
assign bridge_rd_data = bridge_addr[31:24] == 8'hF8 ? cmd_bridge_rd_data : pocket_rd_data;
`endif

// The core

    wire    [15:0]  snd_left, snd_right;
    wire            ce_pix, hs, vs, core_hblank, dl_overflow;
    wire    [7:0]   r, g, b;

`ifdef NEOGEO_WAIT_COUNTER
    wire    [4:0]   dbg_wait;
    wire   [25:0]   dbg_ovc;
    wire    [2:0]   dbg_voff;
    // A pixel on its way to the screen that is not black, one clk_48m each: ce_pix is one clock wide
    wire    [4:0]   dbg_vid = {ce_pix & ~core_hblank & ~core_vblank & |{r, g, b}, ~core_hblank & ~core_vblank, dbg_voff};
`ifdef NEOGEO_CD
    wire   [113:0]  dbg_cdd;
    wire    [53:0]  dbg_cd2;
    wire    [36:0]  dbg_sect;
    wire    [48:0]  dbg_dmab;
    wire    [17:0]  dbg_bus68;
    wire    [25:0]  dbg_dreq;
    wire   [319:0]  dbg_fetch;
    wire   [383:0]  dbg_dma;
    wire   [127:0]  dbg_ringc;
`endif
`ifndef NEOGEO_RD_WAIT
`define NEOGEO_RD_WAIT 8
`endif
`ifdef NEOGEO_CD
localparam WAIT_CD = 1'b1;
`else
localparam WAIT_CD = 1'b0;
`endif
wait_counter #(.RD_WAIT(`NEOGEO_RD_WAIT), .CD(WAIT_CD)) wait_ctr (
    .clk_48m(clk_48m), .nRESET(dbg_wait[0]), .nAS(dbg_wait[1]), .rom_zone(dbg_wait[2]), .at_req(dbg_wait[4:3]),
    .vblank(core_vblank), .c1_wait(cfg[30:28]), .ovc(dbg_ovc), .vid(dbg_vid),
    .clk_74a(clk_74a), .bridge_addr(bridge_addr), .bridge_rd(bridge_rd), .bridge_rd_data(wait_rd_data),
    .bridge_wr(bridge_wr), .bridge_wr_data(bridge_wr_data),
    .run(reset_n & `LOADER_ALLCOMPLETE
`ifndef NEOGEO_CD
         & ~rs_busy                     // cd_host orders the CD's writes; here the two share the command's port
`endif
    ), .save_now(wait_save_now),
`ifdef NEOGEO_CD
    .save_done(wait_save_done), .save_err(wait_save_err),
    .cdd(dbg_cdd), .disc_bin_size(disc_bin_size), .disc_reason(disc_reason), .open_log(dbg_open),
    .cd2(dbg_cd2), .fetch(dbg_fetch), .dma(dbg_dma), .sect(dbg_sect), .dmab(dbg_dmab), .bus68(dbg_bus68), .dreq(dbg_dreq), .rcnt(dbg_ringc)
`else
    .save_done(target_dataslot_done), .save_err(target_dataslot_err),
    .cdd(114'd0), .disc_bin_size(32'd0), .disc_reason(4'd0), .open_log(384'd0),
    .cd2(54'd0), .fetch(320'd0), .dma(384'd0), .sect(37'd0), .dmab(49'd0), .bus68(18'd0), .dreq(26'd0), .rcnt(128'd0)
`endif
);
`endif

`ifdef NEOGEO_SS
neogeo_pocket_ss neogeo (
    .save_quiet(save_quiet), .ss_freeze(ss_freeze), .ss_restore(ss_restore), .ss_mem_sel(ss_mem_sel),
    .ss_mem_addr(ss_mem_addr), .ss_mem_wdata(ss_mem_wdata), .ss_mem_we(ss_mem_we), .ss_mem_rd(ss_mem_rd),
    .ss_mem_rdata(ss_mem_rdata),
    .ss_shift_CLK_48M(ss_shift_48), .ss_si_CLK_48M(ss_si_48), .ss_so_CLK_48M(ss_so_48),
    .ss_shift_CLK_48M_neg(ss_shift_48n), .ss_si_CLK_48M_neg(ss_si_48n), .ss_so_CLK_48M_neg(ss_so_48n),
    .ss_shift_CLK_96M(ss_shift_96), .ss_si_CLK_96M(ss_si_96), .ss_so_CLK_96M(ss_so_96),
    .ss_bk_req(ss_bk_req), .ss_bk_we(ss_bk_we), .ss_bk_chip(ss_bk_chip), .ss_bk_addr(ss_bk_addr), .ss_bk_wdata(ss_bk_wdata),
    .ss_bk_rdata(ss_bk_rdata), .ss_bk_ack(ss_bk_ack),
`else
neogeo_pocket neogeo (
`ifdef NEOGEO_CD
    .ss_bk_req(1'b0), .ss_bk_we(1'b0), .ss_bk_chip(2'd0), .ss_bk_addr(25'd0), .ss_bk_wdata(16'd0), .ss_bk_rdata(), .ss_bk_ack(),
`else
    .ss_bk_req(cart_bk_req), .ss_bk_we(cart_bk_we), .ss_bk_chip(2'd0), .ss_bk_addr({2'd0, cart_bk_addr}),
    .ss_bk_wdata(cart_bk_wdata), .ss_bk_rdata(cart_bk_rdata), .ss_bk_ack(cart_bk_ack),
`endif
`endif
    .CLK_96M(clk_96m), .CLK_48M(clk_48m), .pll_locked(pll_locked), .RESET(~pll_locked),
    .ioctl_wr(ioctl_wr), .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout),
    .ioctl_download(ioctl_download), .ioctl_idx(ioctl_idx),
    .joystick_0(joystick_0), .joystick_1(joystick_1), .joystick_2(16'd0), .joystick_3(16'd0),
    .status_in(status), .cfg(cfg), .rtc(rtc), .v2_offset(v2_offset), .v2rom_mask(v2rom_mask),
    .sram_addr(sram_addr), .bk_req(bk_req), .bk_we(bk_we), .bk_ack(bk_ack), .memcard_addr(memcard_addr), .memcard_wr(memcard_wr),
    .sd_buff_dout(save_din), .sram_buff_dout(sram_buff_dout), .card_buff_dout(card_buff_dout),
    .snd_left(snd_left), .snd_right(snd_right),
    .ce_pix(ce_pix), .r(r), .g(g), .b(b), .hs(hs), .vs(vs), .hblank(core_hblank), .vblank(core_vblank),
    .dl_overflow(dl_overflow),
`ifdef NEOGEO_WAIT_COUNTER
    .dbg_wait(dbg_wait), .dbg_ovc(dbg_ovc), .dbg_voff(dbg_voff),
`ifdef NEOGEO_CD
    .dbg_cdd(dbg_cdd), .dbg_cd2(dbg_cd2), .dbg_fetch(dbg_fetch), .dbg_dma(dbg_dma), .dbg_ringc(dbg_ringc), .dbg_sect(dbg_sect), .dbg_dmab(dbg_dmab), .dbg_bus68(dbg_bus68), .dbg_dreq(dbg_dreq),
`endif
`endif
`ifdef NEOGEO_CD
    .cd_resync(cd_resync),
    .fr_req(fr_req), .fr_slot(fr_slot), .fr_offset(fr_offset), .fr_bridge(fr_bridge), .fr_len(fr_len), .fr_done(fr_done), .fr_err(fr_err),
    .fr_lba(fr_lba),
    .bank_rd_addr(bank_rd_addr), .bank_rd_q(bank_rd_q),
    .disc_present(disc_present), .disc_loading(disc_loading), .track_count(track_count), .disc_end(disc_end),
    .bin_sectors(bin_sectors), .disc_cz(disc_cz), .toc_rd_track(toc_rd_track), .toc_rd_entry(toc_rd_entry),
    .rw_valid(rw_valid), .rw_word(rw_word), .rw_data(rw_data), .rw_take(rw_take),
`endif
    .dram_dq(dram_dq), .dram_a(dram_a), .dram_dqm(dram_dqm), .dram_ba(dram_ba), .dram_we_n(dram_we_n),
    .dram_ras_n(dram_ras_n), .dram_cas_n(dram_cas_n), .dram_cke(dram_cke), .dram_clk(dram_clk),
    .cram0_a(cram0_a), .cram0_dq(cram0_dq), .cram0_wait(cram0_wait), .cram0_clk(cram0_clk),
    .cram0_adv_n(cram0_adv_n), .cram0_cre(cram0_cre), .cram0_ce0_n(cram0_ce0_n), .cram0_ce1_n(cram0_ce1_n),
    .cram0_oe_n(cram0_oe_n), .cram0_we_n(cram0_we_n), .cram0_ub_n(cram0_ub_n), .cram0_lb_n(cram0_lb_n),
    .cram1_a(cram1_a), .cram1_dq(cram1_dq), .cram1_wait(cram1_wait), .cram1_clk(cram1_clk),
    .cram1_adv_n(cram1_adv_n), .cram1_cre(cram1_cre), .cram1_ce0_n(cram1_ce0_n), .cram1_ce1_n(cram1_ce1_n),
    .cram1_oe_n(cram1_oe_n), .cram1_we_n(cram1_we_n), .cram1_ub_n(cram1_ub_n), .cram1_lb_n(cram1_lb_n),
    .sram_a(sram_a), .sram_dq(sram_dq), .sram_oe_n(sram_oe_n), .sram_we_n(sram_we_n),
    .sram_ub_n(sram_ub_n), .sram_lb_n(sram_lb_n)
);

// Video and audio

    wire            fifo_err;

`ifndef NEOGEO_CD
// While cart_file reads a game the console is in reset and the host shows nothing, so the picture is load_bar's, from the
// first region to the console's release. A file that is refused leaves the bar where it stopped. Each change of picture
// resets the FIFO of video_out, as its pixel enable jumps
    reg     [1:0]   bar_s = 0, bar_rst_s = 2'b11;
    reg             bar_on = 0;
    reg     [4:0]   bar_sw = 0;
    always @(posedge clk_48m) begin
        bar_s     <= {bar_s[0], cart_loading};
        bar_rst_s <= {bar_rst_s[0], apf_core_reset};
        if (bar_s[1]) bar_on <= 1;
        else if (!bar_rst_s[1]) bar_on <= 0;
        bar_sw <= {bar_sw[3:0], bar_on};
    end
    wire            bar_ce, bar_hs, bar_vs, bar_hbl, bar_vbl;
    wire    [7:0]   bar_r, bar_g, bar_b;
load_bar load_bar (
    .clk(clk_48m), .progress(cart_progress), .ce_pix(bar_ce), .r(bar_r), .g(bar_g), .b(bar_b),
    .hs(bar_hs), .vs(bar_vs), .hblank(bar_hbl), .vblank(bar_vbl)
);
`endif

video_out video (
    // Held through every relock: the FIFO seeds its pointers only after a reset
`ifndef NEOGEO_CD
    .rst(~pll_locked | pll_reconfiguring | (apf_core_reset & ~bar_on) | (|bar_sw & ~&bar_sw)),
    .CLK_48M(clk_48m),
`ifdef NEOGEO_SS
    .ce_pix(bar_on ? bar_ce : ce_pix & ~ss_busy),       // as the CD's below
`else
    .ce_pix(bar_on ? bar_ce : ce_pix),
`endif
    .r(bar_on ? bar_r : r), .g(bar_on ? bar_g : g), .b(bar_on ? bar_b : b), .hs(bar_on ? bar_hs : hs), .vs(bar_on ? bar_vs : vs),
    .hblank(bar_on ? bar_hbl : core_hblank), .vblank(bar_on ? bar_vbl : core_vblank),
    .width320(width320), .slot(video_slot), .pal(status[3] & ~bar_on), .x_off(screen_x), .y_off(screen_y),
`else
    .rst(~pll_locked | pll_reconfiguring | apf_core_reset),
`ifdef NEOGEO_SS
    // Frozen, the console's ce_pix may hold high: no pixels then; the FIFO reseeds itself after (fifo_err)
    .CLK_48M(clk_48m), .ce_pix(ce_pix & ~ss_busy), .r(r), .g(g), .b(b), .hs(hs), .vs(vs),
`else
    .CLK_48M(clk_48m), .ce_pix(ce_pix), .r(r), .g(g), .b(b), .hs(hs), .vs(vs),
`endif
    .hblank(core_hblank), .vblank(core_vblank),
    .width320(width320), .slot(video_slot), .pal(status[3]), .x_off(screen_x), .y_off(screen_y),
`endif
    .CLK_PIX(clk_pix), .CLK_PIX_90(clk_pix_90),
    .video_rgb(video_rgb), .video_rgb_clock(video_rgb_clock), .video_rgb_clock_90(video_rgb_clock_90),
    .video_de(video_de), .video_hs(video_hs), .video_vs(video_vs), .video_skip(video_skip),
    .fifo_err(fifo_err)
);

audio_i2s audio (
    .clk_74a(clk_74a), .clk_48m(clk_48m), .rst(1'b0), .l(snd_left), .r(snd_right),
    .audio_mclk(audio_mclk), .audio_lrck(audio_lrck), .audio_dac(audio_dac)
);

endmodule
`default_nettype wire
