# Save states (the released cores). ss_freeze and ss_restore are CLK_96M flops that change only on CLK_48M edges
# (rtl/ss/ss_engine.sv).
set ss_ctl [get_registers {*ss_engine:engine|ss_busy* *ss_engine:engine|ss_freeze* *ss_engine:engine|ss_restore*}]
set ss_clk48 [get_clocks {*cyclonev_pll|counter[1].output_counter|divclk}]

# The freeze forces the memory controllers' requests and the SRAM port's strobes and output enables idle
# (tools/ss_gen.py --quiet). It rises only at a quiet clock, where every request is idle already, and falls with the
# saved quiet state back in place: the forced values equal the real ones at both edges, so its way to the controllers
# and the pins carries no transfer.
set_false_path -from $ss_ctl -to [get_ports {sram_* cram0_* cram1_* dram_*}]
set_false_path -from $ss_ctl -to [get_registers {*sdram_ctrl:* *cram_ctrl:*}]

# To CLK_48M flops: from one CLK_48M edge to the next, two periods of CLK_96M, not the one of the edge in between,
# which never changes them
set_multicycle_path -setup -start 2 -from $ss_ctl -to $ss_clk48
set_multicycle_path -hold  -start 1 -from $ss_ctl -to $ss_clk48

# ss_shift_CLK_48M is registered on CLK_48M edges too and enables only the CLK_48M chain: the same two periods
set ss_sh48 [get_registers {*ss_engine:engine|ss_shift_CLK_48M *ss_engine:engine|ss_shift_CLK_48M~*}]
set_multicycle_path -setup -start 2 -from $ss_sh48 -to $ss_clk48
set_multicycle_path -hold  -start 1 -from $ss_sh48 -to $ss_clk48
