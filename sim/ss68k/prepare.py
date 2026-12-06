# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Fills the run directory of sim/ss68k: the source fx68k reads its microcode by name."""
import pathlib
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
for name in ("microrom.mem", "nanorom.mem"):
    shutil.copy(ROOT / "upstream/NeoGeo_MiSTer/rtl/cpu/FX68K" / name, pathlib.Path(sys.argv[1]) / name)
