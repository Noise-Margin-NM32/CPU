`timescale 1ns/1ps
`default_nettype wire

module csr_unit (
    input  wire        clk,
    input  wire        rstn,

    // CSR Instruction Interface (Stage 2: ID/EX)
    input  wire        csr_en,
    input  wire        csr_we,
    input  wire [2:0]  csr_op,      // funct3: 001=RW, 010=RS, 011=RC, 101=RWI, 110=RSI, 111=RCI
    input  wire [11:0] csr_addr,
    input  wire [31:0] csr_wdata,
    output reg  [31:0] csr_rdata,

    // External Interrupt Input (from clic_ahb.irq_valid_o)
    input  wire        irq_external_i,

    // Trap & MRET Control
    input  wire        trap_enter,
    input  wire [31:0] trap_pc,
    input  wire [31:0] trap_cause,
    input  wire [31:0] trap_val,
    input  wire        mret_exec,

    // Status & Target Outputs
    output wire        mstatus_mie,
    output wire        mie_meie,
    output wire [31:0] mtvec_out,
    output wire [31:0] mepc_out
);

    // CSR Addresses
    localparam [11:0] CSR_MSTATUS  = 12'h300;
    localparam [11:0] CSR_MISA     = 12'h301;
    localparam [11:0] CSR_MIE      = 12'h304;
    localparam [11:0] CSR_MTVEC    = 12'h305;
    localparam [11:0] CSR_MSCRATCH = 12'h340;
    localparam [11:0] CSR_MEPC     = 12'h341;
    localparam [11:0] CSR_MCAUSE   = 12'h342;
    localparam [11:0] CSR_MTVAL    = 12'h343;
    localparam [11:0] CSR_MIP      = 12'h344;
    localparam [11:0] CSR_MHARTID  = 12'hF14;

    // Machine CSR Storage
    reg        mstatus_mie_q;
    reg        mstatus_mpie_q;
    reg        mie_meie_q;
    reg [31:0] mtvec_q;
    reg [31:0] mscratch_q;
    reg [31:0] mepc_q;
    reg [31:0] mcause_q;
    reg [31:0] mtval_q;

    wire [31:0] mstatus_val = {19'b0, 2'b11, 3'b0, mstatus_mpie_q, 3'b0, mstatus_mie_q, 3'b0};
    wire [31:0] misa_val    = 32'h4000_1100; // RV32IM
    wire [31:0] mie_val     = {20'b0, mie_meie_q, 11'b0};
    wire [31:0] mip_val     = {20'b0, irq_external_i, 11'b0};

    assign mstatus_mie = mstatus_mie_q;
    assign mie_meie    = mie_meie_q;
    assign mtvec_out   = mtvec_q;
    assign mepc_out    = mepc_q;

    // Combinational CSR Read
    always @(*) begin
        case (csr_addr)
            CSR_MSTATUS:  csr_rdata = mstatus_val;
            CSR_MISA:     csr_rdata = misa_val;
            CSR_MIE:      csr_rdata = mie_val;
            CSR_MTVEC:    csr_rdata = mtvec_q;
            CSR_MSCRATCH: csr_rdata = mscratch_q;
            CSR_MEPC:     csr_rdata = mepc_q;
            CSR_MCAUSE:   csr_rdata = mcause_q;
            CSR_MTVAL:    csr_rdata = mtval_q;
            CSR_MIP:      csr_rdata = mip_val;
            CSR_MHARTID:  csr_rdata = 32'h0000_0000;
            default:      csr_rdata = 32'h0000_0000;
        endcase
    end

    // Compute Next CSR Value for Write / Set / Clear
    reg [31:0] csr_next_val;
    always @(*) begin
        case (csr_op[1:0])
            2'b01:   csr_next_val = csr_wdata;               // CSRRW / CSRRWI
            2'b10:   csr_next_val = csr_rdata | csr_wdata;   // CSRRS / CSRRSI
            2'b11:   csr_next_val = csr_rdata & ~csr_wdata;  // CSRRC / CSRRCI
            default: csr_next_val = csr_rdata;
        endcase
    end

    // Synchronous CSR Updates
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            mstatus_mie_q  <= 1'b0;
            mstatus_mpie_q <= 1'b0;
            mie_meie_q     <= 1'b0;
            mtvec_q        <= 32'h0000_0000;
            mscratch_q     <= 32'h0000_0000;
            mepc_q         <= 32'h0000_0000;
            mcause_q       <= 32'h0000_0000;
            mtval_q        <= 32'h0000_0000;
        end else if (trap_enter) begin
            mstatus_mpie_q <= mstatus_mie_q;
            mstatus_mie_q  <= 1'b0;
            mepc_q         <= {trap_pc[31:2], 2'b00};
            mcause_q       <= trap_cause;
            mtval_q        <= trap_val;
        end else if (mret_exec) begin
            mstatus_mie_q  <= mstatus_mpie_q;
            mstatus_mpie_q <= 1'b1;
        end else if (csr_en && csr_we) begin
            case (csr_addr)
                CSR_MSTATUS: begin
                    mstatus_mie_q  <= csr_next_val[3];
                    mstatus_mpie_q <= csr_next_val[7];
                end
                CSR_MIE: begin
                    mie_meie_q <= csr_next_val[11];
                end
                CSR_MTVEC: begin
                    // Support Direct (00) and Vectored (01) modes
                    mtvec_q <= {csr_next_val[31:2], 1'b0, csr_next_val[0]};
                end
                CSR_MSCRATCH: begin
                    mscratch_q <= csr_next_val;
                end
                CSR_MEPC: begin
                    mepc_q <= {csr_next_val[31:2], 2'b00};
                end
                CSR_MCAUSE: begin
                    mcause_q <= csr_next_val;
                end
                CSR_MTVAL: begin
                    mtval_q <= csr_next_val;
                end
                default: ; // Read-only or unimplemented CSRs ignore writes
            endcase
        end
    end

endmodule
