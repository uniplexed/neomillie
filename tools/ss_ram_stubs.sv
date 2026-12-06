// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// Ports of upstream's dpram and spram (rtl/mem/dpram.v) for tools/ss_gen.py, which keeps them as instances (--bb). The
// widths are fixed at 32 bits on purpose: slang gives every instance of a blackbox the port widths of the first one it
// meets, which cut the LO ROM's address and the VRAM's. Wide enough for all, a connection is only padded with zeros, which
// Quartus drops against the real module.
module dpram #(parameter ADDRWIDTH = 8, DATAWIDTH = 8, NUMWORDS = 1 << ADDRWIDTH, MEM_INIT_FILE = "") (
    input clock_a, input [31:0] address_a, input [31:0] data_a, input wren_a, output [31:0] q_a,
    input clock_b, input [31:0] address_b, input [31:0] data_b, input wren_b, output [31:0] q_b);
endmodule

module spram #(parameter ADDRWIDTH = 8, DATAWIDTH = 8, NUMWORDS = 1 << ADDRWIDTH) (
    input clock, input [31:0] address, input [31:0] data, input wren, output [31:0] q);
endmodule
