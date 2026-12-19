// NM32 SoC glue (new code, not upstream): pulp riscv-dbg Debug Module (spec 0.13)
// + JTAG DTM, an AHB-Lite slave exposing the DM debug ROM/progbuf/data window
// (4 KB at DmBaseAddress) and an AHB master for System Bus Access.
module nm32_debug_top #(
  parameter logic [31:0] DmBaseAddress = 32'h1000_0000,
  // PLACEHOLDER - real IDCODE (version/part/JEDEC manufacturer) assigned later; change only this parameter.
  // 32'h0000_0001 = version 0, part 0, manufacturer 0 (unassigned); bit 0 = 1 as IEEE 1149.1 requires.
  parameter logic [31:0] IdcodeValue   = 32'h0000_0001
) (
  input  logic        hclk,
  input  logic        hresetn,       // async, active low (PoR-type reset)

  // JTAG
  input  logic        tck_i,
  input  logic        tms_i,
  input  logic        trst_ni,
  input  logic        td_i,
  output logic        td_o,
  output logic        tdo_oe_o,

  // to core / SoC
  output logic        debug_req_o,   // level interrupt to core: enter debug mode
  output logic        ndmreset_o,    // non-debug-module reset request
  output logic        dmactive_o,
  input  logic        hart_reset_i,  // tie 0 if unused
  input  logic        unavailable_i, // tie 0

  // AHB-Lite slave: DM memory window (core fetches ROM / progbuf, writes halted/going/resuming)
  input  logic        s_hsel,
  input  logic [31:0] s_haddr,
  input  logic [1:0]  s_htrans,
  input  logic        s_hwrite,
  input  logic [2:0]  s_hsize,
  input  logic [31:0] s_hwdata,
  input  logic        s_hready_in,
  output logic        s_hready_out,
  output logic [1:0]  s_hresp,
  output logic [31:0] s_hrdata,

  // AHB master: System Bus Access
  output logic        m_hbusreq,
  input  logic        m_hgrant,
  output logic [1:0]  m_htrans,
  output logic [31:0] m_haddr,
  output logic        m_hwrite,
  output logic [2:0]  m_hsize,
  output logic [31:0] m_hwdata,
  input  logic        m_hready,
  input  logic [31:0] m_hrdata,
  input  logic [1:0]  m_hresp
);
  // ---------------- DTM <-> DM ----------------
  dm::dmi_req_t  dmi_req;
  dm::dmi_resp_t dmi_resp;
  logic dmi_rst_n, dmi_req_valid, dmi_req_ready, dmi_resp_valid, dmi_resp_ready;

  dmi_jtag #(.IdcodeValue(IdcodeValue)) i_dmi_jtag (
    .clk_i(hclk), .rst_ni(hresetn), .testmode_i(1'b0),
    .dmi_rst_no(dmi_rst_n),
    .dmi_req_o(dmi_req), .dmi_req_valid_o(dmi_req_valid), .dmi_req_ready_i(dmi_req_ready),
    .dmi_resp_i(dmi_resp), .dmi_resp_ready_o(dmi_resp_ready), .dmi_resp_valid_i(dmi_resp_valid),
    .tck_i, .tms_i, .trst_ni, .td_i, .td_o, .tdo_oe_o
  );

  // ---------------- DM slave (memory window) ----------------
  logic        sl_req, sl_we;
  logic [31:0] sl_addr, sl_wdata, sl_rdata;
  logic [3:0]  sl_be;

  // ---------------- SBA ----------------
  logic        sba_req, sba_we, sba_gnt, sba_rvalid, sba_rerr;
  logic [31:0] sba_addr, sba_wdata, sba_rdata;
  logic [3:0]  sba_be;

  dm::hartinfo_t hartinfo;
  always_comb begin
    hartinfo            = '0;
    hartinfo.nscratch   = 4'd2;
    hartinfo.dataaccess = 1'b1;
    hartinfo.datasize   = 4'(dm::DataCount);
    hartinfo.dataaddr   = dm::DataAddr;
  end

  dm_top #(
    .NrHarts(1), .BusWidth(32), .DmBaseAddress(DmBaseAddress),
    .SelectableHarts(1'b1), .ReadByteEnable(1)
  ) i_dm_top (
    .clk_i(hclk), .rst_ni(hresetn),
    .next_dm_addr_i(32'h0), .testmode_i(1'b0),
    .ndmreset_o, .hart_reset_i, .dmactive_o, .debug_req_o,
    .unavailable_i, .hartinfo_i(hartinfo),
    .slave_req_i(sl_req), .slave_we_i(sl_we), .slave_addr_i(sl_addr),
    .slave_be_i(sl_be), .slave_wdata_i(sl_wdata), .slave_rdata_o(sl_rdata),
    .master_req_o(sba_req), .master_add_o(sba_addr), .master_we_o(sba_we),
    .master_wdata_o(sba_wdata), .master_be_o(sba_be), .master_gnt_i(sba_gnt),
    .master_r_valid_i(sba_rvalid), .master_r_err_i(sba_rerr),
    .master_r_other_err_i(1'b0), .master_r_rdata_i(sba_rdata),
    .dmi_rst_ni(dmi_rst_n),
    .dmi_req_valid_i(dmi_req_valid), .dmi_req_ready_o(dmi_req_ready), .dmi_req_i(dmi_req),
    .dmi_resp_valid_o(dmi_resp_valid), .dmi_resp_ready_i(dmi_resp_ready), .dmi_resp_o(dmi_resp)
  );

  dm_sba_ahb_master i_sba_ahb (
    .hclk, .hresetn,
    .sba_req_i(sba_req), .sba_addr_i(sba_addr), .sba_we_i(sba_we),
    .sba_wdata_i(sba_wdata), .sba_be_i(sba_be), .sba_gnt_o(sba_gnt),
    .sba_rvalid_o(sba_rvalid), .sba_rerr_o(sba_rerr), .sba_rdata_o(sba_rdata),
    .hbusreq(m_hbusreq), .hgrant(m_hgrant), .htrans(m_htrans), .haddr(m_haddr),
    .hwrite(m_hwrite), .hsize(m_hsize), .hwdata(m_hwdata),
    .hready(m_hready), .hrdata(m_hrdata), .hresp(m_hresp)
  );

  // ---------------- AHB slave -> dm_mem req/rdata ----------------
  // Address phase captured; data phase cycle 1: req pulse (hready_out=0);
  // cycle 2: dm_mem's registered rdata valid, hready_out=1.
  typedef enum logic [1:0] {SL_IDLE, SL_REQ, SL_RSP} sl_state_e;
  sl_state_e sl_state_q;
  logic [31:0] a_addr_q;
  logic        a_we_q;
  logic [2:0]  a_size_q;

  wire accept = s_hsel & s_htrans[1] & s_hready_in;

  logic [3:0] be_c;
  always_comb begin
    unique case (a_size_q)
      3'd0:    be_c = 4'b0001 << a_addr_q[1:0];
      3'd1:    be_c = a_addr_q[1] ? 4'b1100 : 4'b0011;
      default: be_c = 4'b1111;
    endcase
  end

  assign sl_req       = (sl_state_q == SL_REQ);
  assign sl_we        = a_we_q;
  assign sl_addr      = a_addr_q;
  assign sl_be        = be_c;
  assign sl_wdata     = s_hwdata;
  assign s_hready_out = (sl_state_q != SL_REQ);
  assign s_hresp      = 2'b00;
  assign s_hrdata     = sl_rdata;

  always_ff @(posedge hclk or negedge hresetn) begin
    if (!hresetn) begin
      sl_state_q <= SL_IDLE;
      a_addr_q <= '0; a_we_q <= 1'b0; a_size_q <= 3'd2;
    end else begin
      if (accept) begin
        a_addr_q <= s_haddr; a_we_q <= s_hwrite; a_size_q <= s_hsize;
      end
      unique case (sl_state_q)
        SL_IDLE: if (accept) sl_state_q <= SL_REQ;
        SL_REQ:  sl_state_q <= SL_RSP;
        SL_RSP:  sl_state_q <= accept ? SL_REQ : SL_IDLE;
        default: sl_state_q <= SL_IDLE;
      endcase
    end
  end
endmodule
