// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// Behaviour of the two Cyclone V cells of a Quartus VQM netlist, for tools/ss_gen.py to read a design Yosys cannot
// (the T80 is VHDL): Quartus synthesises it, writes the VQM, and Yosys reads the VQM with these. Written from the
// functions and the table of Quartus's simulation models (cyclonev_atoms.v, altera_primitives.v), without their timing
// and X handling.

module cyclonev_lcell_comb #(
    parameter lut_mask = 64'hFFFFFFFFFFFFFFFF,     // a VQM gives it as a string of 16 hex digits
    parameter shared_arith = "off",
    parameter extended_lut = "off",
    parameter dont_touch = "off",
    parameter lpm_type = "cyclonev_lcell_comb"
) (
    input  wire dataa = 1'b1, datab = 1'b1, datac = 1'b1, datad = 1'b1, datae = 1'b1, dataf = 1'b1, datag = 1'b1,
    input  wire cin = 1'b0, sharein = 1'b0,
    output wire combout, sumout, cout, shareout
);
    // A VQM's mask is a string of 16 hex digits. Verilator keeps it whole (128 bits) and it is parsed here; a typed
    // [63:0] parameter would keep the last 8 characters as ASCII. tools/ss_gen.py turns the strings into numbers for
    // slang, which sizes a defparam string to the default's 64 bits.
    function automatic logic [63:0] from_hex(input logic [127:0] s);
        logic [7:0] c;
        for (int i = 0; i < 16; i++) begin
            c = s[8 * i +: 8];
            from_hex[4 * i +: 4] = 4'(c <= "9" ? c - "0" : (c | 8'h20) - "a" + 10);
        end
    endfunction
    localparam logic [127:0] RAW = lut_mask;
    localparam logic [63:0] MASK = $bits(lut_mask) == 128 ? from_hex(RAW) : RAW[63:0];
    function automatic logic lut4(input logic [15:0] m, input logic a, b, c, d);
        return m[{d, c, b, a}];
    endfunction
    wire ext = extended_lut == "on";
    wire f2_in3 = ext ? datag : datac;
    wire f0 = lut4(MASK[15:0], dataa, datab, datac, datad);
    wire f1 = lut4(MASK[31:16], dataa, datab, f2_in3, datad);
    wire f2 = lut4(MASK[47:32], dataa, datab, datac, datad);
    wire f3 = lut4(MASK[63:48], dataa, datab, f2_in3, datad);
    wire g0 = datae ? f1 : f0, g1 = datae ? f3 : f2;
    assign combout = ext ? (dataf ? g1 : g0) : MASK[{dataf, datae, datad, datac, datab, dataa}];
    wire add2 = shared_arith == "on" ? sharein : !lut4(MASK[47:32], dataa, datab, datac, dataf);
    assign sumout = cin ^ f0 ^ add2;
    assign cout = (cin & f0) | (cin & add2) | (f0 & add2);
    assign shareout = f2;
endmodule

module dffeas #(
    parameter power_up = "DONT_CARE",
    parameter is_wysiwyg = "false",
    parameter dont_touch = "false",
    parameter x_on_violation = "on",
    parameter sclr_over_ena = "false",
    parameter lpm_type = "dffeas"
) (
    input  wire d, clk,
    input  wire ena = 1'b1, clrn = 1'b1, prn = 1'b1, aload = 1'b0, asdata = 1'b0, sclr = 1'b0, sload = 1'b0,
    input  wire devclrn = 1'b1, devpor = 1'b1,
    output reg  q = power_up == "high"
);
    // Priority as PRIM_GDFF_LOW: clear, then on the clock with ena: sclr, sload, d. The preset (prn) and the
    // asynchronous load (aload) are not modelled: tools/ss_gen.py refuses a VQM that connects either.
    always @(posedge clk or negedge clrn)
        if (!clrn)
            q <= 1'b0;
        else if (sclr_over_ena == "true" ? sclr : ena && sclr)
            q <= 1'b0;
        else if (ena)
            q <= sload ? asdata : d;
endmodule
