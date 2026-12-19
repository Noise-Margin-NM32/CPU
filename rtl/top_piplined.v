`timescale 1ns/1ps
`default_nettype wire

module top_piplined #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32,
    parameter [31:0] RESET_PC = 32'h00000000,
    // RISC-V Debug Spec 0.13 (pulp riscv-dbg): HaltAddress = DM base + 0x800,
    // ExceptionAddress = DM base + 0x810 (one-scratch debug ROM variant).
    // NM32 DM base = 0x1000_0000 (see debug/rtl/nm32_debug_top.sv).
    parameter [31:0] DM_BASE      = 32'h1000_0000,
    parameter [31:0] DM_HALT_ADDR = DM_BASE + 32'h800,
    parameter [31:0] DM_EXC_ADDR  = DM_BASE + 32'h810
)(
    input  wire                   clk,
    input  wire                   rstn,

    // =========================================================================
    // Instruction Port (AHB-Lite Master - Read Only)
    // =========================================================================
    output wire [1:0]             instr_htrans,
    output wire [ADDR_WIDTH-1:0]  instr_haddr,
    output wire                   instr_hwrite,  // Tied to 1'b0
    output wire [2:0]             instr_hsize,   // Tied to 3'b010
    output wire [DATA_WIDTH-1:0]  instr_hwdata,  // Tied to 32'h0
    input  wire                   instr_hready,
    input  wire [DATA_WIDTH-1:0]  instr_hrdata,
    input  wire                   instr_hresp,

    // =========================================================================
    // Data Port (AHB Master)
    // =========================================================================
    output reg                    data_hbusreq,
    output reg  [1:0]             data_htrans,
    output reg  [ADDR_WIDTH-1:0]  data_haddr,
    output reg                    data_hwrite,
    output reg  [2:0]             data_hsize,
    output reg  [DATA_WIDTH-1:0]  data_hwdata,
    input  wire                   data_hgrant,
    input  wire                   data_hready,
    input  wire [DATA_WIDTH-1:0]  data_hrdata,
    input  wire                   data_hresp,

    // =========================================================================
    // Interrupt Interface (Connected to clic_ahb.irq_valid_o)
    // =========================================================================
    input  wire                   irq_external_i,

    // =========================================================================
    // Debug Interface (riscv-dbg debug module). Tie debug_req_i low if unused.
    // =========================================================================
    input  wire                   debug_req_i,
    output wire                   debug_mode_o
);

    // Static AHB-Lite Instruction Port Tie-offs
    assign instr_hwrite = 1'b0;
    assign instr_hsize  = 3'b010; // 32-bit instruction word
    assign instr_hwdata = 32'h00000000;

    // =========================================================================
    // Stage 1: IF (Instruction Fetch)
    // =========================================================================
    wire [31:0] pc;
    wire [31:0] branch_target;
    wire        branch_taken;
    wire        jump;

    wire        pc_enable;
    wire        if_id_enable;
    wire        ex_mem_enable;
    wire        insert_bubble;
    wire        freeze_all;
    wire        stall_stage1_2;
    wire        stall_load_use;
    wire        trap_redirect;
    wire        halt_enter;
    wire [31:0] trap_target;

    program_counter #(
        .RESET_PC(RESET_PC)
    ) pc_inst (
        .clk(clk),
        .rstn(rstn),
        .en(pc_enable),
        .jump(branch_taken || jump),
        .d_in(branch_target),
        .trap_jump(trap_redirect),
        .trap_target(trap_target),
        .halt(!pc_enable),
        .pc(pc)
    );

    assign instr_haddr = pc;

    // Instruction Fetch Tracking & Skid Buffer
    reg [31:0] fetch_pc;
    reg        fetch_valid;
    reg [31:0] skid_instr;
    reg [31:0] skid_pc;
    reg        skid_valid;

    assign instr_htrans = (!rstn) ? 2'b00 :
                          (stall_stage1_2 && skid_valid) ? 2'b00 : 2'b10;

    // IF/ID Pipeline Register
    reg [31:0] if_id_pc;
    reg [31:0] if_id_instr;
    reg        if_id_valid;   // 1 = real fetched instruction, 0 = bubble/flush NOP

    // Any I-bus wait state holds the PC (SoC fix).
    wire stall_imem = !instr_hready;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            fetch_pc     <= RESET_PC;
            fetch_valid  <= 1'b0;
            skid_instr   <= 32'h00000013;
            skid_pc      <= RESET_PC;
            skid_valid   <= 1'b0;
            if_id_pc     <= RESET_PC;
            if_id_instr  <= 32'h00000013; // NOP (ADDI x0, x0, 0)
            if_id_valid  <= 1'b0;
        end else if (instr_hready) begin
            if (trap_redirect) begin
                if_id_instr <= 32'h00000013; // Flush pipeline on trap or MRET
                if_id_pc    <= trap_target;
                if_id_valid <= 1'b0;
                fetch_pc    <= trap_target;
                fetch_valid <= 1'b0;
                skid_valid  <= 1'b0;
            end else if (!stall_stage1_2) begin
                if (branch_taken || jump) begin
                    if_id_instr <= 32'h00000013; // Flush wrong-path instruction to NOP
                    if_id_pc    <= branch_target;
                    if_id_valid <= 1'b0;
                    fetch_pc    <= branch_target;
                    fetch_valid <= 1'b0;
                    skid_valid  <= 1'b0;
                end else if (skid_valid) begin
                    // Consume skid buffer
                    if_id_instr <= skid_instr;
                    if_id_pc    <= skid_pc;
                    if_id_valid <= 1'b1;
                    skid_valid  <= 1'b0;
                    fetch_pc    <= pc;
                    fetch_valid <= 1'b1;
                end else if (if_id_enable) begin
                    if (fetch_valid) begin
                        if_id_instr <= instr_hrdata;
                        if_id_pc    <= fetch_pc;
                        if_id_valid <= 1'b1;
                    end else begin
                        if_id_instr <= 32'h00000013;
                        if_id_pc    <= pc;
                        if_id_valid <= 1'b0;
                    end
                    fetch_pc    <= pc;
                    fetch_valid <= 1'b1;
                end
            end else begin
                // Pipeline is frozen (e.g. data bus transfer or ALU stall)
                if (fetch_valid && !skid_valid) begin
                    skid_instr  <= instr_hrdata;
                    skid_pc     <= fetch_pc;
                    skid_valid  <= 1'b1;
                    fetch_valid <= 1'b0;
                end
            end
        end
    end

    // =========================================================================
    // Stage 2: ID/EX (Decode, Register Read, Fast ALU & Multi-Unit Issue)
    // =========================================================================
    wire [4:0]  reg_sel_a;
    wire [4:0]  reg_sel_b;
    wire        en_write;
    wire [4:0]  write_reg;
    wire [4:0]  alu_op;
    wire        write_en;
    wire [19:0] imm;
    wire        alu_en;
    wire [3:0]  instr_type;
    wire [2:0]  load_size;
    wire        csr_en;
    wire        csr_we;
    wire [2:0]  csr_op;
    wire        csr_imm_en;
    wire [11:0] csr_addr;
    wire        is_ecall;
    wire        is_ebreak;
    wire        is_mret;
    wire        is_dret;
    wire        illegal_instr_cu;

    control_unit cu (
        .instr(if_id_instr),
        .reg_sel_a(reg_sel_a),
        .reg_sel_b(reg_sel_b),
        .en_write(en_write),
        .write_reg(write_reg),
        .alu_op(alu_op),
        .write_en(write_en),
        .imm(imm),
        .alu_en(alu_en),
        .instr_type(instr_type),
        .load_size(load_size),
        .csr_en(csr_en),
        .csr_we(csr_we),
        .csr_op(csr_op),
        .csr_imm_en(csr_imm_en),
        .csr_addr(csr_addr),
        .is_ecall(is_ecall),
        .is_ebreak(is_ebreak),
        .is_mret(is_mret),
        .is_dret(is_dret),
        .illegal_instr(illegal_instr_cu)
    );

    // Register File & Stage 3 Writeback Connections
    reg  [31:0] ex_mem_alu_result;
    reg  [31:0] ex_mem_write_data;
    reg  [4:0]  ex_mem_write_reg;
    reg         ex_mem_en_write;
    reg         ex_mem_write_en;
    reg  [3:0]  ex_mem_instr_type;
    reg  [2:0]  ex_mem_load_size;

    wire [31:0] write_back_data;
    wire [31:0] read_data1;
    wire [31:0] read_data2;

    register_file reg_file (
        .clk(clk),
        .rstn(rstn),
        .en_write(ex_mem_en_write && !freeze_all),
        .write_reg(ex_mem_write_reg),
        .write_data(write_back_data),
        .read_reg1(reg_sel_a),
        .read_reg2(reg_sel_b),
        .read_data1(read_data1),
        .read_data2(read_data2)
    );

    // Operand Forwarding from Stage 3 (MEM/WB) to Stage 2 (ID/EX)
    wire forward_a = ex_mem_en_write && (ex_mem_write_reg != 5'd0) && (ex_mem_write_reg == reg_sel_a);
    wire forward_b = ex_mem_en_write && (ex_mem_write_reg != 5'd0) && (ex_mem_write_reg == reg_sel_b);

    wire [31:0] fwd_data_a = forward_a ? write_back_data : read_data1;
    wire [31:0] fwd_data_b = forward_b ? write_back_data : read_data2;

    // ALU Input Operand Multiplexing
    wire [31:0] alu_A = (instr_type == 4'b0110) ? if_id_pc : // AUIPC: PC + imm
                        (instr_type == 4'b1000) ? if_id_pc : // JAL: PC + 4 (return address)
                        (instr_type == 4'b1001) ? if_id_pc : // JALR: PC + 4 (return address)
                        fwd_data_a;

    wire [31:0] alu_B = (instr_type == 4'b0000) ? fwd_data_b :                                  // R-type
                        (instr_type == 4'b0001) ? {{12{imm[19]}}, imm} :                        // IL-type
                        (instr_type == 4'b0010) ? {{12{imm[19]}}, imm} :                        // IA-type
                        (instr_type == 4'b0011) ? {{12{imm[19]}}, imm} :                        // S-type
                        (instr_type == 4'b0100) ? fwd_data_b :                                  // B-type (for comparison)
                        (instr_type == 4'b0110) ? {imm, 12'h000} :                              // AUIPC
                        (instr_type == 4'b0111) ? {imm, 12'h000} :                              // LUI
                        (instr_type == 4'b1000) ? 32'h00000004 :                                // JAL (computes PC+4)
                        (instr_type == 4'b1001) ? 32'h00000004 : 32'h00000000;                  // JALR (computes PC+4)

    // ALU Subsystem Wrapper
    wire [31:0] alu_result;
    wire        carry;
    wire        zero_flag;
    wire        slt_result;
    wire        sltu_result;
    wire        alu_busy;
    wire        alu_done;
    wire        alu_inflight;
    wire [1:0]  active_unit;

    // Issue to the ALU only when stage 2 can actually issue (SoC fix).
    // (!halt_enter: a debug halt at the very first cycle of a mul/div cancels its issue)
    wire alu_issue_en = alu_en && !freeze_all && !stall_load_use && !stall_imem && !halt_enter;

    alu alu_unit (
        .clk(clk),
        .rstn(rstn),
        .alu_en(alu_issue_en),
        .A(alu_A),
        .B(alu_B),
        .alu_op(alu_op),
        .result(alu_result),
        .carry(carry),
        .zero_flag(zero_flag),
        .slt_result(slt_result),
        .sltu_result(sltu_result),
        .alu_busy(alu_busy),
        .alu_done(alu_done),
        .alu_inflight(alu_inflight),
        .active_unit(active_unit)
    );

    // Branch & Jump Condition Evaluation (Stage 2)
    wire branch_condition_met = (load_size == 3'b000) ? zero_flag :     // BEQ
                                (load_size == 3'b001) ? !zero_flag :    // BNE
                                (load_size == 3'b010) ? slt_result :    // BLT
                                (load_size == 3'b011) ? !slt_result :   // BGE
                                (load_size == 3'b100) ? sltu_result :   // BLTU
                                (load_size == 3'b101) ? !sltu_result :  // BGEU
                                1'b0;

    assign branch_taken = (instr_type == 4'b0100) && branch_condition_met;
    assign jump         = (instr_type == 4'b1000) || (instr_type == 4'b1001); // JAL / JALR

    assign branch_target = (instr_type == 4'b1001) ? ((fwd_data_a + {{12{imm[19]}}, imm}) & ~32'd1) : // JALR: (rs1 + imm) & ~1
                           (instr_type == 4'b1000) ? (if_id_pc + {{11{imm[19]}}, imm, 1'b0}) :        // JAL: PC + imm
                           (instr_type == 4'b0100) ? (if_id_pc + {{12{imm[19]}}, imm}) :               // Branch: PC + imm
                           (pc + 4);

    // =========================================================================
    // CSR Unit & Trap / Interrupt Controller (CLIC External IRQ + MRET)
    // =========================================================================
    wire [31:0] csr_rdata;
    wire        mstatus_mie;
    wire        mie_meie;
    wire [31:0] mtvec_out;
    wire [31:0] mepc_out;

    wire        debug_mode;
    wire        dcsr_step;
    wire        dcsr_ebreakm;
    wire [31:0] dpc_out;

    // The cycle a multi-cycle mul/div completes (alu_busy already 0) must not be
    // interrupted: the result would be discarded and the op re-issued (livelock).
    wire alu_finishing   = alu_done && (active_unit != 2'b00);
    wire trap_safe_stall = freeze_all || stall_alu_busy || stall_imem || alu_finishing;

    // Debug-spec CSRs (0x7B0-0x7B3) and DRET are only legal in debug mode.
    wire dbg_csr_illegal = csr_en && (csr_addr[11:2] == 10'b0111_1011_00) && !debug_mode;
    wire dret_illegal    = is_dret && !debug_mode;
    wire illegal_instr   = illegal_instr_cu || dbg_csr_illegal || dret_illegal;
    wire sync_trap       = is_ecall || is_ebreak || illegal_instr;

    // ---- Debug entry (halt) -------------------------------------------------
    // Single-step: after one instruction has committed with dcsr.step=1 outside
    // debug mode, halt at the next instruction boundary (cause = 4).
    wire step_en = dcsr_step && !debug_mode;
    reg  step_done;
    wire ebreak_to_dbg = is_ebreak && dcsr_ebreakm && !debug_mode;
    // Halt does not need to wait for alu_busy in the op's first cycle (it is cancelled
    // via alu_issue_en); it only waits for an op that is already in flight.
    wire halt_safe_stall = freeze_all || stall_imem || alu_inflight;
    assign halt_enter  = !halt_safe_stall && !debug_mode &&
                         (ebreak_to_dbg || debug_req_i || (step_en && step_done));
    wire [2:0] halt_cause = ebreak_to_dbg ? 3'd1 :
                            debug_req_i   ? 3'd3 : 3'd4;

    // ---- Normal machine-mode traps (suppressed in debug mode / single-step) --
    wire ext_irq_take    = mstatus_mie && mie_meie && irq_external_i && !debug_mode && !step_en;

    wire trap_enter      = !trap_safe_stall && !debug_mode && !halt_enter && (ext_irq_take || sync_trap);
    // In debug mode every exception/ebreak just jumps to the DM exception address
    wire dbg_exc_enter   = !trap_safe_stall && debug_mode && sync_trap;
    wire mret_exec       = !trap_safe_stall && !halt_enter && !ext_irq_take && is_mret;
    wire dret_exec       = !trap_safe_stall && debug_mode && is_dret;
    assign trap_redirect = trap_enter || mret_exec || halt_enter || dbg_exc_enter || dret_exec;

    assign debug_mode_o  = debug_mode;

    // One instruction counted as retired for single-step
    wire step_commit = if_id_valid && !halt_enter && (trap_redirect || !stall_stage1_2);
    always @(posedge clk or negedge rstn) begin
        if (!rstn)                     step_done <= 1'b0;
        else if (halt_enter)           step_done <= 1'b0;
        else if (step_en && step_commit) step_done <= 1'b1;
    end

    wire [31:0] trap_cause = ext_irq_take ? 32'h8000_000B :
                             is_ecall     ? 32'd11 :
                             is_ebreak    ? 32'd3 :
                                            32'd2;

    wire [31:0] trap_val   = (illegal_instr && !ext_irq_take) ? if_id_instr : 32'h0000_0000;

    // Debug spec: an ebreak executed in Debug Mode (end of abstract command / progbuf)
    // returns to the debug ROM (HaltAddress) without side effects; any other exception
    // in Debug Mode goes to the exception address.
    wire dbg_ebreak_only   = is_ebreak && !is_ecall && !illegal_instr;
    assign trap_target     = halt_enter    ? DM_HALT_ADDR :
                             dbg_exc_enter ? (dbg_ebreak_only ? DM_HALT_ADDR : DM_EXC_ADDR) :
                             dret_exec     ? dpc_out :
                             mret_exec     ? mepc_out :
                             (ext_irq_take && (mtvec_out[1:0] == 2'b01)) ? ({mtvec_out[31:2], 2'b00} + 32'd44) :
                                                                           {mtvec_out[31:2], 2'b00};

    wire [31:0] csr_wdata  = csr_imm_en ? {27'b0, if_id_instr[19:15]} : fwd_data_a;

    csr_unit csr_inst (
        .clk(clk),
        .rstn(rstn),
        .csr_en(csr_en && !stall_stage1_2 && !trap_redirect),
        .csr_we(csr_we),
        .csr_op(csr_op),
        .csr_addr(csr_addr),
        .csr_wdata(csr_wdata),
        .csr_rdata(csr_rdata),
        .irq_external_i(irq_external_i),
        .trap_enter(trap_enter),
        .trap_pc(if_id_pc),
        .trap_cause(trap_cause),
        .trap_val(trap_val),
        .mret_exec(mret_exec),
        .mstatus_mie(mstatus_mie),
        .mie_meie(mie_meie),
        .mtvec_out(mtvec_out),
        .mepc_out(mepc_out),
        .dbg_enter(halt_enter),
        .dbg_cause(halt_cause),
        .dbg_pc(if_id_pc),
        .dret_exec(dret_exec),
        .debug_mode(debug_mode),
        .dcsr_step(dcsr_step),
        .dcsr_ebreakm(dcsr_ebreakm),
        .dpc_out(dpc_out)
    );

    // =========================================================================
    // Hazard Detection, Scoreboard & Stall Control
    // =========================================================================
    wire stall_alu_busy = alu_busy;

    // Load-Use Hazard: Instruction in Stage 2 depends on a Load currently in Stage 3
    assign stall_load_use = (ex_mem_instr_type == 4'b0001) && (ex_mem_write_reg != 5'd0) &&
                          ((ex_mem_write_reg == reg_sel_a) || (ex_mem_write_reg == reg_sel_b));

    wire stall_dmem;

    assign freeze_all     = stall_dmem;
    assign stall_stage1_2 = freeze_all || stall_alu_busy || stall_load_use || stall_imem;
    assign insert_bubble  = stall_alu_busy || stall_load_use || stall_imem || trap_redirect;

    assign pc_enable      = !stall_stage1_2;
    assign if_id_enable   = !stall_stage1_2;
    assign ex_mem_enable  = !freeze_all;

    // EX/MEM Pipeline Register (Stage 2 -> Stage 3)
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            ex_mem_alu_result <= 32'h00000000;
            ex_mem_write_data <= 32'h00000000;
            ex_mem_write_reg  <= 5'd0;
            ex_mem_en_write   <= 1'b0;
            ex_mem_write_en   <= 1'b0;
            ex_mem_instr_type <= 4'd0;
            ex_mem_load_size  <= 3'd0;
        end else if (freeze_all) begin
            // Hold Stage 3 registers during memory wait-state
        end else if (insert_bubble) begin
            // Inject NOP Bubble into Stage 3 to prevent data corruption
            ex_mem_alu_result <= 32'h00000000;
            ex_mem_write_data <= 32'h00000000;
            ex_mem_write_reg  <= 5'd0;
            ex_mem_en_write   <= 1'b0;
            ex_mem_write_en   <= 1'b0;
            ex_mem_instr_type <= 4'd0;
            ex_mem_load_size  <= 3'd0;
        end else begin
            // Normal advance from Stage 2 to Stage 3
            ex_mem_alu_result <= csr_en ? csr_rdata : alu_result;
            ex_mem_write_data <= fwd_data_b; // Store data (forwarded)
            ex_mem_write_reg  <= write_reg;
            ex_mem_en_write   <= en_write;
            ex_mem_write_en   <= write_en;
            ex_mem_instr_type <= instr_type;
            ex_mem_load_size  <= load_size;
        end
    end

    // =========================================================================
    // Stage 3: MEM/WB (Memory Access & Writeback) with AHB Master FSM
    // =========================================================================
    localparam D_IDLE = 1'b0;
    localparam D_DATA = 1'b1;

    reg d_state;

    wire dmem_req = (ex_mem_instr_type == 4'b0001) || ex_mem_write_en;
    wire [31:0] mem_addr = ex_mem_alu_result;

    // Sub-word formatting for HWDATA (byte/halfword replication across bus lanes)
    wire [31:0] formatted_write_data =
        (ex_mem_load_size == 3'b000) ? {4{ex_mem_write_data[7:0]}} :   // SB
        (ex_mem_load_size == 3'b001) ? {2{ex_mem_write_data[15:0]}} :  // SH
        ex_mem_write_data;                                              // SW

    // Transfer size calculation from RISC-V load/store size
    reg [2:0] calc_hsize;
    always @(*) begin
        case (ex_mem_load_size)
            3'b000:  calc_hsize = 3'b000; // Byte
            3'b001:  calc_hsize = 3'b001; // Halfword
            3'b010:  calc_hsize = 3'b010; // Word
            3'b011:  calc_hsize = 3'b000; // Byte unsigned
            3'b100:  calc_hsize = 3'b001; // Halfword unsigned
            default: calc_hsize = 3'b010;
        endcase
    end

    // Combinational AHB Master Outputs
    always @(*) begin
        if (d_state == D_IDLE) begin
            if (dmem_req) begin
                data_hbusreq = 1'b1;
                data_htrans  = 2'b10; // NONSEQ Address Phase
                data_haddr   = mem_addr;
                data_hwrite  = ex_mem_write_en;
                data_hsize   = calc_hsize;
                data_hwdata  = formatted_write_data;
            end else begin
                data_hbusreq = 1'b0;
                data_htrans  = 2'b00; // IDLE
                data_haddr   = 32'h00000000;
                data_hwrite  = 1'b0;
                data_hsize   = 3'b010;
                data_hwdata  = 32'h00000000;
            end
        end else begin // D_DATA
            data_hbusreq = 1'b0;
            data_htrans  = 2'b00; // IDLE
            data_haddr   = mem_addr;
            data_hwrite  = ex_mem_write_en;
            data_hsize   = calc_hsize;
            data_hwdata  = formatted_write_data;
        end
    end

    // Pipeline stall for Data Port:
    // When in D_IDLE, dmem_req requires freezing Stage 3 for the upcoming Data Phase.
    // When in D_DATA, wait states from slave (!data_hready) extend the freeze.
    assign stall_dmem = (d_state == D_IDLE) ? dmem_req : !data_hready;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            d_state <= D_IDLE;
        end else begin
            case (d_state)
                D_IDLE: begin
                    if (dmem_req && data_hgrant && data_hready) begin
                        // Address phase accepted this cycle -> proceed to Data Phase next cycle
                        d_state <= D_DATA;
                    end
                end
                D_DATA: begin
                    if (data_hready) begin
                        // Data phase completed
                        d_state <= D_IDLE;
                    end
                end
            endcase
        end
    end

    // Sub-word Load Alignment & Sign Extension from HRDATA
    wire [31:0] shifted_data_out = data_hrdata >> (8 * mem_addr[1:0]);

    wire [31:0] aligned_load_data =
        (ex_mem_load_size == 3'b000) ? {{24{shifted_data_out[7]}}, shifted_data_out[7:0]} :   // LB
        (ex_mem_load_size == 3'b001) ? {{16{shifted_data_out[15]}}, shifted_data_out[15:0]} : // LH
        (ex_mem_load_size == 3'b010) ? shifted_data_out :                                      // LW
        (ex_mem_load_size == 3'b011) ? {24'h000000, shifted_data_out[7:0]} :                  // LBU
        (ex_mem_load_size == 3'b100) ? {16'h0000, shifted_data_out[15:0]} :                   // LHU
        shifted_data_out;

    // Writeback Data Selection
    assign write_back_data = (ex_mem_instr_type == 4'b0001) ? aligned_load_data : ex_mem_alu_result;

endmodule