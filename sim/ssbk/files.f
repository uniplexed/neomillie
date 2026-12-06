# sim/ssbk: the save state engine alone, two of them with a toy design each (three short chains, three RAMs on the save
# bus) and CRAM0's controller with a PSRAM model behind it for the MVS backup RAM; see tb_ssbk.sv
-Wno-MULTIDRIVEN
rtl/ss/ss_engine.sv
rtl/pocket/cram_ctrl.sv
sim/models/psram_model.sv
