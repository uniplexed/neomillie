# One game loaded three ways (Darksoft slots, .neo, .mlz), each into the real memory mux and the chip models: cart_file,
# millielz_apf, apf_loader and pocket_mem_mux wired as core_top.v and neogeo_pocket.sv wire them for the cartridge.
+incdir+rtl/pocket
sim/apf/bridge_bfm.sv
sim/cd/host_bfm.sv
upstream/core-template/src/fpga/apf/common.v
upstream/core-template/src/fpga/apf/mf_datatable.v
upstream/core-template/src/fpga/core/core_bridge_cmd.v
sim/models/altera_stubs.sv
sim/models/sdram_model.sv
sim/models/psram_model.sv
sim/models/sram_model.sv
rtl/pocket/sdram_ctrl.sv
rtl/pocket/cram_ctrl.sv
rtl/pocket/pocket_mem_mux.sv
rtl/pocket/sram_port.sv
rtl/pocket/apf_loader.sv
rtl/pocket/cart_file.sv
rtl/millielz/millielz.sv
rtl/millielz/millielz_apf.sv
