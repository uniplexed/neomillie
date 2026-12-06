// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// Lockstep of the save state netlist against its source, on the whole core. sim/top's bench runs unchanged; bound into
// its neogeo_pocket, neogeo_pocket_shadow runs neogeo_pocket_ss (tools/ss_gen.py) on the same inputs with its own chips,
// and every output and memory pin of the two is compared on both edges of CLK_96M (neogeo_pocket_shadow_pins.svh).
// With the save state inputs idle, the netlist must be the source, clock for clock.
//
// +ssmutate holds ss_freeze for one CLK_48M clock in the middle of the run: the comparison must fail.
`timescale 1ns/1ps
module tb_sslock;
    tb_top top();
endmodule

bind neogeo_pocket neogeo_pocket_shadow shadow(.*);
