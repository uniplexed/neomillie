// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

// Included in neogeo_pocket_shadow (tools/ss_shim.py shadow): the shadow's own chips, as sim/top's, and the comparison.
    sdram_model #(.MAX_POSTPONE(40)) mem_sd (
        .dram_clk(dram_clk_s), .dram_cke(dram_cke_s), .dram_ras_n(dram_ras_n_s), .dram_cas_n(dram_cas_n_s),
        .dram_we_n(dram_we_n_s), .dram_a(dram_a_s), .dram_ba(dram_ba_s), .dram_dqm(dram_dqm_s), .dram_dq(dram_dq_s)
    );
`ifndef PSRAM_T_ACC
`define PSRAM_T_ACC 70.0
`endif
`ifndef PSRAM_POLL_NS
`define PSRAM_POLL_NS 1.0
`endif
    psram_model #(.T_ACC(`PSRAM_T_ACC), .POLL_NS(`PSRAM_POLL_NS)) mem_c0 (
        .a(cram0_a_s), .dq(cram0_dq_s), .clk(cram0_clk_s), .cre(cram0_cre_s), .adv_n(cram0_adv_n_s), .ce0_n(cram0_ce0_n_s),
        .ce1_n(cram0_ce1_n_s), .oe_n(cram0_oe_n_s), .we_n(cram0_we_n_s), .ub_n(cram0_ub_n_s), .lb_n(cram0_lb_n_s),
        .fpga_dq_oe(ss.SDRAM_MUX_u_cram0.dq_oe)
    );
    psram_model #(.T_ACC(`PSRAM_T_ACC), .POLL_NS(`PSRAM_POLL_NS)) mem_c1 (
        .a(cram1_a_s), .dq(cram1_dq_s), .clk(cram1_clk_s), .cre(cram1_cre_s), .adv_n(cram1_adv_n_s), .ce0_n(cram1_ce0_n_s),
        .ce1_n(cram1_ce1_n_s), .oe_n(cram1_oe_n_s), .we_n(cram1_we_n_s), .ub_n(cram1_ub_n_s), .lb_n(cram1_lb_n_s),
        .fpga_dq_oe(ss.SDRAM_MUX_u_cram1.dq_oe)
    );
    sram_model #(.POLL_NS(2.0)) mem_s (
        .a(sram_a_s), .dq(sram_dq_s), .oe_n(sram_oe_n_s), .we_n(sram_we_n_s), .ub_n(sram_ub_n_s), .lb_n(sram_lb_n_s),
        .fpga_dq_oe({2{ss.SRAM_PORT_dq_oe_1}}), .cut_write_ok(1'b0)
    );

    // ROLE 0 (A, the only one in sim/sslock) is compared with the source while cmp_source; in sim/ssxfer, ROLE 1 (B) is
    // compared with A while cmp_peer, after A's state has been loaded into it.
    bit cmp_source = ROLE == 0, cmp_peer = 0;
    longint compared = 0, mismatches = 0;
`ifdef SSXFER
`ifndef SS_PEER
`define SS_PEER $root.tb_ssxfer.top.dut.neogeo.shadow
`endif
    wire [GOLD_W-1:0] ref_w = ROLE == 0 ? gold : `SS_PEER.mine;
`else
    wire [GOLD_W-1:0] ref_w = gold;
`endif
    always @(posedge CLK_96M or negedge CLK_96M) if (ROLE == 0 ? cmp_source : cmp_peer) begin
        compared++;
        if (ref_w != mine) begin
            automatic int hi = GOLD_W;
            mismatches++;
            if (mismatches <= 5) begin
                $display("LOCKSTEP t=%0.3f us, compare %0d: netlist %s differs from %s", $realtime / 1000.0, compared,
                         ROLE == 0 ? "A" : "B", ROLE == 0 ? "the source" : "A");
                foreach (gold_names[i]) begin
                    automatic logic [31:0] g = 32'((ref_w >> (hi - gold_widths[i])) & ((64'd1 << gold_widths[i]) - 1));
                    automatic logic [31:0] s = 32'((mine >> (hi - gold_widths[i])) & ((64'd1 << gold_widths[i]) - 1));
                    if (g != s) $display("  %s: reference %0h, netlist %0h", gold_names[i], g, s);
                    hi -= gold_widths[i];
                end
            end
            if (mismatches == 5 && !$test$plusargs("ssmutate") && !$test$plusargs("xfermutate")) $fatal(1, "lockstep: stopping after 5 differences");
        end
    end

    // The mutation: the netlist one CLK_48M clock behind, once the program runs
    initial if (ROLE == 0 && $test$plusargs("ssmutate")) begin
        wait (compared > 4_000_000);
        @(posedge CLK_48M);
        ss_freeze = 1;
        @(posedge CLK_48M);
        ss_freeze = 0;
        $display("ssmutate: ss_freeze held one clock at compare %0d", compared);
    end

    final begin
        $display("lockstep %s: %0d compares, %0d differences", ROLE == 0 ? "A" : "B", compared, mismatches);
        if ($test$plusargs("ssmutate") || $test$plusargs("xfermutate")) begin
            if (mismatches == 0 && (ROLE == 0) == $test$plusargs("ssmutate")) $error("mutation: the change went unseen");
        end else if (compared < 1000 || mismatches != 0) $error("lockstep failed");
    end
