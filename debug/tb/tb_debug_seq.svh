// Debug co-simulation sequence, `include`d inside module tb (generated copy of
// the user's tb.sv, see run_soc_debug.sh). Bit-bangs JTAG -> real DTM -> real DM
// -> real debug ROM running on the real NM32 core while the firmware executes.
    integer dbg_errors = 0;
    reg     dbg_seq_done = 1'b0;

    task automatic tckp; begin #50 jtag_tck = 1; #50 jtag_tck = 0; end endtask
    task automatic tmsb(input b); begin jtag_tms = b; tckp; end endtask

    // shift n bits (LSB first) into IR/DR starting in Run-Test/Idle
    task automatic jshift(input integer n, input [63:0] val, output [63:0] cap, input ir);
        integer k;
        begin
            cap = 64'h0;
            tmsb(1); if (ir) tmsb(1); tmsb(0); tmsb(0);
            for (k = 0; k < n; k = k + 1) begin
                jtag_tdi = val[k]; jtag_tms = (k == n-1);
                #50 cap[k] = jtag_tdo; #50 jtag_tck = 1; #50 jtag_tck = 0;
            end
            tmsb(1); tmsb(0);
        end
    endtask

    task automatic chk(input [255:0] name, input [31:0] got, input [31:0] exp, input [31:0] mask);
        begin
            if ((got & mask) !== (exp & mask)) begin
                $display("DBG FAIL %0s: got %h expected %h (mask %h)", name, got, exp, mask);
                dbg_errors = dbg_errors + 1;
            end else
                $display("DBG PASS %0s = %h", name, got & mask);
        end
    endtask

    // one DMI access incl. retry on busy; returns data of this op (reads) via second NOP scan
    task automatic dmi(input [6:0] a, input [31:0] d, input [1:0] op, output [31:0] rd);
        reg [63:0] x; integer tries; reg ok;
        begin
            ok = 0; rd = 32'hx;
            for (tries = 0; tries < 20 && !ok; tries = tries + 1) begin
                jshift(5, 5'h11, x, 1);
                jshift(41, {a, d, op}, x, 0);
                repeat (60) tmsb(0);
                jshift(41, {a, 32'h0, 2'b00}, x, 0);
                if (x[1:0] == 2'b00) begin ok = 1; rd = x[33:2]; end
                else begin
                    // busy/failed: dmireset via DTMCS, retry
                    jshift(5, 5'h10, x, 1);
                    jshift(32, 32'h0001_0000, x, 0);
                    repeat (20) tmsb(0);
                end
            end
            if (!ok) begin $display("DBG FAIL DMI op to %h never succeeded", a); dbg_errors = dbg_errors + 1; end
        end
    endtask

    task automatic dm_wr(input [6:0] a, input [31:0] d); reg [31:0] r; begin dmi(a, d, 2'd2, r); end endtask
    // DMI read: issue read, result comes in the response of the next scan = exactly what dmi() returns for op=1
    task automatic dmrd(input [6:0] a, output [31:0] d); begin dmi(a, 32'h0, 2'd1, d); end endtask

    task automatic wait_abs_idle;
        reg [31:0] s; integer n;
        begin
            s = 32'h1000; n = 0;
            while (s[12] && n < 50) begin dmrd(7'h16, s); n = n + 1; end
            if (s[10:8] != 0) begin
                $display("DBG FAIL abstractcs.cmderr=%0d", s[10:8]); dbg_errors = dbg_errors + 1;
                dm_wr(7'h16, 32'h0000_0700);
            end
        end
    endtask

    task automatic reg_rd(input [15:0] regno, output [31:0] v);
        begin
            dm_wr(7'h17, {8'h00, 1'b0, 3'd2, 1'b0, 1'b0, 1'b1, 1'b0, regno}); // size=32, transfer
            wait_abs_idle;
            dmrd(7'h04, v);
        end
    endtask
    task automatic reg_wr(input [15:0] regno, input [31:0] v);
        begin
            dm_wr(7'h04, v);
            dm_wr(7'h17, {8'h00, 1'b0, 3'd2, 1'b0, 1'b0, 1'b1, 1'b1, regno});
            wait_abs_idle;
        end
    endtask

    task automatic wait_halted(input want, input [255:0] name);
        reg [31:0] s; integer n;
        begin
            s = 0; n = 0;
            dmrd(7'h11, s);
            while (s[9] != want && n < 200) begin dmrd(7'h11, s); n = n + 1; end
            chk(name, {31'b0, s[9]}, {31'b0, want}, 32'h1);
        end
    endtask

    task automatic sba_rd(input [31:0] addr, output [31:0] v);
        reg [31:0] s; integer n;
        begin
            dm_wr(7'h38, 32'h0010_0000 | (32'd2 << 17));    // sbreadonaddr, 32-bit
            dm_wr(7'h39, addr);                              // triggers read
            s = 32'h0020_0000; n = 0;
            while (s[21] && n < 50) begin dmrd(7'h38, s); n = n + 1; end
            if (s[14:12] != 0) begin $display("DBG FAIL sberror=%0d on read %h", s[14:12], addr); dbg_errors = dbg_errors + 1; dm_wr(7'h38, 32'h0000_7000); end
            dmrd(7'h3c, v);
        end
    endtask
    task automatic sba_wr(input [31:0] addr, input [31:0] v);
        reg [31:0] s; integer n;
        begin
            dm_wr(7'h38, (32'd2 << 17));
            dm_wr(7'h39, addr);
            dm_wr(7'h3c, v);
            s = 32'h0020_0000; n = 0;
            while (s[21] && n < 50) begin dmrd(7'h38, s); n = n + 1; end
            if (s[14:12] != 0) begin $display("DBG FAIL sberror=%0d on write %h", s[14:12], addr); dbg_errors = dbg_errors + 1; dm_wr(7'h38, 32'h0000_7000); end
        end
    endtask

    reg [63:0] jc;
    reg [31:0] v, v2, a0_1, a0_2, dpc0, dpc1, dpc2, dcsr, t6_orig, sram_bd, gp_v;
    localparam [31:0] SBA_RAM_ADDR = 32'h3000_6400;

    initial begin : debug_main
        jtag_tck = 0; jtag_tms = 1; jtag_tdi = 0; jtag_trst_n = 0;
        #1000;
        jtag_trst_n = 1;
        // wait for firmware to be running well past boot
        #3_000_000;   // 3 ms
        $display("Time=%0t: [DBG] starting JTAG sequence", $time);
        repeat (6) tmsb(1); tmsb(0);
        jshift(5, 5'h01, jc, 1); jshift(32, 0, jc, 0);
        chk("IDCODE", jc[31:0], dut.JTAG_IDCODE, 32'hFFFFFFFF);
        jshift(5, 5'h10, jc, 1); jshift(32, 0, jc, 0);
        chk("DTMCS.version", jc[31:0], 32'h1, 32'hF);

        dm_wr(7'h10, 32'h0000_0001);                       // dmactive
        dmrd(7'h10, v); chk("dmcontrol.dmactive", v, 1, 1);
        dmrd(7'h11, v); chk("dmstatus.version=0.13", v, 2, 32'hF);
        dmrd(7'h11, v); chk("dmstatus.allrunning", v >> 11, 1, 1);

        // ---- halt ----
        dm_wr(7'h10, 32'h8000_0001);                       // haltreq
        wait_halted(1, "allhalted after haltreq");
        dm_wr(7'h10, 32'h0000_0001);                       // drop haltreq
        $display("Time=%0t: [DBG] hart halted, debug_mode=%b", $time, dut.u_cpu.debug_mode_o);
        chk("cpu debug_mode_o", {31'b0, dut.u_cpu.debug_mode_o}, 1, 1);

        // ---- abstract register reads ----
        reg_rd(16'h1000 + 16'd10, a0_1);
        reg_rd(16'h1000 + 16'd10, a0_2);
        $display("DBG a0 = %h / %h", a0_1, a0_2);
        chk("a0 stable across reads", a0_2, a0_1, 32'hFFFFFFFF);
        reg_rd(16'h07b1, dpc0);
        $display("DBG dpc = %h", dpc0);
        if (!(dpc0[31:28] == 4'h3 || dpc0[31:16] == 16'h0000)) begin
            $display("DBG FAIL dpc not in RAM/ROM"); dbg_errors = dbg_errors + 1; end
        chk("dpc word aligned (2)", dpc0, dpc0 & ~32'h1, 32'hFFFFFFFF);
        reg_rd(16'h07b0, dcsr);
        $display("DBG dcsr = %h", dcsr);
        chk("dcsr.xdebugver=4", dcsr >> 28, 4, 32'hF);
        chk("dcsr.cause=3(haltreq)", dcsr >> 6, 3, 32'h7);
        chk("dcsr.prv=3(M)", dcsr, 3, 32'h3);
        reg_rd(16'h1000 + 16'd2, v);      // sp: should be in SRAM stack
        $display("DBG sp = %h", v);
        chk("sp in SRAM", v >> 16, 32'h3000, 32'hFFFF);

        // ---- GPR write / readback / restore ----
        reg_rd(16'h1000 + 16'd31, t6_orig);
        reg_wr(16'h1000 + 16'd31, 32'hA5A5_1234);
        reg_rd(16'h1000 + 16'd31, v);
        chk("write/readback x31", v, 32'hA5A5_1234, 32'hFFFFFFFF);
        reg_wr(16'h1000 + 16'd31, t6_orig);
        reg_rd(16'h1000 + 16'd31, v);
        chk("x31 restored", v, t6_orig, 32'hFFFFFFFF);

        // ---- SBA ----
        sba_rd(32'h3000_0000, v);
        chk("SBA read SRAM[0] vs backdoor", v, dut.sram0.mem[0], 32'hFFFFFFFF);
        sba_rd(32'h0000_0080, v);
        chk("SBA read bootROM[0x80]", v, dut.boot_rom.memory[32'h80>>2], 32'hFFFFFFFF);
        sba_rd(32'h2000_0000, gp_v);
        $display("DBG SBA read GPIO/APB 0x20000000 = %h (no sberror)", gp_v);
        sba_rd(32'h7000_0000, gp_v);
        $display("DBG SBA read CLIC 0x70000000 = %h (no sberror)", gp_v);
        sba_wr(SBA_RAM_ADDR, 32'hDEAD_BEEF);
        sram_bd = dut.sram0.mem[(SBA_RAM_ADDR - 32'h3000_0000) >> 2];
        chk("SBA write SRAM (backdoor check)", sram_bd, 32'hDEAD_BEEF, 32'hFFFFFFFF);
        sba_rd(SBA_RAM_ADDR, v);
        chk("SBA readback SRAM", v, 32'hDEAD_BEEF, 32'hFFFFFFFF);

        // ---- single step ----
        reg_rd(16'h07b1, dpc1);
        reg_rd(16'h07b0, dcsr);
        reg_wr(16'h07b0, dcsr | 32'h4);                    // step
        dm_wr(7'h10, 32'h4000_0001);                       // resumereq
        wait_halted(1, "re-halted after step");
        reg_rd(16'h07b1, dpc2);
        reg_rd(16'h07b0, v);
        $display("DBG step: dpc %h -> %h, dcsr=%h", dpc1, dpc2, v);
        chk("dcsr.cause=4(step)", v >> 6, 4, 32'h7);
        if (dpc2 == dpc1) begin $display("DBG FAIL dpc did not advance on step"); dbg_errors = dbg_errors + 1; end
        else $display("DBG PASS dpc advanced by %0d bytes", $signed(dpc2 - dpc1));
        // second step
        dm_wr(7'h10, 32'h4000_0001);
        wait_halted(1, "re-halted after step 2");
        reg_rd(16'h07b1, v2);
        $display("DBG step2: dpc -> %h", v2);
        if (v2 == dpc2) begin $display("DBG FAIL dpc did not advance on step 2"); dbg_errors = dbg_errors + 1; end

        // ---- resume ----
        reg_rd(16'h07b0, dcsr);
        reg_wr(16'h07b0, dcsr & ~32'h4);                   // clear step
        dm_wr(7'h10, 32'h4000_0001);                       // resumereq
        dmrd(7'h11, v);
        n_run: begin integer n; n = 0; while (v[11] != 1'b1 && n < 100) begin dmrd(7'h11, v); n = n + 1; end end
        chk("allrunning after resume", v >> 11, 1, 1);
        chk("allresumeack", v >> 17, 1, 1);
        chk("cpu debug_mode_o clear", {31'b0, dut.u_cpu.debug_mode_o}, 0, 1);
        dm_wr(7'h10, 32'h0000_0000);                       // dmactive=0
        $display("Time=%0t: [DBG] sequence complete, errors=%0d; waiting for firmware to finish", $time, dbg_errors);
        dbg_seq_done = 1'b1;
    end

`ifdef DBG_TRACE
    // I-bus / D-bus trace of the debug window
    reg [31:0] ia_q; reg ivalid_q; reg [31:0] da_q; reg dw_q; reg dvalid_q;
    always @(posedge clk) begin
        if (dut.imem_hready) begin
            if (ivalid_q && ia_q[31:12] == 20'h10000) $display("%0t IF  %h -> %h", $time, ia_q, dut.imem_hrdata);
            ivalid_q <= dut.imem_htrans[1]; ia_q <= dut.imem_haddr;
        end
        if (dut.slv_hready_in) begin
            if (dvalid_q && da_q[31:12] == 20'h10000) $display("%0t D%s %h %h", $time, dw_q ? "W" : "R", da_q, dw_q ? dut.slv_hwdata_out : dut.mst_hrdata_out);
            dvalid_q <= dut.slv_htrans_out[1]; da_q <= dut.slv_haddr_out; dw_q <= dut.slv_hwrite_out;
        end
    end
`endif
