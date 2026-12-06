// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// T80pa_ss, the Z80 with save state ports made by tools/ss_gen.py from Quartus's VQM netlist of T80pa (VHDL, which
// neither Yosys nor Verilator reads), moved between instances through its scan chain. As sim/ss68k: four CPUs run the
// same program on their own RAM, each with its own time, which stops while it is frozen; bus waits, interrupts, NMI,
// bus requests, clock enables and I/O read data are functions of that time only.
//   R  the VQM itself, read through tools/ss_cells.sv, never frozen; its outputs are recorded by time
//   A  frozen at random moments, its chain read out circularly (si = so): must equal R at every time
//   B  scrambled with random chain bits and RAM while A runs, then loaded from A's chain, RAM and time in one freeze:
//      must equal R at every time after
//   S  never frozen, against R clock for clock: the generated netlist behaves as the VQM
// The program is random bytes, so every prefix group and opcode runs, as data and code; an NMI every 8K clocks wakes a
// HALT and leaves a DI. The compare includes REG, T80's 212-bit register file output. +mutate=K flips bit K of B's load:
// the bench must then fail.
`timescale 1ns/1ps
`include "T80pa_ss.svh"
module tb_ss80;
    localparam int TRANSFERS = 8;
    localparam longint RUN = 400_000;             // clocks after the last transfer still compared

    logic clk = 0;
    always #5 clk = ~clk;
    longint cyc = 0;
    always @(posedge clk) cyc <= cyc + 1;

    function automatic logic [31:0] hash(input longint x);
        logic [63:0] h = x * 64'h9E37_79B9_7F4A_7C15;
        return h[63:32] ^ h[31:0];
    endfunction

    typedef struct packed {
        logic M1_n, MREQ_n, IORQ_n, RD_n, WR_n, RFSH_n, HALT_n, BUSAK_n;
        logic [15:0] A;
        logic [7:0] DO;
        logic [211:0] REG;
    } outs_t;
    outs_t      o [4];
    logic [7:0] ram [4][65536];
    logic       frz [4], sft [4], si [4], rsr [4];
    wire        so [4];
    longint     lt [4];                           // each CPU's own time: clocks it was not frozen
    longint     fetches [4];                      // M1 cycles begun
    logic       m1_d [4];

    for (genvar k = 0; k < 4; k++) begin : cpu
        wire [31:0] h = hash(lt[k]), h_int = hash(lt[k] >> 10), h_brq = hash(lt[k] >> 9);
        wire        reset_n = lt[k] >= 40;
        wire        cen_p = lt[k][1:0] == 2'd0, cen_n = lt[k][1:0] == 2'd2;
        wire        wait_n = h[2:0] != 0;
        wire        int_n = h_int[1:0] != 0;
        wire        nmi_n = !lt[k][13];
        wire        busrq_n = h_brq[5:0] != 0;
        wire [7:0]  di = !o[k].MREQ_n ? ram[k][o[k].A] : 8'(hash(lt[k] ^ longint'(o[k].A) << 20));
        if (k == 0) begin : g
            T80pa dut (
                .A(o[k].A), .CLK(clk), .RESET_n(reset_n), .CEN_p(cen_p), .CEN_n(cen_n), .WAIT_n(wait_n), .INT_n(int_n),
                .NMI_n(nmi_n), .BUSRQ_n(busrq_n), .M1_n(o[k].M1_n), .MREQ_n(o[k].MREQ_n), .IORQ_n(o[k].IORQ_n),
                .RD_n(o[k].RD_n), .WR_n(o[k].WR_n), .RFSH_n(o[k].RFSH_n), .HALT_n(o[k].HALT_n), .BUSAK_n(o[k].BUSAK_n),
                .OUT0(1'b0), .DI(di), .DO(o[k].DO), .R800_mode(1'b0), .REG(o[k].REG), .DIRSet(1'b0), .DIR(212'd0));
        end else begin : g
            T80pa_ss dut (
                .A(o[k].A), .CLK(clk), .RESET_n(reset_n), .CEN_p(cen_p), .CEN_n(cen_n), .WAIT_n(wait_n), .INT_n(int_n),
                .NMI_n(nmi_n), .BUSRQ_n(busrq_n), .M1_n(o[k].M1_n), .MREQ_n(o[k].MREQ_n), .IORQ_n(o[k].IORQ_n),
                .RD_n(o[k].RD_n), .WR_n(o[k].WR_n), .RFSH_n(o[k].RFSH_n), .HALT_n(o[k].HALT_n), .BUSAK_n(o[k].BUSAK_n),
                .OUT0(1'b0), .DI(di), .DO(o[k].DO), .R800_mode(1'b0), .REG(o[k].REG), .DIRSet(1'b0), .DIR(212'd0),
                .ss_freeze(frz[k]), .ss_restore(rsr[k]), .ss_shift(sft[k]), .ss_si(si[k]), .ss_so(so[k]));
        end
        always @(posedge clk)
            if (!frz[k]) begin
                lt[k] <= lt[k] + 1;
                if (!o[k].MREQ_n && !o[k].WR_n) ram[k][o[k].A] <= o[k].DO;
                m1_d[k] <= o[k].M1_n;
                if (m1_d[k] && !o[k].M1_n) fetches[k] <= fetches[k] + 1;
            end
    end
    localparam int N = `T80PA_SS_BITS;

    initial begin
        void'($urandom(32'h7E80));
        foreach (ram[0][i]) ram[0][i] = 8'($urandom);
        ram[1] = ram[0];
        ram[3] = ram[0];
        foreach (ram[2][i]) ram[2][i] = 8'($urandom);         // B starts with nothing in common
    end

    // ---- Comparison ----
    int errors = 0, checks = 0;
    logic b_live = 0;
    outs_t rec [$];                               // R's outputs, indexed by its time
    always @(posedge clk) begin
        rec.push_back(o[0]);
        checks++;
        if (!frz[1] && o[1] !== rec[lt[1]]) begin
            errors++;
            if (errors < 10) $display("cycle %0d, time %0d: A %h differs from R %h", cyc, lt[1], o[1], rec[lt[1]]);
        end
        if (b_live && !frz[2] && o[2] !== rec[lt[2]]) begin
            errors++;
            if (errors < 10) $display("cycle %0d, time %0d: B %h differs from R %h", cyc, lt[2], o[2], rec[lt[2]]);
        end
        if (o[3] !== o[0]) begin
            errors++;
            if (errors < 10) $display("cycle %0d: generated S %h differs from the VQM R %h", cyc, o[3], o[0]);
        end
    end

    // +trace shows R's bus for its first clocks
    initial if ($test$plusargs("trace")) repeat (400) begin
        @(posedge clk); #2;
        $display("t=%0d rst=%b cen=%b%b A=%h M1=%b MREQ=%b IORQ=%b RD=%b WR=%b RFSH=%b HALT=%b BUSAK=%b DI=%h DO=%h", lt[0],
                 cpu[0].reset_n, cpu[0].cen_p, cpu[0].cen_n, o[0].A, o[0].M1_n, o[0].MREQ_n, o[0].IORQ_n, o[0].RD_n,
                 o[0].WR_n, o[0].RFSH_n, o[0].HALT_n, o[0].BUSAK_n, cpu[0].di, o[0].DO);
    end

    // ---- Freezes and transfers ----
    task automatic step; @(posedge clk); #1; endtask
    int mutate = -1;
    initial begin
        void'($value$plusargs("mutate=%d", mutate));
        foreach (frz[k]) begin frz[k] = 0; sft[k] = 0; si[k] = 0; rsr[k] = 0; lt[k] = 0; fetches[k] = 0; m1_d[k] = 1; end
        for (int t = 0; t < TRANSFERS; t++) begin
            // Scramble B while A runs: random chain and RAM, then held frozen.
            b_live = 0;
            frz[2] = 1; sft[2] = 1;
            for (int i = 0; i < N; i++) begin si[2] = 1'($urandom); step; end
            sft[2] = 0;
            foreach (ram[2][i]) ram[2][i] = 8'($urandom);
            repeat ($urandom_range(30_000, 5_000)) step;
            // One freeze: A read out into itself and into B. B's RAM and time take A's.
            frz[1] = 1;
            repeat ($urandom_range(3, 1)) step;
            sft[1] = 1; sft[2] = 1;
            for (int i = 0; i < N; i++) begin
                si[1] = so[1];
                si[2] = so[1] ^ (i == mutate);
                step;
            end
            sft[1] = 0; sft[2] = 0;
            ram[2] = ram[1];
            lt[2] = lt[1];
            fetches[2] = fetches[1];
            repeat ($urandom_range(3, 0)) step;
            rsr[1] = 1; rsr[2] = 1;
            step;
            rsr[1] = 0; rsr[2] = 0;
            repeat ($urandom_range(3, 1)) step;
            frz[1] = 0; frz[2] = 0;
            b_live = 1;
        end
        repeat (RUN) step;
        if (checks < RUN) errors++;
        if (fetches[0] < RUN / 64) begin errors++; $display("R fetched only %0d opcodes: the program stalled", fetches[0]); end
        $display("%0d transfers of %0d bits, %0d clocks compared, %0d opcode fetches by R, %0d errors",
                 TRANSFERS, N, checks, fetches[0], errors);
        if (errors) $fatal(1, "FAIL");
        $finish;
    end
endmodule
