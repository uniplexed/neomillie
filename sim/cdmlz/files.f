# sim/cdmlz: cd_host, cd_mlz, cd_pick, cd_fetch and cd_ring on a compressed disc (.mlcd); see tb_cd_mlz.sv
+define+NEOGEO_WAIT_COUNTER=1
-Wno-PROCASSWIRE
+incdir+rtl/cd
sim/apf/bridge_bfm.sv
sim/cd/host_bfm.sv
upstream/core-template/src/fpga/apf/common.v
upstream/core-template/src/fpga/apf/mf_datatable.v
upstream/core-template/src/fpga/core/core_bridge_cmd.v
sim/models/altera_stubs.sv
rtl/millielz/millielz_audio.sv
rtl/cd/cd_host.sv
rtl/millielz/millielz.sv
rtl/cd/cd_mlz.sv
rtl/cd/cd_fetch.sv
rtl/cd/cd_ring_wr.sv
rtl/cd/cd_ring.sv
rtl/cd/cd_pick.sv
