#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Generates the CD core's save state netlist into build/ss/vcd (tools/ss_gen.py). Run from the repository root; add --check to prove the netlist (hours).
# Needs the upstream submodule, tools/oss-cad-suite and build/ss/T80pa_vqm.v
# (docs/2026-11-17-save-states-assessment.md, section 12).
set -e
mkdir -p build/ss/vcd
export PATH="$PWD/tools/oss-cad-suite/bin:$PWD/tools/oss-cad-suite/lib:$PATH"
U=upstream/NeoGeo_MiSTer/rtl
python tools/ss_gen.py --top neogeo_pocket --work neogeo_pocket_cd --order-like tools/ss_order/cd_0.6.2.map "$@" \
    --fix "cd.sv:wire HOCK, CDCK, CDD_nIRQ;:reg HOCK; wire CDCK, CDD_nIRQ;" --fix "cd.sv:assign M68K_DATA = (SYSTEM_CDx:wire [15:0] CD_DATA_NZ = (SYSTEM_CDx" --fix "cd.sv:16'bzzzzzzzz_zzzzzzzz;:16'h0000;
	wire CD_DATA_EN = (SYSTEM_CDx & ~nAS & M68K_RW & IACK) | (READING & ({M68K_ADDR[11:1], 1'b0} == 12'h004 | {M68K_ADDR[11:1], 1'b0} == 12'h11C | {M68K_ADDR[11:1], 1'b0} == 12'h160 | {M68K_ADDR[11:1], 1'b0} == 12'h166 | {M68K_ADDR[11:1], 1'b0} == 12'h188 | {M68K_ADDR[11:1], 1'b0} == 12'h18A)) | LC8951_RD;
	assign M68K_DATA = CD_DATA_EN ? CD_DATA_NZ : 16'bz;" --fix 'cd_mount.sv:`include "cd_defs.svh":' --fix "neogeo_pocket.sv:] CD_REGION;
always @(status:] CD_REGION_unused;
reg [1:0] CD_REGION;
always @(status" \
    --fix "neo_sma_pocket.sv:rst <= 0;:rst = 0;" --fix "neogeo_pocket.sv:cd_en      = cfg[31];:cd_en      = 1'b1;" \
  --fix "fx68k.sv:regs68L[i] <= '0;:regs68L[i] = '0;" --fix "fx68k.sv:regs68H[i] <= '0;:regs68H[i] = '0;" \
  --data $U/cpu/FX68K/microrom.mem --data $U/cpu/FX68K/nanorom.mem \
  -D NEOGEO_READY_COMB=1 -D NEOGEO_CD=1 -I rtl/pocket -I rtl/cd --ram dpram --bus-clock CLK_48M \
  tools/ss_ram_stubs.sv rtl/cd/cdd_drive.sv rtl/millielz/millielz_audio.sv rtl/cd/cd_host.sv rtl/cd/cd_mount.sv rtl/cd/cd_fetch.sv rtl/cd/cd_ring.sv rtl/cd/cd_ring_wr.sv rtl/cd/cd_pick.sv rtl/cd/cd.sv rtl/cd/lc8951.v $U/cd/drive.v $U/cd/cdda.v sim/models/altera_stubs.sv build/ss/T80pa_vqm.v rtl/top/neogeo_pocket.sv \
  rtl/pocket/pocket_mem_mux.sv rtl/pocket/sdram_ctrl.sv rtl/pocket/cram_ctrl.sv rtl/pocket/sram_port.sv \
  rtl/pocket/bios_model.sv rtl/pocket/pll_mvs_cfg.sv $U/jt12/hdl/jt10.v $U/jt12/hdl/jt12_rst.v rtl/jt12/jt12_mmr.v \
  rtl/jt12/jt12_top.v $U/jt12/hdl/jt12_acc.v $U/jt12/hdl/jt12_single_acc.v rtl/jt12/jt12_eg.v \
  $U/jt12/hdl/jt12_eg_cnt.v $U/jt12/hdl/jt12_eg_comb.v $U/jt12/hdl/jt12_eg_step.v $U/jt12/hdl/jt12_eg_pure.v \
  $U/jt12/hdl/jt12_eg_final.v $U/jt12/hdl/jt12_eg_ctrl.v $U/jt12/hdl/jt12_exprom.v rtl/jt12/jt12_kon.v \
  $U/jt12/hdl/jt12_lfo.v rtl/jt12/jt12_div.v $U/jt12/hdl/jt12_mod.v $U/jt12/hdl/jt12_op.v \
  $U/jt12/hdl/jt12_csr.v $U/jt12/hdl/jt12_pg.v $U/jt12/hdl/jt12_pg_inc.v $U/jt12/hdl/jt12_pg_dt.v \
  $U/jt12/hdl/jt12_pg_sum.v $U/jt12/hdl/jt12_pg_comb.v $U/jt12/hdl/jt12_pm.v $U/jt12/hdl/jt12_logsin.v \
  rtl/jt12/jt12_reg.v $U/jt12/hdl/jt12_reg_ch.v $U/jt12/hdl/jt12_sh.v $U/jt12/hdl/jt12_sh_rst.v \
  $U/jt12/hdl/jt12_sh24.v $U/jt12/hdl/jt12_sumch.v rtl/jt12/jt12_timers.v $U/jt12/hdl/jt12_pcm.v \
  $U/jt12/hdl/mixer/jt12_genmix.v $U/jt12/hdl/mixer/jt12_decim.v $U/jt12/hdl/mixer/jt12_interpol.v \
  $U/jt12/hdl/mixer/jt12_comb.v $U/jt12/hdl/mixer/jt12_fm_uprate.v $U/jt12/hdl/jt12_dout.v \
  $U/jt12/hdl/adpcm/jt10_adpcm.v $U/jt12/hdl/adpcm/jt10_adpcm_acc.v $U/jt12/hdl/adpcm/jt10_adpcma_lut.v \
  $U/jt12/hdl/adpcm/jt10_adpcmb.v $U/jt12/hdl/adpcm/jt10_adpcmb_cnt.v $U/jt12/hdl/adpcm/jt10_adpcmb_gain.v \
  $U/jt12/hdl/adpcm/jt10_adpcm_cnt.v $U/jt12/hdl/adpcm/jt10_adpcm_dbrom.v $U/jt12/hdl/adpcm/jt10_adpcm_drvA.v \
  rtl/jt12/jt10_adpcm_drvB.v $U/jt12/hdl/adpcm/jt10_adpcm_gain.v $U/jt12/hdl/adpcm/jt10_cen_burst.v \
  $U/jt12/hdl/adpcm/jt10_adpcm_div.v $U/jt12/hdl/adpcm/jt10_adpcmb_interpol.v $U/jt12/hdl/jt10_acc.v \
  $U/jt49/hdl/jt49.v $U/jt49/hdl/jt49_bus.v $U/jt49/hdl/jt49_div.v $U/jt49/hdl/jt49_cen.v $U/jt49/hdl/jt49_eg.v \
  $U/jt49/hdl/jt49_exp.v $U/jt49/hdl/jt49_noise.v $U/video/zmc2_dot.v $U/video/videosync.v $U/video/slow_cycle.v \
  $U/video/neo_b1.v $U/video/neo_273.v $U/video/lspc2_clk.v $U/video/lspc2_a2.v $U/video/lspc_timer.v \
  $U/video/lspc_regs.v $U/video/linebuffer.v $U/video/irq.v $U/video/hshrink.v $U/video/fast_cycle.v \
  $U/video/autoanim.v $U/video/neo_cmc.v $U/io/pcm.v $U/io/clocks.v $U/io/watchdog.v $U/io/neo_f0.v $U/io/zmc.v \
  $U/io/z80ctrl.v $U/io/neo_d0.v $U/io/resetp.v $U/io/syslatch.v $U/io/neo_e0.v $U/io/neo_c1.v $U/io/c1_wait.v \
  $U/io/c1_regs.v $U/io/c1_inputs.v $U/io/neo_g0.v $U/io/upd4990.v $U/io/com.v $U/io/neo_pvc.v \
  rtl/pocket/neo_sma_pocket.sv $U/io/register.v $U/cells/lt4.v $U/cells/fds16bit.v $U/cells/fds.v $U/cells/fdm.v \
  $U/cells/C43.v $U/cells/bd3.v $U/mem/memcard.v $U/cpu/FX68K/fx68k.sv $U/cpu/FX68K/fx68kAlu.sv \
  $U/cpu/FX68K/uaddrPla.sv $U/cpu/cpu_z80.v $U/cpu/cpu_68k.v upstream/NeoGeo_MiSTer/sys/video_cleaner.sv \
  --bb dpram --bb spram --bb sdram_ctrl --bb cram_ctrl --bb pll_mvs_cfg --keep-mem '*SDRAM_MUX.m1c' --keep-mem '*SDRAM_MUX.fixc' --keep-mem '*cdsystem.CDDA.BUFFER' --free 'SDRAM_MUX\.rfsh_since' --free 'SDRAM_MUX\.sd_refresh' --quiet SDRAM_MUX.sd_rd=0 --quiet SDRAM_MUX.sd_wr=0 --quiet SDRAM_MUX.c0_req=0 --quiet SDRAM_MUX.c1_req=0 --quiet SRAM_PORT.go=0 --free 'SDRAM_MUX\.ss_|SRAM_PORT\.(state|cnt|a_r|dq_o|dq_oe|rdata|sram_|ss_)|fx_rdata|^(ss_fx_|sram_)' --fix "cpu_z80.v:.DO(SDD_OUT):.DO(SDD_OUT), .OUT0(1'b0), .R800_mode(1'b0), .DIRSet(1'b0), .DIR(212'd0)" --rom LO --out build/ss/vcd/neogeo_pocket_ss.v
python tools/ss_shim.py shadow build/ss_work/neogeo_pocket_cd neogeo_pocket CLK_48M build/ss/vcd/neogeo_pocket_shadow.sv
python tools/ss_shim.py fit build/ss_work/neogeo_pocket_cd neogeo_pocket CLK_48M build/ss/vcd/neogeo_pocket_shim.sv
