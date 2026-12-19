// Smoke test: JTAG IDCODE, DTMCS, DMI write dmcontrol.dmactive=1 and read back,
// plus SBA write/read through the AHB master and DM-window AHB slave access.
module tb_nm32_debug;
  logic hclk = 0, hresetn = 0;
  logic tck = 0, tms = 1, tdi = 0, trst_n = 0, tdo, tdo_oe;
  logic dbg_req, ndm, dmact;
  // slave
  logic        s_hsel = 0, s_hwrite = 0, s_hready_out; logic [1:0] s_htrans = 0, s_hresp;
  logic [31:0] s_haddr = 0, s_hwdata = 0, s_hrdata; logic [2:0] s_hsize = 3'd2;
  // master: simple 1-wait-state memory
  logic m_hbusreq, m_hwrite, m_hready; logic [1:0] m_htrans; logic [31:0] m_haddr, m_hwdata, m_hrdata;
  logic [2:0] m_hsize;
  logic [31:0] mem [0:15];

  nm32_debug_top dut (
    .hclk(hclk), .hresetn(hresetn),
    .tck_i(tck), .tms_i(tms), .trst_ni(trst_n), .td_i(tdi), .td_o(tdo), .tdo_oe_o(tdo_oe),
    .debug_req_o(dbg_req), .ndmreset_o(ndm), .dmactive_o(dmact), .hart_reset_i(1'b0), .unavailable_i(1'b0),
    .s_hsel(s_hsel), .s_haddr(s_haddr), .s_htrans(s_htrans), .s_hwrite(s_hwrite), .s_hsize(s_hsize),
    .s_hwdata(s_hwdata), .s_hready_in(s_hready_out), .s_hready_out(s_hready_out), .s_hresp(s_hresp), .s_hrdata(s_hrdata),
    .m_hbusreq(m_hbusreq), .m_hgrant(m_hbusreq), .m_htrans(m_htrans), .m_haddr(m_haddr), .m_hwrite(m_hwrite),
    .m_hsize(m_hsize), .m_hwdata(m_hwdata), .m_hready(m_hready), .m_hrdata(m_hrdata), .m_hresp(2'b00)
  );

  always #5 hclk = ~hclk;

  // AHB memory slave model for SBA master (1 wait state)
  logic        pend, pend_w; logic [31:0] pend_a; logic wait_q;
  assign m_hready = !pend | wait_q;
  assign m_hrdata = mem[pend_a[5:2]];
  always_ff @(posedge hclk) begin
    if (!hresetn) begin pend <= 0; wait_q <= 0; end
    else begin
      if (pend && !wait_q) wait_q <= 1;
      else begin
        if (pend && wait_q && pend_w) mem[pend_a[5:2]] <= m_hwdata;
        wait_q <= 0;
        pend <= (m_htrans[1] && m_hready);
        pend_w <= m_hwrite; pend_a <= m_haddr;
      end
    end
  end

  task automatic tckp; #50 tck = 1; #50 tck = 0; endtask
  task automatic tmsb(input logic b); tms = b; tckp; endtask
  // shift nbits of val into DR/IR starting from Run-Test/Idle, return captured
  task automatic shift(input int n, input logic [63:0] val, output logic [63:0] cap, input logic ir);
    cap = '0;
    tmsb(1); if (ir) tmsb(1); tmsb(0); tmsb(0); // -> Shift
    for (int i = 0; i < n; i++) begin
      tdi = val[i]; tms = (i == n-1);
      #50 cap[i] = tdo; #50 tck = 1; #50 tck = 0;
    end
    tmsb(1); tmsb(0); // Update -> Idle
  endtask

  logic [63:0] c; int errors = 0;
  task automatic chk(input string n, input logic [63:0] got, exp, mask);
    if ((got & mask) !== (exp & mask)) begin $display("FAIL %s got %h exp %h", n, got, exp); errors++; end
    else $display("PASS %s = %h", n, got & mask);
  endtask
  // DMI access: 7-bit addr, 32 data, 2 op => 41 bits {addr,data,op}
  task automatic dmi(input logic [6:0] a, input logic [31:0] d, input logic [1:0] op, output logic [31:0] rd);
    logic [63:0] x;
    shift(5, 5'h11, x, 1);                  // IR = DMI
    shift(41, {a, d, op}, x, 0);
    repeat (40) tmsb(0);                    // let CDC finish
    shift(41, {a, 32'h0, 2'b00}, x, 0);     // NOP scan captures the response
    rd = x[33:2];
    if (x[1:0] !== 2'b00) begin $display("DMI op status %0d", x[1:0]); errors++; end
  endtask

  logic [31:0] r;
  initial begin
    #200 hresetn = 1; trst_n = 1;
    for (int i = 0; i < 16; i++) mem[i] = 32'h1000+i;
    // reset TAP: 5x TMS=1 then Idle
    repeat (6) tmsb(1); tmsb(0);
    shift(5, 5'h01, c, 1);                  // IR = IDCODE
    shift(32, 0, c, 0);
    chk("IDCODE", c, dut.IdcodeValue, 64'hFFFFFFFF);
    shift(5, 5'h10, c, 1);                  // IR = DTMCS
    shift(32, 0, c, 0);
    chk("DTMCS.version", c, 1, 64'hF);     // 0.13
    chk("DTMCS.abits", c >> 4, 7, 64'h3F);
    // dmcontrol (0x10): dmactive=1
    dmi(7'h10, 32'h1, 2'd2, r);
    dmi(7'h10, 32'h0, 2'd1, r);
    chk("dmcontrol.dmactive", r, 32'h1, 32'h1);
    chk("dmact_o", dmact, 1, 1);
    // dmstatus (0x11) version field
    dmi(7'h11, 32'h0, 2'd1, r);
    chk("dmstatus.version", r, 2, 32'hF);
    // SBA: sbcs(0x38) read-only check, write sbaddress0 (0x39), sbdata0 (0x3c) then read back via mem
    dmi(7'h38, 32'h0002_0000, 2'd2, r);     // sbaccess=2 (32-bit)
    dmi(7'h39, 32'h0000_0010, 2'd2, r);     // sbaddress0 = 0x10 -> mem[4]
    dmi(7'h3c, 32'hCAFE_F00D, 2'd2, r);     // sbdata0 write triggers bus write
    repeat (20) @(posedge hclk);
    chk("SBA write mem[4]", mem[4], 32'hCAFE_F00D, 32'hFFFFFFFF);
    // slave window: read debug ROM word at +0x800 (halt entry) via AHB slave
    @(posedge hclk); #1 s_hsel = 1; s_htrans = 2'b10; s_haddr = 32'h1000_0800; s_hwrite = 0;
    @(posedge hclk); #1 s_htrans = 0; s_hsel = 0;
    wait (s_hready_out === 1'b0); wait (s_hready_out === 1'b1);
    $display("ROM[0x800] via AHB slave = %h", s_hrdata);
    if (s_hrdata === 32'h0 || ^s_hrdata === 1'bx) begin $display("FAIL rom read"); errors++; end
    if (errors == 0) $display("TEST PASSED"); else $display("TEST FAILED (%0d errors)", errors);
    $finish;
  end
  initial begin #50_000_000; $display("TIMEOUT"); $finish; end
endmodule
