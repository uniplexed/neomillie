# millielz_apf with the real engine, a host that writes bridge words at the Pocket's pace, and a slow memory.
# Run twice: as is (2 MB ring, 512 KB pieces), and SIM_TAG=_tiny SIM_DEFINES="-GPIECE_LW=12 -GRING_LW=14" for a ring that wraps often.
rtl/millielz/millielz.sv
rtl/millielz/millielz_apf.sv
