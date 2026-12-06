// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// fx68k_ss, the 68000 with save state ports made by tools/ss_gen.py, moved between instances through its scan chain.
// Five CPUs run the same program on their own RAM. Each has its own time, which stops while it is frozen, and its bus
// waits, autovectored interrupts and clock enables are functions of that time only, so a CPU frozen for a while and
// then released must do, clock for clock of its own time, what one never frozen does:
//   R  the reference, never frozen; its outputs are recorded by time
//   A  frozen at random moments, its chain read out circularly (si = so): must equal R at every time
//   B  scrambled with random chain bits and RAM while A runs, then loaded from A's chain, RAM and time in one freeze:
//      must equal R at every time after
//   S  never frozen, against O, upstream's fx68k from source: the generated netlist behaves as the source
// The program loops over random register, memory, MUL/DIV, shift, BCD, MOVEM and TRAP instructions; DIV by zero, TRAP
// and interrupts of every level go to one handler that saves registers, works and returns. +mutate=K flips bit K of
// B's load: the bench must then fail (run by hand, it shows the comparison can fail).
`timescale 1ns/1ps
`include "fx68k_ss.svh"
module tb_ss68k;
    localparam int RAMW = 16;                     // 64K words, mirrored over the whole address space
    localparam int TRANSFERS = 6;
    localparam longint RUN = 400_000;             // clocks after the last transfer still compared

    logic clk = 0;
    always #5 clk = ~clk;
    longint cyc = 0;
    always @(posedge clk) cyc <= cyc + 1;

    function automatic logic [31:0] hash(input longint x);
        logic [63:0] h = x * 64'h9E37_79B9_7F4A_7C15;
        return h[63:32] ^ h[31:0];
    endfunction

    // ---- Three CPUs ----
    typedef struct packed {
        logic eRWn, ASn, LDSn, UDSn, E, VMAn, FC0, FC1, FC2, BGn, oRESETn, oHALTEDn;
        logic [15:0] oEdb;
        logic [23:1] eab;
    } outs_t;
    outs_t      o [5];
    logic [15:0] ram [5][1 << RAMW];
    logic       frz [5], sft [5], si [5], rsr [5];
    wire        so [5];
    longint     lt [5];                           // each CPU's own time: clocks it was not frozen

    for (genvar k = 0; k < 5; k++) begin : cpu
        // Bus inputs: functions of the CPU's own time, so its next step depends on its state only.
        wire [31:0] h_ipl = hash(lt[k] >> 13), h_bus = hash(lt[k]);
        wire  [2:0] ipl_n = ~h_ipl[2:0];          // a new level every 8K clocks, 7 included
        wire        phi1 = lt[k][0] == 0, phi2 = lt[k][0] == 1;
        wire        reset = lt[k] < 40;
        wire  [2:0] fc = {o[k].FC2, o[k].FC1, o[k].FC0};
        wire        iack = fc == 3'b111 && !o[k].ASn;
        wire        dtack_n = o[k].ASn || iack || h_bus[1:0] != 0;
        wire [RAMW-1:0] wa = o[k].eab[RAMW:1];
        always @(posedge clk) if (!frz[k]) lt[k] <= lt[k] + 1;
        if (k < 4) begin : g
            fx68k_ss dut (
                .clk(clk), .extReset(reset), .pwrUp(reset), .enPhi1(phi1), .enPhi2(phi2),
                .eRWn(o[k].eRWn), .ASn(o[k].ASn), .LDSn(o[k].LDSn), .UDSn(o[k].UDSn), .E(o[k].E), .VMAn(o[k].VMAn),
                .FC0(o[k].FC0), .FC1(o[k].FC1), .FC2(o[k].FC2), .BGn(o[k].BGn), .oRESETn(o[k].oRESETn),
                .oHALTEDn(o[k].oHALTEDn), .DTACKn(dtack_n), .VPAn(!iack), .BERRn(1'b1), .BRn(1'b1), .BGACKn(1'b1),
                .IPL0n(ipl_n[0]), .IPL1n(ipl_n[1]), .IPL2n(ipl_n[2]), .iEdb(ram[k][wa]), .oEdb(o[k].oEdb), .eab(o[k].eab),
                .ss_freeze(frz[k]), .ss_restore(rsr[k]), .ss_shift(sft[k]), .ss_si(si[k]), .ss_so(so[k]));
        end else begin : g
            fx68k dut (
                .clk(clk), .extReset(reset), .pwrUp(reset), .enPhi1(phi1), .enPhi2(phi2),
                .eRWn(o[k].eRWn), .ASn(o[k].ASn), .LDSn(o[k].LDSn), .UDSn(o[k].UDSn), .E(o[k].E), .VMAn(o[k].VMAn),
                .FC0(o[k].FC0), .FC1(o[k].FC1), .FC2(o[k].FC2), .BGn(o[k].BGn), .oRESETn(o[k].oRESETn),
                .oHALTEDn(o[k].oHALTEDn), .DTACKn(dtack_n), .VPAn(!iack), .BERRn(1'b1), .BRn(1'b1), .BGACKn(1'b1),
                .IPL0n(ipl_n[0]), .IPL1n(ipl_n[1]), .IPL2n(ipl_n[2]), .iEdb(ram[k][wa]), .oEdb(o[k].oEdb), .eab(o[k].eab));
        end
        // Writes land while the strobes are low and DTACK is given; repeated clocks write the same word.
        always @(posedge clk)
            if (!frz[k] && !o[k].ASn && !o[k].eRWn && !dtack_n) begin
                if (!o[k].UDSn) ram[k][wa][15:8] <= o[k].oEdb[15:8];
                if (!o[k].LDSn) ram[k][wa][7:0] <= o[k].oEdb[7:0];
            end
    end
    localparam int N = `FX68K_SS_BITS;

    // ---- The program ----
    int unsigned pc_w;
    task automatic put(input logic [15:0] w); ram[0][pc_w] = w; pc_w++; endtask
    function automatic logic [15:0] rnd_insn(output logic two, output logic [15:0] ext);
        int x = $urandom_range(7), y = $urandom_range(7);
        two = 0; ext = 0;
        case ($urandom_range(17))
            0:  return 16'hD080 | x << 9 | y;                 // ADD.L Dy,Dx
            1:  return 16'h9080 | x << 9 | y;                 // SUB.L
            2:  return 16'hC080 | x << 9 | y;                 // AND.L
            3:  return 16'h8080 | x << 9 | y;                 // OR.L
            4:  return 16'hB180 | y << 9 | x;                 // EOR.L Dy,Dx
            5:  return 16'hC0C0 | x << 9 | y;                 // MULU
            6:  return 16'hC1C0 | x << 9 | y;                 // MULS
            7:  return 16'h80C0 | x << 9 | y;                 // DIVU, traps on zero
            8:  return 16'h81C0 | x << 9 | y;                 // DIVS
            9:  return 16'hE188 | ($urandom_range(7)) << 9 | x;  // LSL.L #n
            10: return 16'hE0B8 | y << 9 | x;                 // ROR.L Dy,Dx
            11: return 16'h4840 | x;                          // SWAP
            12: return 16'h2AC0 | x;                          // MOVE.L Dx,(A5)+
            13: return 16'h201D | x << 9;                     // MOVE.L (A5)+,Dx
            14: return 16'hC100 | x << 9 | y;                 // ABCD Dy,Dx
            15: begin two = 1; ext = 16'h00FF; return 16'h48D6; end   // MOVEM.L D0-D7,(A6)
            16: return 16'h4E40 | $urandom_range(15);         // TRAP #n
            default: begin two = 1; ext = 16'h00FF; return 16'h4CD6; end  // MOVEM.L (A6),D0-D7
        endcase
    endfunction

    initial begin
        logic two; logic [15:0] ext, w;
        void'($urandom(32'h5A7E));
        foreach (ram[0][i]) ram[0][i] = $urandom;
        ram[0][0] = 16'h0000; ram[0][1] = 16'hF000;           // SSP 0x0000F000
        ram[0][2] = 16'h0000; ram[0][3] = 16'h0400;           // PC 0x400
        for (int v = 4; v < 64; v++) begin ram[0][2 * v] = 0; ram[0][2 * v + 1] = 16'h0300; end
        pc_w = 16'h300 / 2;                                    // handler
        put(16'h48E7); put(16'hFFFE);                          // MOVEM.L D0-D7/A0-A6,-(A7)
        put(16'hC4C1); put(16'hD883);                          // MULU D1,D2; ADD.L D3,D4
        put(16'h4CDF); put(16'h7FFF);                          // MOVEM.L (A7)+,D0-D7/A0-A6
        put(16'h4E73);                                         // RTE
        pc_w = 16'h400 / 2;
        put(16'h46FC); put(16'h2000);                          // MOVE #$2000,SR
        for (int l = 0; l < 4; l++) begin
            put(16'h4BF9); put(16'h0000); put(16'h8000 + l * 16'h400);   // LEA $8000+..,A5
            put(16'h4DF9); put(16'h0000); put(16'hC000);                  // LEA $C000,A6
            put(16'h4E6C);                                                // MOVE USP,A4
            put(16'h48D6); put(16'h7FFF);                                 // MOVEM.L D0-D7/A0-A6,(A6): every register
            put(16'hD1C1 | l << 9); put(16'hD3C2 | l << 9);              // ADDA.L D1,Al; ADDA.L D2,Al+1: the A registers move
            put(16'h4E60 | (l + 1) % 4);                                  // MOVE A(l+1),USP
            for (int i = 0; i < 40; i++) begin
                w = rnd_insn(two, ext);
                put(w);
                if (two) put(ext);
            end
        end
        put(16'h6000); put(16'(32'h404 - 2 * pc_w));      // BRA back to the first LEA
        ram[1] = ram[0];
        ram[3] = ram[0];
        ram[4] = ram[0];
        foreach (ram[2][i]) ram[2][i] = $urandom;              // B starts with nothing in common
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
        if (o[3] !== o[4]) begin
            errors++;
            if (errors < 10) $display("cycle %0d: generated S %h differs from source O %h", cyc, o[3], o[4]);
        end
    end

    // ---- Freezes and transfers ----
    task automatic step; @(posedge clk); #1; endtask
    int mutate = -1;
    initial begin
        void'($value$plusargs("mutate=%d", mutate));
        foreach (frz[k]) begin frz[k] = 0; sft[k] = 0; si[k] = 0; rsr[k] = 0; lt[k] = 0; end
        for (int t = 0; t < TRANSFERS; t++) begin
            // Scramble B while A runs: random chain and RAM, then held frozen.
            b_live = 0;
            frz[2] = 1; sft[2] = 1;
            for (int i = 0; i < N; i++) begin si[2] = $urandom; step; end
            sft[2] = 0;
            foreach (ram[2][i]) ram[2][i] = $urandom;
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
            repeat ($urandom_range(3, 0)) step;
            rsr[1] = 1; rsr[2] = 1;                    // the restore clock rebuilds the ROMs' read registers
            step;
            rsr[1] = 0; rsr[2] = 0;
            repeat ($urandom_range(3, 1)) step;
            frz[1] = 0; frz[2] = 0;
            b_live = 1;
        end
        repeat (RUN) step;
        if (checks < RUN) errors++;
        if (errors == 0 && !o[1].oHALTEDn) begin errors++; $display("A halted"); end
        $display("%0d transfers of %0d bits, %0d clocks compared, %0d errors", TRANSFERS, N, checks, errors);
        if (errors) $fatal(1, "FAIL");
        $finish;
    end
endmodule
