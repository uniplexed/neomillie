# sim/ssbulk: the save state engine's SDRAM and SRAM accesses on the netlist of the CD mux and SRAM port. The netlist
# first (build/ is not in git):
#   sh sim/ssbulk/gen.sh
+incdir+build/ss_test
+incdir+rtl/pocket
build/ss_test/kbulk_ss.v
sim/models/altera_stubs.sv
sim/models/sdram_model.sv
sim/models/sram_model.sv
rtl/pocket/sdram_ctrl.sv
rtl/pocket/cram_ctrl.sv
