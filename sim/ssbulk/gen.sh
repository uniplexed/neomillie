#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# The netlist for sim/ssbulk, from the repo root. The --free and --quiet of SDRAM_MUX and SRAM_PORT are the CD core's.
# $1: the wrapper (default sim/ssbulk/kbulk.sv); $2: extra ss_gen options.
set -e
export PATH="$PWD/tools/oss-cad-suite/bin:$PWD/tools/oss-cad-suite/lib:$PATH"
python tools/ss_gen.py --top kbulk -I rtl/pocket --bus-clock CLK_48M $2 \
  sim/models/altera_stubs.sv "${1:-sim/ssbulk/kbulk.sv}" rtl/pocket/pocket_mem_mux.sv rtl/pocket/sdram_ctrl.sv \
  rtl/pocket/cram_ctrl.sv rtl/pocket/sram_port.sv --bb sdram_ctrl --bb cram_ctrl \
  --free 'SDRAM_MUX\.rfsh_since' --free 'SDRAM_MUX\.sd_refresh' \
  --free 'SDRAM_MUX\.ss_|SRAM_PORT\.(state|cnt|a_r|dq_o|dq_oe|rdata|sram_|ss_)|fx_rdata|^(ss_fx_|sram_)' \
  --quiet SDRAM_MUX.sd_rd=0 --quiet SDRAM_MUX.sd_wr=0 --quiet SDRAM_MUX.c0_req=0 --quiet SDRAM_MUX.c1_req=0 \
  --quiet SRAM_PORT.go=0 --out build/ss_test/kbulk_ss.v
