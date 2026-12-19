// NM32 SoC glue (new code, not upstream).
// Two AHB-Lite slave ports (I = instruction bus, D = data bus) in front of the
// single AHB slave port of nm32_debug_top. Each port captures its address phase
// and stalls (hreadyout=0) until the shared engine has served it. At most one
// request per port is outstanding, so the fixed D>I priority cannot starve.
// The I port is read-only (hwrite ignored). Port hready_in is that bus's global HREADY.
module dm_ahb_dualport (
  input  logic        hclk,
  input  logic        hresetn,

  input  logic        i_hsel, input logic [31:0] i_haddr, input logic [1:0] i_htrans,
  input  logic [2:0]  i_hsize, input logic i_hready_in,
  output logic        i_hreadyout, output logic [31:0] i_hrdata, output logic [1:0] i_hresp,

  input  logic        d_hsel, input logic [31:0] d_haddr, input logic [1:0] d_htrans,
  input  logic        d_hwrite, input logic [2:0] d_hsize, input logic [31:0] d_hwdata,
  input  logic        d_hready_in,
  output logic        d_hreadyout, output logic [31:0] d_hrdata, output logic [1:0] d_hresp,

  // to nm32_debug_top s_*
  output logic        s_hsel, output logic [31:0] s_haddr, output logic [1:0] s_htrans,
  output logic        s_hwrite, output logic [2:0] s_hsize, output logic [31:0] s_hwdata,
  output logic        s_hready_in,
  input  logic        s_hready_out, input logic [31:0] s_hrdata
);
  wire acc_i = i_hsel & i_htrans[1] & i_hready_in;
  wire acc_d = d_hsel & d_htrans[1] & d_hready_in;

  logic pend_i, pend_d, first_d;
  logic [31:0] a_i, a_d, wd_q;
  logic [2:0]  sz_i, sz_d;
  logic        we_d;

  typedef enum logic {E_IDLE, E_WAIT} st_e;
  st_e st;
  logic own_d;                       // 1 = engine serving D port

  wire issue_d = (st == E_IDLE) & pend_d;
  wire issue_i = (st == E_IDLE) & ~pend_d & pend_i;
  wire done    = (st == E_WAIT) & s_hready_out;
  wire done_d  = done & own_d;
  wire done_i  = done & ~own_d;

  // D write data is valid in the first data-phase cycle; capture it there
  wire [31:0] wd_now = first_d ? d_hwdata : wd_q;

  assign s_hsel      = issue_d | issue_i;
  assign s_htrans    = s_hsel ? 2'b10 : 2'b00;
  assign s_haddr     = issue_d ? a_d  : a_i;
  assign s_hwrite    = issue_d ? we_d : 1'b0;
  assign s_hsize     = issue_d ? sz_d : sz_i;
  assign s_hready_in = 1'b1;
  assign s_hwdata    = wd_now;

  assign d_hreadyout = ~pend_d | done_d;
  assign i_hreadyout = ~pend_i | done_i;
  assign d_hrdata    = s_hrdata;
  assign i_hrdata    = s_hrdata;
  assign d_hresp     = 2'b00;
  assign i_hresp     = 2'b00;

  always_ff @(posedge hclk or negedge hresetn) begin
    if (!hresetn) begin
      pend_i <= 0; pend_d <= 0; first_d <= 0; st <= E_IDLE; own_d <= 0;
      a_i <= '0; a_d <= '0; sz_i <= 3'd2; sz_d <= 3'd2; we_d <= 0; wd_q <= '0;
    end else begin
      first_d <= acc_d;
      if (first_d) wd_q <= d_hwdata;
      if (acc_i) begin a_i <= i_haddr; sz_i <= i_hsize; end
      if (acc_d) begin a_d <= d_haddr; sz_d <= d_hsize; we_d <= d_hwrite; end
      pend_i <= acc_i | (pend_i & ~done_i);
      pend_d <= acc_d | (pend_d & ~done_d);
      unique case (st)
        E_IDLE: if (s_hsel) begin st <= E_WAIT; own_d <= issue_d; end
        E_WAIT: if (s_hready_out) st <= E_IDLE;
      endcase
    end
  end
endmodule
