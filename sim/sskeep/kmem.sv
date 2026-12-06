// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// A memory kept as a RAM by tools/ss_gen.py --keep-mem, for sim/sskeep: its contents leave and come back through the
// save bus, and its read register is rebuilt on the restore clock.
module kmem(input clk, input [10:0] ra, input [10:0] wa, input [23:0] wd, input we, output reg [23:0] q = 0, output reg tog = 0);
    (* ramstyle = "M10K, no_rw_check" *) reg [23:0] cache [0:2047];
    reg [9:0] since = 0;
    reg [3:0] tiny [0:3];
    always @(posedge clk) begin
        q <= cache[ra];
        if (we) cache[wa] <= wd;
        if (we) tiny[wa[1:0]] <= wd[3:0];
        since <= since + 1'd1;
        if (since == 10'd700) begin tog <= ~tog ^ tiny[ra[1:0]][0]; since <= 0; end
    end
endmodule
