// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Round trip through ss_lzc and ss_lzd with random back-pressure; prints the packed size. +data=FILE packs that
// file (up to MAX bytes) instead of the built-in mix of zeros, repeats and noise.

`timescale 1ns/1ps

module tb_sslz;
	localparam int MAX = 1 << 21;

	bit clk = 0;
	always #5 clk = ~clk;

	byte unsigned src[MAX];
	logic [15:0] packed_q[$];
	int n, sent, got, words;

	logic        reset = 1, in_valid = 0, in_end = 0, c_ready = 0;
	logic  [7:0] in_data = 0;
	wire         in_ready, c_valid, c_done;
	wire  [15:0] c_data;

	ss_lzc lzc(.clk, .reset, .in_data, .in_valid, .in_ready, .in_end,
		.out_data(c_data), .out_valid(c_valid), .out_ready(c_ready), .done(c_done));

	logic        d_reset = 1, d_valid = 0, d_ready = 0;
	logic [15:0] d_data = 0;
	wire         d_in_ready, d_out_valid, d_done;
	wire   [7:0] d_out;

	ss_lzd lzd(.clk, .reset(d_reset), .length(24'(n)), .in_data(d_data), .in_valid(d_valid), .in_ready(d_in_ready),
		.out_data(d_out), .out_valid(d_out_valid), .out_ready(d_ready), .done(d_done));

	task automatic load;
		string name;
		int f;
		if ($value$plusargs("data=%s", name)) begin
			f = $fopen(name, "rb");
			if (f == 0) $fatal(1, "cannot open %s", name);
			n = $fread(src, f);
			$fclose(f);
		end else begin
			n = 200000;
			for (int i = 0; i < n; i++) begin
				case ((i / 3000) % 4)
					0: src[i] = 0;
					1: src[i] = 8'($urandom);
					2: src[i] = 8'(i % 7);
					default: src[i] = (i >= 5000 && $urandom % 20 != 0) ? src[i - 4000] : 8'($urandom % 4);
				endcase
			end
		end
		if (n == 0) $fatal(1, "no data");
	endtask

	// inputs change on the falling edge, handshakes are sampled on the rising edge
	always @(negedge clk) begin
		in_valid <= !reset && sent < n && $urandom % 8 != 0;
		in_data  <= src[sent < n ? sent : 0];
		in_end   <= !reset && sent == n;
		c_ready  <= $urandom % 4 != 0;
		d_valid  <= !d_reset && packed_q.size() != 0;
		d_data   <= packed_q.size() != 0 ? packed_q[0] : 16'd0;
		d_ready  <= $urandom % 4 != 0;
	end

	always @(posedge clk) begin
		if (in_valid && in_ready) sent <= sent + 1;
		if (!reset && c_valid && c_ready) begin
			packed_q.push_back(c_data);
			words <= words + 1;
		end
		if (d_valid && d_in_ready) void'(packed_q.pop_front());
		if (!d_reset && d_out_valid && d_ready) begin
			if (d_out !== src[got]) $fatal(1, "byte %0d: got %02x, want %02x", got, d_out, src[got]);
			got <= got + 1;
		end
	end

	longint cycles = 0;
	always @(posedge clk) cycles++;

	initial begin
		load();
		repeat (4) @(posedge clk);
		reset = 0;
		d_reset = 0;
		wait (c_done);
		$display("packed %0d bytes into %0d (%0.1f%%), %0.2f clocks a byte", n, words * 2, 200.0 * words / n,
			real'(cycles) / n);
		wait (d_done);
		repeat (4) @(posedge clk);
		if (got != n) $fatal(1, "unpacked %0d of %0d bytes", got, n);
		$display("round trip ok, %0d bytes compared", got);
		$finish;
	end

	initial begin
		#2s $fatal(1, "timeout: sent %0d, unpacked %0d of %0d", sent, got, n);
	end
endmodule
