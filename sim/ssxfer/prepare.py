# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Fills the run directory of sim/ssxfer as sim/top's, the same bench runs there, and copies the netlist's map, whose
RAM lines the bench reads."""
import pathlib
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
shutil.copy(ROOT / "build/ss/v3/neogeo_pocket_ss.map", sys.argv[1])
sys.exit(subprocess.run([sys.executable, str(ROOT / "sim/top/prepare.py"), sys.argv[1]]).returncode)
