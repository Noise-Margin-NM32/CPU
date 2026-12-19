// NM32 SoC glue (new code, not upstream).
// Converts the riscv-dbg dm_top SBA master port (req/gnt/rvalid, OBI-like)
// into an AHB-Lite master using the NM32 arbiter master-port convention
// (hbusreq/hgrant, htrans NONSEQ held until hgrant&&hready, hwdata in data phase).
module dm_sba_ahb_master (
  input  logic        hclk,
  input  logic        hresetn,

  // dm_top SBA master side
  input  logic        sba_req_i,
  input  logic [31:0] sba_addr_i,
  input  logic        sba_we_i,
  input  logic [31:0] sba_wdata_i,
  input  logic [3:0]  sba_be_i,
  output logic        sba_gnt_o,
  output logic        sba_rvalid_o,
  output logic        sba_rerr_o,
  output logic [31:0] sba_rdata_o,

  // NM32 AHB master port
  output logic        hbusreq,
  input  logic        hgrant,
  output logic [1:0]  htrans,
  output logic [31:0] haddr,
  output logic        hwrite,
  output logic [2:0]  hsize,
  output logic [31:0] hwdata,
  input  logic        hready,
  input  logic [31:0] hrdata,
  input  logic [1:0]  hresp
);
  typedef enum logic {S_ADDR, S_DATA} state_e;
  state_e state_q;
  logic [31:0] wdata_q;

  // transfer size from byte enables: 1 byte -> 0, 2 bytes -> 1, 4 bytes -> 2
  logic [2:0] size_c;
  always_comb begin
    unique case (sba_be_i)
      4'b0001, 4'b0010, 4'b0100, 4'b1000: size_c = 3'd0;
      4'b0011, 4'b1100:                    size_c = 3'd1;
      default:                             size_c = 3'd2;
    endcase
  end

  wire addr_phase = (state_q == S_ADDR);

  assign hbusreq   = addr_phase & sba_req_i;
  assign htrans    = (addr_phase & sba_req_i) ? 2'b10 : 2'b00;
  assign haddr     = addr_phase ? sba_addr_i : 32'h0;
  assign hwrite    = addr_phase & sba_we_i;
  assign hsize     = addr_phase ? size_c : 3'd2;
  assign hwdata    = (state_q == S_DATA) ? wdata_q : 32'h0;

  assign sba_gnt_o    = addr_phase & sba_req_i & hgrant & hready;
  assign sba_rvalid_o = (state_q == S_DATA) & hready;
  assign sba_rdata_o  = hrdata;
  assign sba_rerr_o   = (state_q == S_DATA) & hready & (|hresp);

  always_ff @(posedge hclk or negedge hresetn) begin
    if (!hresetn) begin
      state_q <= S_ADDR;
      wdata_q <= '0;
    end else begin
      unique case (state_q)
        S_ADDR: if (sba_gnt_o) begin
          state_q <= S_DATA;
          wdata_q <= sba_wdata_i;
        end
        S_DATA: if (hready) state_q <= S_ADDR;
      endcase
    end
  end
endmodule
