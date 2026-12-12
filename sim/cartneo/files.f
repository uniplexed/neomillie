# The cartridge .neo reader: cart_file with the real apf_loader, core_bridge_cmd.v and the host of sim/cd,
# which serves the target commands through the bridge. No memory: the bench records the loader's ioctl stream.
+incdir+rtl/pocket
sim/apf/bridge_bfm.sv
sim/cd/host_bfm.sv
upstream/core-template/src/fpga/apf/common.v
upstream/core-template/src/fpga/apf/mf_datatable.v
upstream/core-template/src/fpga/core/core_bridge_cmd.v
sim/models/altera_stubs.sv
rtl/pocket/apf_loader.sv
rtl/pocket/cart_file.sv
rtl/millielz/millielz.sv
rtl/millielz/millielz_apf.sv
