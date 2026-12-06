// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Trial: a small LZSS for the CD core's save state, measured for size only; nothing instantiates it.
// Packed stream, LSB first, in 16-bit words: literal {byte, 0} (9 bits), match {length-3, distance, 1} (17 bits).
// 4 KB window, one candidate per 3-byte hash (1,024 entries, never cleared: every candidate is compared byte by byte).

module ss_lzc (
	input             clk,
	input             reset,
	input       [7:0] in_data,
	input             in_valid,
	output            in_ready,
	input             in_end,		// no more input; held until done
	output     [15:0] out_data,
	output            out_valid,
	input             out_ready,
	output            done
);
	localparam [4:0]  LOOK = 18;		// longest match
	localparam [11:0] MAXD = 4064;		// farther bytes may be under the lookahead

	reg [7:0]  win[4096];
	reg [11:0] head[1024];
	reg [11:0] pos, wr, hist, back, head_q;
	reg [7:0]  win_q, b0, b1, ca;
	reg [4:0]  m, step;
	reg [9:0]  hash_r;

	wire [11:0] avail12 = wr - pos;
	wire [4:0]  avail = avail12[4:0];
	assign in_ready = !reset && !in_end && avail < LOOK;

	typedef enum logic [3:0] {S_WAIT, S_H1, S_H2, S_H3, S_HR, S_CAND, S_CA, S_CB, S_CC, S_EMIT} state_t;
	state_t st;

	wire [9:0]  hash = {b0, 2'b00} ^ {1'b0, b1, 1'b0} ^ {2'b00, win_q};
	wire [11:0] cand = pos - head_q;

	reg [11:0] ra;
	always_comb begin
		case (st)
			S_H1:    ra = pos + 12'd1;
			S_H2:    ra = pos + 12'd2;
			S_CA:    ra = pos - back + 12'(m);
			S_CB:    ra = pos + 12'(m);
			default: ra = pos;
		endcase
	end

	always @(posedge clk) begin
		if (in_valid && in_ready) win[wr] <= in_data;
		win_q <= win[ra];
	end

	always @(posedge clk) begin
		if (st == S_H3) head_q <= head[hash];
		if (st == S_HR) head[hash_r] <= pos;
	end

	// packer
	reg [31:0] acc;
	reg [5:0]  cnt;
	wire       flush = in_end && avail12 == 0 && st == S_WAIT;
	assign out_data  = acc[15:0];
	assign out_valid = cnt >= 16 || (flush && cnt != 0);
	assign done      = flush && cnt == 0;

	wire        is_match = m >= 3;
	wire [16:0] token = is_match ? {4'(m - 5'd3), back, 1'b1} : {8'd0, b0, 1'b0};
	wire        push = st == S_EMIT && cnt < 16;
	wire [4:0]  used = is_match ? m : 5'd1;

	always @(posedge clk) begin
		if (reset) begin
			acc <= 0;
			cnt <= 0;
		end else if (push) begin
			acc <= acc | (32'(token) << cnt[3:0]);
			cnt <= cnt + (is_match ? 6'd17 : 6'd9);
		end else if (out_valid && out_ready) begin
			acc <= acc >> 16;
			cnt <= cnt >= 16 ? cnt - 6'd16 : 6'd0;
		end
	end

	always @(posedge clk) begin
		if (in_valid && in_ready) wr <= wr + 12'd1;
		case (st)
			S_WAIT: begin
				m <= 0;
				if (avail >= LOOK || (in_end && avail != 0)) st <= S_H1;
			end
			S_H1: begin b0 <= win_q; st <= S_H2; end
			S_H2: begin b1 <= win_q; st <= S_H3; end
			S_H3: begin hash_r <= hash; st <= S_HR; end
			S_HR: st <= S_CAND;
			S_CAND: begin
				back <= cand;
				st <= (avail >= 3 && cand != 0 && cand <= hist) ? S_CA : S_EMIT;
			end
			S_CA: st <= S_CB;
			S_CB: begin ca <= win_q; st <= S_CC; end
			S_CC: begin
				if (win_q == ca && m < avail) begin
					m <= m + 5'd1;
					st <= (m + 5'd1 < avail && m + 5'd1 < LOOK) ? S_CA : S_EMIT;
				end else st <= S_EMIT;
			end
			S_EMIT: if (push) begin
				pos <= pos + 12'(used);
				hist <= hist > MAXD - 12'(used) ? MAXD : hist + 12'(used);
				st <= S_WAIT;
			end
			default: st <= S_WAIT;
		endcase
		if (reset) begin
			st <= S_WAIT;
			pos <= 0;
			wr <= 0;
			hist <= 0;
		end
	end
endmodule

module ss_lzd (
	input             clk,
	input             reset,
	input      [23:0] length,		// bytes to produce
	input      [15:0] in_data,
	input             in_valid,
	output            in_ready,
	output      [7:0] out_data,
	output            out_valid,
	input             out_ready,
	output            done
);
	reg [7:0]  win[4096];
	reg [7:0]  win_q;
	reg [11:0] wp, back;
	reg [4:0]  left;
	reg [23:0] made;
	reg [31:0] acc;
	reg [5:0]  cnt;

	typedef enum logic [1:0] {D_TOKEN, D_READ, D_COPY} state_t;
	state_t st;

	wire have  = cnt >= (acc[0] ? 6'd17 : 6'd9);
	wire lit   = st == D_TOKEN && have && !acc[0] && !done;
	wire match = st == D_TOKEN && have && acc[0] && !done;
	assign done      = made == length;
	assign out_data  = st == D_COPY ? win_q : acc[8:1];
	assign out_valid = lit || st == D_COPY;
	assign in_ready  = !reset && cnt <= 16 && !lit && !match;
	wire byte_out = out_valid && out_ready;

	always @(posedge clk) begin
		if (byte_out) win[wp] <= out_data;
		win_q <= win[wp - back];
	end

	always @(posedge clk) begin
		if (byte_out) begin
			wp <= wp + 12'd1;
			made <= made + 24'd1;
		end
		if (in_valid && in_ready) begin
			acc <= acc | (32'(in_data) << cnt[4:0]);
			cnt <= cnt + 6'd16;
		end
		case (st)
			D_TOKEN: begin
				if (lit && out_ready) begin
					acc <= acc >> 9;
					cnt <= cnt - 6'd9;
				end
				if (match) begin
					back <= acc[12:1];
					left <= 5'(acc[16:13]) + 5'd3;
					acc <= acc >> 17;
					cnt <= cnt - 6'd17;
					st <= D_READ;
				end
			end
			D_READ: st <= D_COPY;
			D_COPY: if (out_ready) begin
				left <= left - 5'd1;
				st <= left == 1 ? D_TOKEN : D_READ;
			end
			default: st <= D_TOKEN;
		endcase
		if (reset) begin
			st <= D_TOKEN;
			wp <= 0;
			made <= 0;
			acc <= 0;
			cnt <= 0;
		end
	end
endmodule
