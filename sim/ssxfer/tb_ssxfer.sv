// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// A save and a load of the whole core, in simulation. sim/top's bench runs unchanged. Bound into its neogeo_pocket are
// two save state netlists of neogeo_pocket (tools/ss_gen.py, with the memory mux and the SRAM port on the chains), each
// with its own chips:
//   A (shadow) runs in step with the source, compared on every edge of CLK_96M, as in sim/sslock;
//   B (shadowB) is frozen from power on.
// At the first quiet clock after +xferat=MS (275 by default): the 68K between bus cycles and the memory mux idle. A is
// frozen; its three chains are read out circularly and into B; each of its 19 RAMs (the console's 17 dpram and the
// mux's two read caches) is read over the save bus and written into B's; B's chips get A's contents, as the Pocket
// keeps the ROMs loaded and the blob carries what is written. The SDRAM controllers, which keep refreshing while frozen
// and are not saved, are brought to one refresh phase (B's refresh timer takes A's while both are idle: on the Pocket
// this is the accepted difference after a load). The restore clock rebuilds every read register; A and B are released
// on one clock, and from then B must equal A on every edge until the end of sim/top's bench (Reset Core, relocks,
// saves). +xfermutate=K flips bit K of the 48 MHz chain (its index in the .map) on its way into B: B must then differ.
`timescale 1ns/1ps
`include "neogeo_pocket_ss.svh"
module tb_ssxfer;
    tb_top top();

    `define A top.dut.neogeo.shadow
    `define B top.dut.neogeo.shadowB

    localparam int N48 = `NEOGEO_POCKET_SS_BITS_CLK_48M, N48N = `NEOGEO_POCKET_SS_BITS_CLK_48M_NEG,
                   N96 = `NEOGEO_POCKET_SS_BITS_CLK_96M, NRAM = `NEOGEO_POCKET_SS_RAMS;

    // The quiet clock: nothing in flight between the console, the mux, its controllers and the SRAM port
    wire quiet = `A.ss.M68KCPU_FX68K_ASn
        && `A.ss.SDRAM_MUX_m1_req == `A.ss.SDRAM_MUX_m1_ack
        && `A.ss.ADPCMA_READ_REQ == `A.ss.SDRAM_MUX_adpcma_ack && `A.ss.ADPCMB_READ_REQ == `A.ss.SDRAM_MUX_adpcmb_ack
        && `A.ss.SDRAM_MUX_fx_req == `A.ss.SDRAM_MUX_fx_ack && !`A.ss.SDRAM_MUX_fx_run
        && !`A.ss.SDRAM_MUX_c0_req && !`A.ss.SDRAM_MUX_c1_req
        && !`A.ss.SDRAM_MUX_sd_rd && !`A.ss.SDRAM_MUX_sd_wr && `A.ss.SDRAM_MUX_sd_ready
        && `A.ss.SDRAM_MUX_cr_shift == 2'b11 && !`A.ss.SDRAM_MUX_crom_run
        && !`A.ss.SDRAM_MUX_m68k_pend && !`A.ss.SDRAM_MUX_crom_pend && !`A.ss.SDRAM_MUX_fix_pend;

    initial `B.ss_freeze = 1;

    task automatic step48; @(posedge `A.CLK_48M); #1; endtask

    int ram_aw [NRAM], ram_dw [NRAM];
    initial begin
        int fd, idx, aw, dw;
        string name;
        fd = $fopen("neogeo_pocket_ss.map", "r");
        if (fd == 0) $fatal(1, "no neogeo_pocket_ss.map in the run directory");
        for (int i = 0; i < NRAM; i++) begin
            if ($fscanf(fd, "ram %d %s addr %d data %d\n", idx, name, aw, dw) != 4 || idx != i) $fatal(1, "map: ram %0d", i);
            ram_aw[i] = aw;
            ram_dw[i] = dw;
        end
        $fclose(fd);
    end

    int mutate = -1;
    real xfer_at = 275.0;
    initial begin
        longint words = 0;
        void'($value$plusargs("xfermutate=%d", mutate));
        void'($value$plusargs("xferat=%f", xfer_at));
        #(xfer_at * 1e6);
        do step48(); while (!quiet);
        `A.ss_freeze = 1;
        `A.cmp_source = 0;
        $display("xfer: A frozen at %0.3f ms", $realtime / 1e6);
        step48();
        // The chains: A's out into itself and into B, each on its own clock and edge
        `A.ss_shift_CLK_48M = 1; `B.ss_shift_CLK_48M = 1;
        for (int i = 0; i < N48; i++) begin
            `A.ss_si_CLK_48M = `A.ss_so_CLK_48M;
            `B.ss_si_CLK_48M = `A.ss_so_CLK_48M ^ (N48 - 1 - i == mutate);   // bit N48-1-i of the map leaves first
            step48();
        end
        `A.ss_shift_CLK_48M = 0; `B.ss_shift_CLK_48M = 0;
        @(posedge `A.CLK_48M); #1;
        `A.ss_shift_CLK_48M_neg = 1; `B.ss_shift_CLK_48M_neg = 1;
        for (int i = 0; i < N48N; i++) begin
            `A.ss_si_CLK_48M_neg = `A.ss_so_CLK_48M_neg;
            `B.ss_si_CLK_48M_neg = `A.ss_so_CLK_48M_neg;
            @(negedge `A.CLK_48M); #1;
        end
        `A.ss_shift_CLK_48M_neg = 0; `B.ss_shift_CLK_48M_neg = 0;
        @(posedge `A.CLK_96M); #1;
        `A.ss_shift_CLK_96M = 1; `B.ss_shift_CLK_96M = 1;
        for (int i = 0; i < N96; i++) begin
            `A.ss_si_CLK_96M = `A.ss_so_CLK_96M;
            `B.ss_si_CLK_96M = `A.ss_so_CLK_96M;
            @(posedge `A.CLK_96M); #1;
        end
        `A.ss_shift_CLK_96M = 0; `B.ss_shift_CLK_96M = 0;
        step48();
        // The RAMs over the save bus: read from A (two clocks, so a cache on CLK_96M has its read too), written into B
        for (int r = 0; r < NRAM; r++) begin
            `A.ss_mem_sel = 5'(r); `B.ss_mem_sel = 5'(r);
            for (int a = 0; a < (1 << ram_aw[r]); a++) begin
                `A.ss_mem_addr = 16'(a); `A.ss_mem_rd = 1;
                step48(); step48();
                `A.ss_mem_rd = 0;
                `B.ss_mem_addr = 16'(a); `B.ss_mem_wdata = `A.ss_mem_rdata; `B.ss_mem_we = 1;
                step48();
                `B.ss_mem_we = 0;
                words++;
            end
        end
        // The chips: the Pocket keeps the ROMs loaded; what the core writes there travels in the blob
        `B.mem_sd.mem = `A.mem_sd.mem;
        `B.mem_c0.mem = `A.mem_c0.mem;
        `B.mem_c1.mem = `A.mem_c1.mem;
        `B.mem_s.mem = `A.mem_s.mem;
        // One refresh phase: B's timer takes A's while both controllers are idle
        do @(posedge `A.CLK_96M); while (!(`A.ss.SDRAM_MUX_sd_ready && `B.ss.SDRAM_MUX_sd_ready));
        #1 `B.ss.SDRAM_MUX_rfsh_since = `A.ss.SDRAM_MUX_rfsh_since;
        // and the idle controllers' address and data registers, which no chip samples while idle but the bench compares
        `B.ss.SDRAM_MUX_u_sdram.dram_a = `A.ss.SDRAM_MUX_u_sdram.dram_a;
        `B.ss.SDRAM_MUX_u_sdram.dram_ba = `A.ss.SDRAM_MUX_u_sdram.dram_ba;
        `B.ss.SDRAM_MUX_u_sdram.dout = `A.ss.SDRAM_MUX_u_sdram.dout;
        `B.ss.SDRAM_MUX_u_cram0.cram_a = `A.ss.SDRAM_MUX_u_cram0.cram_a;
        `B.ss.SDRAM_MUX_u_cram0.dq_out = `A.ss.SDRAM_MUX_u_cram0.dq_out;
        `B.ss.SDRAM_MUX_u_cram0.dq_in = `A.ss.SDRAM_MUX_u_cram0.dq_in;
        `B.ss.SDRAM_MUX_u_cram1.cram_a = `A.ss.SDRAM_MUX_u_cram1.cram_a;
        `B.ss.SDRAM_MUX_u_cram1.dq_out = `A.ss.SDRAM_MUX_u_cram1.dq_out;
        `B.ss.SDRAM_MUX_u_cram1.dq_in = `A.ss.SDRAM_MUX_u_cram1.dq_in;
        step48();
        `A.ss_restore = 1; `B.ss_restore = 1;
        step48();
        `A.ss_restore = 0; `B.ss_restore = 0;
        step48();
        `A.ss_freeze = 0; `B.ss_freeze = 0;
        `B.cmp_peer = 1;
        $display("xfer: %0d + %0d + %0d chain bits and %0d words moved; A and B released at %0.3f ms", N48, N48N, N96,
                 words, $realtime / 1e6);
        $display("xfer: PALBNK A %b B %b, WDCNT A %h B %h", `A.ss.PALBNK, `B.ss.PALBNK,
                 {`A.ss.B1_WD_WDCNT_3, `A.ss.B1_WD_WDCNT_2_0}, {`B.ss.B1_WD_WDCNT_3, `B.ss.B1_WD_WDCNT_2_0});
    end
    // A's and B's palette bank whenever either changes after the release (a check of +xfermutate=4589)
    always @(`A.ss.PALBNK or `B.ss.PALBNK) if (`B.cmp_peer)
        $display("xfer %0.3f ms: PALBNK A %b B %b", $realtime / 1e6, `A.ss.PALBNK, `B.ss.PALBNK);
endmodule

bind neogeo_pocket neogeo_pocket_shadow #(.ROLE(0)) shadow(.*);
bind neogeo_pocket neogeo_pocket_shadow #(.ROLE(1)) shadowB(.*);
