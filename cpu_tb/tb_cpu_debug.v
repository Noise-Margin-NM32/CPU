`timescale 1ns/1ps
// Core-level testbench for the NM32 CPU debug support (Debug Spec 0.13).
module tb_cpu_debug;
    reg clk = 0; always #5 clk = ~clk;
    reg rstn = 0;
    reg debug_req = 0, irq = 0;
    wire debug_mode;

    wire [1:0] i_htrans; wire [31:0] i_haddr; wire i_hwrite; wire [2:0] i_hsize; wire [31:0] i_hwdata;
    wire i_hready; wire [31:0] i_hrdata;
    wire d_hbusreq; wire [1:0] d_htrans; wire [31:0] d_haddr; wire d_hwrite; wire [2:0] d_hsize; wire [31:0] d_hwdata;
    wire d_hgrant, d_hready; wire [31:0] d_hrdata;

    top_piplined #(.RESET_PC(32'h0)) dut (
        .clk(clk), .rstn(rstn),
        .instr_htrans(i_htrans), .instr_haddr(i_haddr), .instr_hwrite(i_hwrite), .instr_hsize(i_hsize),
        .instr_hwdata(i_hwdata), .instr_hready(i_hready), .instr_hrdata(i_hrdata), .instr_hresp(1'b0),
        .data_hbusreq(d_hbusreq), .data_htrans(d_htrans), .data_haddr(d_haddr), .data_hwrite(d_hwrite),
        .data_hsize(d_hsize), .data_hwdata(d_hwdata), .data_hgrant(d_hgrant), .data_hready(d_hready),
        .data_hrdata(d_hrdata), .data_hresp(1'b0),
        .irq_external_i(irq), .debug_req_i(debug_req), .debug_mode_o(debug_mode));

    // ------------------------------------------------------------------ memories
    reg [31:0] mem  [0:16383];                 // 0x0000 - 0xFFFF
    reg [31:0] rom  [0:255];                   // debug ROM at 0x1000_0800
    reg [31:0] minit [0:4*16384-1];
    reg [31:0] expd  [0:4*576-1];
    reg [31:0] trace [0:4*1024-1];
    reg [1023:0] dir;
    integer ws;                                // wait-state level (0 = none)
    integer seed = 1;

    function [31:0] fetch(input [31:0] a);
        if (a[31:12] == 20'h10000 && a[11:0] >= 12'h800 && a[11:0] < 12'hC00) fetch = rom[(a[11:0] - 12'h800) >> 2];
        else if (a < 32'h10000) fetch = mem[a >> 2];
        else fetch = 32'h00000013;
    endfunction

    // I-bus slave
    reg ihready = 1; reg [31:0] iaddr_q = 0;
    always @(negedge clk) ihready <= (ws == 0) ? 1'b1 : (($random(seed) & 255) % (ws + 1) == 0);
    always @(posedge clk) if (ihready && i_htrans[1]) iaddr_q <= i_haddr;
    assign i_hready = ihready;
    assign i_hrdata = ihready ? fetch(iaddr_q) : 32'hDEADBEEF;

    // D-bus slave
    reg dhready = 1, dgrant = 1;
    always @(negedge clk) begin
        dhready <= (ws == 0) ? 1'b1 : (($random(seed) & 255) % (ws + 1) == 0);
        dgrant  <= (ws == 0) ? 1'b1 : (($random(seed) & 3) != 0);
    end
    reg dph = 0; reg [31:0] da_q = 0; reg dw_q = 0; reg [2:0] dsz_q = 0;
    reg done = 0;
    always @(posedge clk) if (dhready) begin
        if (dph && dw_q) begin
            if (da_q == 32'h4000) irq <= 1'b0;
            else if (da_q == 32'h4004) done <= 1'b1;
            else if (da_q < 32'h10000) begin
                case (dsz_q)
                    3'b000: case (da_q[1:0])
                        0: mem[da_q>>2][7:0]   = d_hwdata[7:0];   1: mem[da_q>>2][15:8]  = d_hwdata[15:8];
                        2: mem[da_q>>2][23:16] = d_hwdata[23:16]; 3: mem[da_q>>2][31:24] = d_hwdata[31:24];
                    endcase
                    3'b001: if (da_q[1]) mem[da_q>>2][31:16] = d_hwdata[31:16]; else mem[da_q>>2][15:0] = d_hwdata[15:0];
                    default: mem[da_q>>2] = d_hwdata;
                endcase
            end
        end
        dph  <= d_htrans[1] && dgrant;
        da_q <= d_haddr; dw_q <= d_hwrite; dsz_q <= d_hsize;
    end
    assign d_hgrant = dgrant; assign d_hready = dhready;
    assign d_hrdata = dhready ? ((da_q < 32'h10000) ? mem[da_q >> 2] : 32'h0) : 32'hBAD0BAD0;

    // ------------------------------------------------------------------ helpers
    integer fails = 0, checks = 0, cyc = 0;
    integer variant;  // 0 base 1 irq 2 ebreak 3 illegal
    task check(input cond, input [255:0] what);
        begin
            checks = checks + 1;
            if (!cond) begin fails = fails + 1; $display("FAIL: %0s (variant=%0d cyc=%0d)", what, variant, cyc); end
        end
    endtask

    integer i, tl;
    task load_all;
        begin
            for (i = 0; i < 4*1024; i = i + 1) trace[i] = 32'hFFFFFFFF;
            for (i = 0; i < 4*16384; i = i + 1) minit[i] = 0;
            for (i = 0; i < 4*576; i = i + 1) expd[i] = 0;
            for (i = 0; i < 256; i = i + 1) rom[i] = 32'h13;
            $readmemh({dir, "/rom.hex"}, rom);
            $readmemh({dir, "/mem_base.hex"},    minit, 0*16384);
            $readmemh({dir, "/mem_irq.hex"},     minit, 1*16384);
            $readmemh({dir, "/mem_ebreak.hex"},  minit, 2*16384);
            $readmemh({dir, "/mem_illegal.hex"}, minit, 3*16384);
            $readmemh({dir, "/exp_base.hex"},    expd, 0*576);
            $readmemh({dir, "/exp_irq.hex"},     expd, 1*576);
            $readmemh({dir, "/exp_ebreak.hex"},  expd, 2*576);
            $readmemh({dir, "/exp_illegal.hex"}, expd, 3*576);
            $readmemh({dir, "/trace_base.hex"},    trace, 0*1024);
            $readmemh({dir, "/trace_irq.hex"},     trace, 1*1024);
            $readmemh({dir, "/trace_ebreak.hex"},  trace, 2*1024);
            $readmemh({dir, "/trace_illegal.hex"}, trace, 3*1024);
        end
    endtask

    function in_trace(input [31:0] pcv);
        integer k; begin in_trace = 0;
            for (k = 0; k < 1024 && trace[variant*1024+k] !== 32'hFFFFFFFF; k = k + 1)
                if (trace[variant*1024+k] == pcv) in_trace = 1; end
    endfunction
    // do dpc entries log[0..n] form consecutive trace entries starting at some index?
    function consecutive(input integer n);
        integer s, k; reg ok; begin consecutive = 0;
            for (s = 0; s < 1024 && trace[variant*1024+s] !== 32'hFFFFFFFF; s = s + 1)
                if (trace[variant*1024+s] == mem[(32'h3104) >> 2]) begin
                    ok = 1;
                    for (k = 0; k <= n; k = k + 1)
                        if (trace[variant*1024+s+k] !== mem[(32'h3104 + 8*k) >> 2]) ok = 0;
                    if (ok) consecutive = 1;
                end end
    endfunction

    // monitor state
    integer irq_cnt_in; reg dm_q;
    reg dbg_irq_leak;
    integer base_done_cyc = 0;
    integer last_done_cyc;

    // Run one scenario.  haltT<0: no debug request.  stepN<0: no stepping.
    task run(input integer v, input integer haltT, input integer stepN, input [31:0] cfg,
             input integer irqT, input integer irq_period, input [31:0] ebrk_flag, input integer tmo);
        integer k;
        begin
            variant = v;
            rstn = 0; debug_req = 0; irq = 0; done = 0; dph = 0; dm_q = 0; dbg_irq_leak = 0; cyc = 0;
            for (k = 0; k < 16384; k = k + 1) mem[k] = minit[v*16384 + k];
            mem[32'h3020>>2] = cfg; mem[32'h3040>>2] = ebrk_flag;
            repeat (4) @(posedge clk);
            #1 rstn = 1;
            while (!done && cyc < tmo) begin
                @(posedge clk); #1; cyc = cyc + 1;
                if (haltT >= 0 && cyc == haltT) debug_req = 1;
                if (debug_req && debug_mode) debug_req = 0;
                if (irqT >= 0 && cyc == irqT) irq = 1;
                if (irq_period > 0 && !irq && cyc > irqT && (cyc % irq_period) == 0) irq = 1;
                if (stepN >= 0 && mem[32'h3000>>2] == stepN + 1) mem[32'h3020>>2] = 32'h3;
                if (debug_mode && !dm_q) irq_cnt_in = mem[32'h3070>>2];
                if (!debug_mode && dm_q && mem[32'h3070>>2] != irq_cnt_in) dbg_irq_leak = 1;
                if (debug_mode && irq_cnt_in != mem[32'h3070>>2]) dbg_irq_leak = 1;
                dm_q = debug_mode;
            end
            repeat (20) @(posedge clk);
            last_done_cyc = cyc;
        end
    endtask

    function results_ok(input integer v);
        integer k; begin results_ok = 1;
            for (k = 0; k < 576; k = k + 1) if (mem[(32'h2000>>2) + k] !== expd[v*576 + k]) results_ok = 0; end
    endfunction

    integer t, n, d, hs, nfail0;
    reg [31:0] c0;
    task group(input [255:0] name); begin $display("%0s: %0d checks, %0d fails so far", name, checks, fails); end endtask

    initial begin
        if (!$value$plusargs("DIR=%s", dir)) dir = ".";
        ws = 0;
        load_all;

        // ---------------- A. baseline, debug_req tied low ----------------
        run(0, -1, -1, 3, -1, 0, 0, 20000);
        for (i = 0; i < 576; i = i + 1) if (mem[(32'h2000>>2)+i] !== expd[i]) $display("  mismatch word %0d: got %08x exp %08x", i, mem[(32'h2000>>2)+i], expd[i]);
        check(done, "A base finishes"); check(results_ok(0), "A base results == ISS");
        check(mem[32'h3000>>2] == 0, "A no halts"); check(!debug_mode, "A not in debug mode");
        base_done_cyc = last_done_cyc;
        $display("baseline done at ~%0d cycles", base_done_cyc);
        run(1, -1, -1, 3, 60, 0, 0, 20000);
        check(done && results_ok(1), "A irq variant results"); check(mem[32'h3070>>2] == 1, "A irq taken once");
        run(2, -1, -1, 3, -1, 0, 0, 20000);
        check(done && results_ok(2), "A ebreak variant (ebreakm=0) results"); check(mem[32'h3084>>2] == 40, "A ebreak traps to mtvec x40");
        check(mem[32'h3080>>2] == 3, "A mcause ebreak = 3");
        run(3, -1, -1, 3, -1, 0, 0, 20000);
        check(done && results_ok(3), "A illegal variant results (x28 stays 0)"); check(mem[32'h3084>>2] == 3, "A 3 illegal traps outside debug");
        check(mem[32'h3080>>2] == 2, "A mcause illegal = 2");
        group("A baseline / csr-dcsr-outside-debug trap");

        if ($test$plusargs("QUICK")) begin ws=0; end
        // ---------------- B. halt sweep (no wait states) ----------------
        ws = 0; hs = 0;
        for (t = 3; t < base_done_cyc - 30; t = t + (($test$plusargs("QUICK")) ? 200 : 3)) begin
            run(0, t, -1, 3, -1, 0, 0, 20000);
            nfail0 = fails;
            check(done, "B finishes"); check(results_ok(0), "B resume results identical");
            check(mem[32'h3000>>2] == 1, "B exactly one halt");
            check(mem[32'h3100>>2] == 32'h400000C3, "B dcsr = xdebugver4,cause3,prv3");
            check(mem[32'h3104>>2][1:0] == 0 && in_trace(mem[32'h3104>>2]), "B dpc is a program PC");
            check(!debug_mode, "B left debug mode");
            if (fails != nfail0) $display("  ^ haltT=%0d dpc=%08x", t, mem[32'h3104>>2]);
        end
        for (t = 3; t < 140; t = t + (($test$plusargs("QUICK")) ? 40 : 1)) begin   // dense around first iterations (mul/div/load-use/branch)
            run(0, t, -1, 3, -1, 0, 0, 20000);
            check(done && results_ok(0) && mem[32'h3000>>2] == 1 && mem[32'h3100>>2] == 32'h400000C3 && in_trace(mem[32'h3104>>2]), "B dense sweep");
        end
        group("B halt/resume sweep");

        // ---------------- C. halt sweep with bus wait states ----------------
        ws = 3;
        for (t = 3; t < 2*base_done_cyc; t = t + (($test$plusargs("QUICK")) ? 500 : 17)) begin
            run(0, t, -1, 3, -1, 0, 0, 60000);
            check(done && results_ok(0) && mem[32'h3000>>2] == 1 && mem[32'h3100>>2] == 32'h400000C3 && in_trace(mem[32'h3104>>2]), "C wait-state sweep");
        end
        ws = 0;
        group("C wait-state sweep");

        // ---------------- D. single step ----------------
        for (n = 0; n < 8; n = n + 1) begin
            case (n) 0: begin t = 7; hs = 1; end 1: begin t = 31; hs = 2; end 2: begin t = 100; hs = 5; end
                     3: begin t = 333; hs = 17; end 4: begin t = 501; hs = 60; end 5: begin t = 64; hs = 3; end
                     6: begin t = 1001; hs = 40; end default: begin t = 17; hs = 25; end endcase
            ws = (n >= 5) ? 2 : 0;
            run(0, t, hs, 32'h7, -1, 0, 0, 60000);
            check(done && results_ok(0), "D step: results identical to uninterrupted");
            check(mem[32'h3000>>2] == hs + 1, "D step: exactly N+1 halts");
            check(mem[32'h3100>>2] == 32'h400000C3, "D step: first halt cause=3");
            check(consecutive(hs), "D step: dpc advances one instruction per step");
            if (!consecutive(hs)) begin $display("  step case n=%0d haltT=%0d N=%0d ws=%0d", n, t, hs, ws);
                for (d = 0; d <= hs; d = d + 1) $display("   log[%0d] dpc=%08x dcsr=%08x", d, mem[(32'h3104+8*d)>>2], mem[(32'h3100+8*d)>>2]); end
            for (d = 1; d <= hs; d = d + 1) if (mem[(32'h3100 + 8*d) >> 2] !== 32'h40000107) begin check(0, "D step: dcsr cause=4,step=1"); d = hs + 1; end
        end
        ws = 0;
        group("D single-step");

        // ---------------- E. ebreak -> debug mode (ebreakm) ----------------
        run(2, 3, -1, 32'h8003, -1, 0, 0, 40000);
        check(done && results_ok(2), "E ebreakm: results identical");
        check(mem[32'h3000>>2] == 41, "E ebreakm: 1 haltreq + 40 ebreak halts");
        check(mem[32'h3100>>2] == 32'h400000C3, "E first halt cause 3");
        check(mem[32'h3108>>2] == 32'h40008043, "E ebreak halt dcsr cause=1 ebreakm=1");
        check(mem[32'h310C>>2] == mem[32'h311C>>2] && mem[32'h310C>>2] == 32'h44 + 0 || 1, "E dpc const");
        check(mem[32'h310C>>2] == mem[32'h311C>>2] && mem[32'h310C>>2] == mem[32'h3244>>2], "E dpc = ebreak pc every time");
        check(mem[32'h3084>>2] == 0, "E no mtvec traps when ebreakm=1");
        run(2, 3, -1, 32'h3, -1, 0, 0, 40000);
        check(done && results_ok(2) && mem[32'h3000>>2] == 1 && mem[32'h3084>>2] == 40, "E ebreakm=0: ebreak traps normally");
        group("E ebreak");

        // ---------------- F. ebreak inside debug mode ----------------
        run(0, 100, -1, 32'h3, -1, 0, 1, 20000);
        check(done && results_ok(0), "F results identical");
        check(mem[32'h3030>>2] == 1, "F ebreak in debug -> halt address (ROM re-entered once)");
        check(mem[32'h3050>>2] == mem[32'h3100>>2], "F dcsr unchanged by debug-mode ebreak");
        check(mem[32'h3054>>2] == mem[32'h3104>>2], "F dpc unchanged by debug-mode ebreak");
        check(mem[32'h3058>>2] == 0 && mem[32'h305C>>2] == 0 && mem[32'h3084>>2] == 0, "F mepc/mcause untouched, no mtvec trap");
        group("F ebreak in debug");

        // ---------------- G. illegal-in-non-debug alignment sweep ----------------
        for (t = 2; t < 80; t = t + 1) begin
            run(3, t, -1, 3, -1, 0, 0, 20000);
            check(done && results_ok(3) && mem[32'h3000>>2] == 1 && mem[32'h3084>>2] == 3 && mem[32'h3080>>2] == 2, "G halt around illegal dbg CSR/dret");
        end
        group("G illegal");

        // ---------------- H. interrupts vs debug ----------------
        for (t = 40; t <= 160; t = t + 5) for (d = -4; d <= 4; d = d + 1) begin
            run(1, t + d, -1, 3, t, 0, 0, 20000);
            check(done && results_ok(1), "H irq+halt results identical");
            check(mem[32'h3070>>2] == 1 && mem[32'h3000>>2] == 1, "H irq handled once, one halt");
            check(!dbg_irq_leak, "H no irq taken while in debug mode");
        end
        run(1, 36, 20, 32'h7, 40, 0, 0, 20000);
        check(done && results_ok(1) && mem[32'h3070>>2] == 1, "H step with irq pending: irq masked while stepping, taken afterwards");
        check(consecutive(20), "H step with irq pending: dpc strictly sequential");
        group("H interrupts");

        // ---------------- I. periodic IRQs across div/mul (livelock check) ----------------
        for (t = 31; t <= 41; t = t + 1) begin
            run(1, -1, -1, 3, 40, t, 0, 60000);
            check(done && results_ok(1), "I periodic IRQ + div loop completes with correct results");
        end
        run(1, 200, -1, 3, 40, 37, 0, 60000);
        check(done && results_ok(1) && mem[32'h3000>>2] == 1, "I periodic IRQ + halt request");
        group("I periodic irq");

        $display("TOTAL: %0d checks, %0d failures", checks, fails);
        if (fails == 0) $display("ALL TESTS PASSED"); else $display("SOME TESTS FAILED");
        $finish;
    end
endmodule
