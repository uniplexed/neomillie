// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// Which of the drive's two sector sources serves a request, at CLK_48M: cd_fetch (sel 0) or cd_ring (sel 1, CD Turbo).
// A plain disc keeps the pick of the last reset for every request, as before this module: the ring with Turbo, else
// cd_fetch. An .mlcd, with Turbo or without, sends data requests to the ring, the only reader of its groups of 16
// sectors, and audio requests to cd_fetch, which decodes the compressed blocks (cd_host.sv). The Neo Geo CD's drive never reads
// data while it plays audio, so the pick changes at a track change, between requests.
//
// A change: the request waits while neither source sees the disc (each drops its cache and starts no read; one that has
// a read in flight sees it through) and the host has had no read outstanding for QUIET clocks, longer than a source
// takes from deciding a read to its toggle. Then sel flips and the request goes to the new source. At most one source
// has a host read outstanding at any time, so neogeo_pocket.sv's sum of the two toggles stays sound.
//
// The request toggles: each source sees the drive's request only while it is the one picked, as {its req_done, pend}.
module cd_pick #(
    parameter int QUIET = 8
) (
    input      CLK_48M,
    input      load,            // the reset's pick (neogeo_pocket.sv): sel takes load_sel, the Turbo setting
    input      load_sel,
    input      turbo,           // Turbo as picked
    input      cz,              // the disc is an .mlcd
    input      disc_present,
    input      req_valid,       // cdd_drive's toggle; req_audio is held from it to req_done
    input      req_audio,
    input      f_req_done,
    input      r_req_done,
    input      fr_quiet,        // fr_done == fr_req: no host read outstanding
    output reg sel = 0,
    output     f_req_valid,
    output     r_req_valid,
    output     f_disc,
    output     r_disc
);

wire pend = req_valid ^ f_req_done ^ r_req_done;
wire want = cz ? ~req_audio : turbo;
wire sw   = pend && want != sel;

reg [$clog2(QUIET + 1)-1:0] q = 0;

always @(posedge CLK_48M) begin
    q <= sw && fr_quiet && q != QUIET[$bits(q)-1:0] ? q + 1'd1 : sw && fr_quiet ? q : 0;
    if (load) sel <= load_sel;
    else if (sw && fr_quiet && q == QUIET[$bits(q)-1:0]) sel <= want;
end

assign f_req_valid = f_req_done ^ (pend & ~sw & ~sel);
assign r_req_valid = r_req_done ^ (pend & ~sw & sel);
assign f_disc      = disc_present & ~sw & ~sel;
assign r_disc      = disc_present & ~sw & sel;

endmodule
