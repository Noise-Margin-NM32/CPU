`timescale 1ns/1ps
module top_tb();
    reg clk, rstn;
    reg test_status [1:53];
    string test_names [1:53];
    
    integer idx;
    initial begin
        test_names[1]  = "ADD";
        test_names[2]  = "SUB";
        test_names[3]  = "SLL";
        test_names[4]  = "SLT";
        test_names[5]  = "SLTU";
        test_names[6]  = "XOR";
        test_names[7]  = "SRL";
        test_names[8]  = "SRA";
        test_names[9]  = "OR";
        test_names[10] = "AND";
        test_names[11] = "ADDI";
        test_names[12] = "SLLI";
        test_names[13] = "SLTI";
        test_names[14] = "XORI";
        test_names[15] = "SRLI";
        test_names[16] = "SRAI";
        test_names[17] = "ORI";
        test_names[18] = "ANDI";
        test_names[19] = "LB";
        test_names[20] = "LH";
        test_names[21] = "LW";
        test_names[22] = "LBU";
        test_names[23] = "LHU";
        test_names[24] = "SW";
        test_names[25] = "SH";
        test_names[26] = "SB";
        test_names[27] = "BEQ Not Taken";
        test_names[28] = "BEQ Taken";
        test_names[29] = "BNE Taken";
        test_names[30] = "BLT Taken";
        test_names[31] = "BGE Taken";
        test_names[32] = "BLTU Not Taken";
        test_names[33] = "BGEU Taken";
        test_names[34] = "LUI";
        test_names[35] = "AUIPC";
        test_names[36] = "JAL";
        test_names[37] = "JALR";
        test_names[38] = "MUL";
        test_names[39] = "MULH";
        test_names[40] = "MULHSU";
        test_names[41] = "MULHU";
        test_names[42] = "DIV";
        test_names[43] = "DIVU";
        test_names[44] = "REM";
        test_names[45] = "REMU";
        test_names[46] = "CSRRW";
        test_names[47] = "CSRRS";
        test_names[48] = "CSRRC";
        test_names[49] = "CSRRWI";
        test_names[50] = "CSRRSI";
        test_names[51] = "CSRRCI";
        test_names[52] = "ECALL + MRET";
        test_names[53] = "CLIC AHB Interrupt";
        
        for (idx = 1; idx <= 53; idx = idx + 1) begin
            test_status[idx] = 1'b0;
        end
    end

    integer passed_tests = 0;
    integer failed_tests = 0;

    // AHB-Lite Instruction Master Wires
    wire [1:0]  instr_htrans;
    wire [31:0] instr_haddr;
    wire        instr_hwrite;
    wire [2:0]  instr_hsize;
    wire [31:0] instr_hwdata;
    wire        instr_hready;
    wire [31:0] instr_hrdata;
    wire        instr_hresp;

    // AHB Data Master Wires
    wire        data_hbusreq;
    wire [1:0]  data_htrans;
    wire [31:0] data_haddr;
    wire        data_hwrite;
    wire [2:0]  data_hsize;
    wire [31:0] data_hwdata;
    wire        data_hgrant = 1'b1; // Default granted
    wire        data_hready;
    wire [31:0] data_hrdata;
    wire        data_hresp;

    // CLIC Signals & AHB Decoder
    reg  [15:0] clic_intr_src;
    wire        clic_irq_valid;
    wire [3:0]  clic_irq_id;
    wire [2:0]  clic_irq_level;

    wire        clic_sel = (data_haddr[31:12] == 20'h70000);
    reg         clic_sel_d;
    wire        mem_hready, clic_hready;
    wire [31:0] mem_hrdata, clic_hrdata;
    wire        mem_hresp,  clic_hresp;

    always @(posedge clk or negedge rstn) begin
        if (!rstn)
            clic_sel_d <= 1'b0;
        else if (data_hready)
            clic_sel_d <= clic_sel && (data_htrans == 2'b10);
    end

    assign data_hready = clic_sel_d ? clic_hready : mem_hready;
    assign data_hrdata = clic_sel_d ? clic_hrdata : mem_hrdata;
    assign data_hresp  = clic_sel_d ? clic_hresp  : mem_hresp;

    top_piplined uut (
        .clk(clk),
        .rstn(rstn),
        .instr_htrans(instr_htrans),
        .instr_haddr(instr_haddr),
        .instr_hwrite(instr_hwrite),
        .instr_hsize(instr_hsize),
        .instr_hwdata(instr_hwdata),
        .instr_hready(instr_hready),
        .instr_hrdata(instr_hrdata),
        .instr_hresp(instr_hresp),
        .data_hbusreq(data_hbusreq),
        .data_htrans(data_htrans),
        .data_haddr(data_haddr),
        .data_hwrite(data_hwrite),
        .data_hsize(data_hsize),
        .data_hwdata(data_hwdata),
        .data_hgrant(data_hgrant),
        .data_hready(data_hready),
        .data_hrdata(data_hrdata),
        .data_hresp(data_hresp),
        .irq_external_i(clic_irq_valid)
    );

    instruction_mem ROM (
        .HCLK(clk),
        .HRESETn(rstn),
        .HADDR(instr_haddr),
        .HTRANS(instr_htrans),
        .HWRITE(instr_hwrite),
        .HSIZE(instr_hsize),
        .HWDATA(instr_hwdata),
        .HREADY(instr_hready),
        .HREADYOUT(instr_hready),
        .HRDATA(instr_hrdata),
        .HRESP(instr_hresp)
    );

    data_mem mem (
        .HCLK(clk),
        .HRESETn(rstn),
        .HADDR(data_haddr),
        .HTRANS(clic_sel ? 2'b00 : data_htrans),
        .HWRITE(data_hwrite),
        .HSIZE(data_hsize),
        .HWDATA(data_hwdata),
        .HREADY(data_hready),
        .HREADYOUT(mem_hready),
        .HRDATA(mem_hrdata),
        .HRESP(mem_hresp)
    );

    clic_ahb clic_inst (
        .hclk(clk),
        .hresetn(rstn),
        .hsel_i(clic_sel),
        .haddr_i(data_haddr),
        .htrans_i(data_htrans),
        .hwrite_i(data_hwrite),
        .hsize_i(data_hsize),
        .hwdata_i(data_hwdata),
        .hready_o(clic_hready),
        .hrdata_o(clic_hrdata),
        .hresp_o(clic_hresp),
        .intr_src_i(clic_intr_src),
        .irq_valid_o(clic_irq_valid),
        .irq_id_o(clic_irq_id),
        .irq_level_o(clic_irq_level)
    );

    always #5 clk = ~clk;
	
    // Register snapshot storage for Phase 1
    reg [31:0] reg_snap [1:31];

    initial begin
        clk = 0; rstn = 0; clic_intr_src = 16'h0000;
        repeat(1) @(negedge clk);
        rstn = 1; // Release reset
        #1;

        // Initialize registers
        uut.reg_file.registers[1] = 32'h00000005; // x1 = 5
        uut.reg_file.registers[2] = 32'h00000003; // x2 = 3
        uut.reg_file.registers[3] = 32'h00000007; // x3 = 7
        uut.reg_file.registers[4] = 32'hFFFFFFFE; // x4 = -2
        uut.reg_file.registers[5] = 32'hFFFFFFFB; // x5 = -5

        mem.ram[17] = 32'hA5A5A5A5; // Initial value at addr 17
        mem.ram[18] = 32'h5A5A5A5A; // Initial value at addr 18
        mem.ram[19] = 32'h12345678; // Initial value at addr 19
        mem.ram[10] = 32'h89ABCDEF; // Initialize data memory at addr 10 for Load tests

        // Tests 1-10: R-type Arithmetic & Logical
        ROM.rom[0] = 32'h00208333; // add x6, x1, x2
        ROM.rom[1] = 32'h402083B3; // sub x7, x1, x2
        ROM.rom[2] = 32'h00209433; // sll x8, x1, x2
        ROM.rom[3] = 32'h002224B3; // slt x9, x4, x2
        ROM.rom[4] = 32'h0020B533; // sltu x10, x1, x2
        ROM.rom[5] = 32'h0020c5b3; // xor x11, x1, x2
        ROM.rom[6] = 32'h0020d633; // srl x12, x1, x2
        ROM.rom[7] = 32'h402256B3; // sra x13, x4, x2
        ROM.rom[8] = 32'h0020E733; // or x14, x1, x2
        ROM.rom[9] = 32'h0020F7B3; // and x15, x1, x2

        // Tests 11-18: IA-Type (Immediate Arithmetic)
        ROM.rom[10] = 32'h00A08813; // addi x16, x1, 10    (5 + 10 = 15)
        ROM.rom[11] = 32'h00209893; // slli x17, x1, 2     (5 << 2 = 20)
        ROM.rom[12] = 32'h00A0A913; // slti x18, x1, 10    (5 < 10 = 1)
        ROM.rom[13] = 32'h00F0C993; // xori x19, x1, 15    (5 ^ 15 = 10)
        ROM.rom[14] = 32'h0010DA13; // srli x20, x1, 1     (5 >> 1 = 2)
        ROM.rom[15] = 32'h40125A93; // srai x21, x4, 1     (-2 >> 1 = -1)
        ROM.rom[16] = 32'h0080EB13; // ori x22, x1, 8      (5 | 8 = 13)
        ROM.rom[17] = 32'h0040FB93; // andi x23, x1, 4     (5 & 4 = 4)

        // Tests 19-23: IL-Type (Load)
        ROM.rom[18] = 32'h02308C03; // lb x24, 35(x1)
        ROM.rom[19] = 32'h02309C83; // lh x25, 35(x1)
        ROM.rom[20] = 32'h0230AD03; // lw x26, 35(x1)
        ROM.rom[21] = 32'h0230CD83; // lbu x27, 35(x1)
        ROM.rom[22] = 32'h0230DE03; // lhu x28, 35(x1)

        // Tests 24-26: S-Type (Store)
        ROM.rom[23] = 32'h0230AFA3; // sw x3, 63(x1) -> RAM[17] = 7
        ROM.rom[24] = 32'h043091A3; // sh x3, 67(x1) -> RAM[18][15:0] = 7
        ROM.rom[25] = 32'h043083A3; // sb x3, 71(x1) -> RAM[19][7:0] = 7

        // Test 27: BEQ Not Taken
        ROM.rom[26] = 32'h00208663; // beq x1, x2, 12 (Not Taken, PC goes to 27)
        ROM.rom[27] = 32'h00A00F13; // addi x30, x0, 10 (executed, x30 = 10)
        ROM.rom[28] = 32'h00000013; // nop
        ROM.rom[29] = 32'h00000013; // nop

        // Setup x29 = 5 for Test 28
        uut.reg_file.registers[29] = 32'h00000005;

        // Test 28: BEQ Taken
        ROM.rom[30] = 32'h01D08863; // beq x1, x29, 16 (Taken, PC goes to index 34)
        ROM.rom[31] = 32'h01400F93; // addi x31, x0, 20 (should be skipped)
        ROM.rom[32] = 32'h00000013; // nop
        ROM.rom[33] = 32'h00000013; // nop
        ROM.rom[34] = 32'h01E00F93; // addi x31, x0, 30 (executed, x31 = 30)

        // Test 29: BNE Taken
        ROM.rom[35] = 32'h00209863; // bne x1, x2, 16 (Taken, PC goes to index 39)
        ROM.rom[36] = 32'h02800093; // addi x1, x0, 40 (should be skipped)
        ROM.rom[37] = 32'h00000013; // nop
        ROM.rom[38] = 32'h00000013; // nop
        ROM.rom[39] = 32'h03200093; // addi x1, x0, 50 (executed, x1 = 50)

        // Test 30: BLT Taken
        ROM.rom[40] = 32'h0042C863; // blt x5, x4, 16 (Taken, PC goes to index 44)
        ROM.rom[41] = 32'h04600113; // addi x2, x0, 70 (should be skipped)
        ROM.rom[42] = 32'h00000013; // nop
        ROM.rom[43] = 32'h00000013; // nop
        ROM.rom[44] = 32'h03C00113; // addi x2, x0, 60 (executed, x2 = 60)

        // Test 31: BGE Taken
        ROM.rom[45] = 32'h0052D863; // bge x4, x5, 16 (Taken, PC goes to index 49)
        ROM.rom[46] = 32'h05A00193; // addi x3, x0, 90 (should be skipped)
        ROM.rom[47] = 32'h00000013; // nop
        ROM.rom[48] = 32'h00000013; // nop
        ROM.rom[49] = 32'h05000193; // addi x3, x0, 80 (executed, x3 = 80)

        // Test 32: BLTU Not Taken
        ROM.rom[50] = 32'h00126863; // bltu x4, x1, 16 (Not Taken, PC goes to 51)
        ROM.rom[51] = 32'h06400213; // addi x4, x0, 100 (executed, x4 = 100)
        ROM.rom[52] = 32'h00000013; // nop
        ROM.rom[53] = 32'h00000013; // nop
        ROM.rom[54] = 32'h06E00E93; // addi x29, x0, 110 (skipped)

        // Test 33: BGEU Taken
        ROM.rom[55] = 32'h00127863; // bgeu x4, x1, 16 (Taken, PC goes to index 59)
        ROM.rom[56] = 32'h08200293; // addi x5, x0, 130 (should be skipped)
        ROM.rom[57] = 32'h00000013; // nop
        ROM.rom[58] = 32'h00000013; // nop
        ROM.rom[59] = 32'h07800293; // addi x5, x0, 120 (executed, x5 = 120)

        // Test 34: LUI
        ROM.rom[60] = 32'h12345EB7; // lui x29, 32'h12345
        ROM.rom[61] = 32'h05D02823; // sw x29, 80(x0) (stores LUI result at RAM[20])

        // Test 35: AUIPC
        ROM.rom[62] = 32'h22222E97; // auipc x29, 32'h22222 (PC=248 -> 0x222220F8)
        ROM.rom[63] = 32'h07D02023; // sw x29, 96(x0) (stores AUIPC result at RAM[24])

        // Test 36: JAL
        ROM.rom[64] = 32'h12000EEF; // jal x29, 288 (jumps to index 136, link=0x104)
        ROM.rom[65] = 32'h09D02823; // sw x29, 144(x0) (stores to RAM[36] - skipped!)
        ROM.rom[136] = 32'h07D02823; // sw x29, 112(x0) (stores JAL return address 0x104 at RAM[28])

        // Test 37: JALR
        ROM.rom[137] = 32'h11c00E93; // addi x29, x0, 284
        ROM.rom[138] = 32'h004E8EE7; // jalr x29, x29, 4 (jumps to target 288=index 72, link=0x22C)
        ROM.rom[139] = 32'h0BD02023; // sw x29, 160(x0) (stores to RAM[40] - skipped!)

        // Target of JALR: index 72 (PC=288)
        ROM.rom[72] = 32'h09D02023; // sw x29, 128(x0) (stores JALR return address 0x22C at RAM[32])

        // ===== M-Extension Instructions =====
        // Starting at index 73 (PC=292): Setup registers, then run M-extension
        ROM.rom[73] = 32'h00700093; // addi x1, x0, 7
        ROM.rom[74] = 32'h00300113; // addi x2, x0, 3
        ROM.rom[75] = 32'hFFB00193; // addi x3, x0, -5
        ROM.rom[76] = 32'hFFD00213; // addi x4, x0, -3

        // Test 38: MUL x5, x1, x2 -> 7 * 3 = 21 (0x15)
        ROM.rom[77] = 32'h022082B3;

        // Test 39: MULH x6, x3, x4 -> (-5) * (-3) = 15, upper 32 = 0x0
        ROM.rom[78] = 32'h02419333;

        // Test 40: MULHSU x7, x3, x2 -> (-5) * 3 = -15, upper 32 = 0xFFFFFFFF
        ROM.rom[79] = 32'h0221A3B3;

        // Test 41: MULHU x8, x1, x2 -> 7 * 3 = 21, upper 32 = 0x0
        ROM.rom[80] = 32'h0220B433;

        // Test 42: DIV x9, x3, x2 -> (-5) / 3 = -1 (0xFFFFFFFF)
        ROM.rom[81] = 32'h0221C4B3;

        // Test 43: DIVU x10, x1, x2 -> 7 / 3 = 2
        ROM.rom[82] = 32'h0220D533;

        // Test 44: REM x11, x3, x2 -> (-5) % 3 = -2 (0xFFFFFFFE)
        ROM.rom[83] = 32'h0221E5B3;

        // Test 45: REMU x12, x1, x2 -> 7 % 3 = 1
        ROM.rom[84] = 32'h0220F633;

        // ===== CSR, Trap & CLIC Interrupt Tests (Tests 46-53) =====
        // Starting at index 85 (PC = 0x154). Note: x1 = 7, x2 = 3.
        ROM.rom[85]  = 32'h340096F3; // csrrw  x13, mscratch, x1  (x13=0, mscratch=7)
        ROM.rom[86]  = 32'h34011773; // csrrw  x14, mscratch, x2  (x14=7, mscratch=3)
        ROM.rom[87]  = 32'h3400A7F3; // csrrs  x15, mscratch, x1  (x15=3, mscratch=7)
        ROM.rom[88]  = 32'h34013873; // csrrc  x16, mscratch, x2  (x16=7, mscratch=4)
        ROM.rom[89]  = 32'h3407D8F3; // csrrwi x17, mscratch, 15  (x17=4, mscratch=15)
        ROM.rom[90]  = 32'h34086973; // csrrsi x18, mscratch, 16  (x18=15, mscratch=31)
        ROM.rom[91]  = 32'h3402F9F3; // csrrci x19, mscratch, 5   (x19=31, mscratch=26)

        // Test 52: ECALL + MRET (mtvec = 0x200 = ROM.rom[128])
        ROM.rom[92]  = 32'h20000A13; // addi   x20, x0, 0x200
        ROM.rom[93]  = 32'h305A1073; // csrrw  x0, mtvec, x20
        ROM.rom[94]  = 32'h00000073; // ecall
        ROM.rom[95]  = 32'h12345AB7; // lui    x21, 0x12345
        ROM.rom[96]  = 32'h678A8A93; // addi   x21, x21, 0x678 (x21 = 0x12345678)

        // Test 53: CLIC AHB Interrupt (mtvec = 0x300 = ROM.rom[192])
        ROM.rom[97]  = 32'h30000C13; // addi   x24, x0, 0x300
        ROM.rom[98]  = 32'h305C1073; // csrrw  x0, mtvec, x24
        ROM.rom[99]  = 32'h70000C37; // lui    x24, 0x70000
        ROM.rom[100] = 32'h00500D93; // addi   x27, x0, 5
        ROM.rom[101] = 32'h01BC2623; // sw     x27, 0x0C(x24)  (PRIO[3] = 5)
        ROM.rom[102] = 32'h00800D93; // addi   x27, x0, 8
        ROM.rom[103] = 32'h09BC2223; // sw     x27, 0x84(x24)  (IE = 1<<3)
        ROM.rom[104] = 32'h00200D93; // addi   x27, x0, 2
        ROM.rom[105] = 32'h09BC2423; // sw     x27, 0x88(x24)  (THRESHOLD = 2)
        ROM.rom[106] = 32'h00001DB7; // lui    x27, 0x1
        ROM.rom[107] = 32'h800D8D93; // addi   x27, x27, -2048 (x27 = 0x800 = MEIE)
        ROM.rom[108] = 32'h304DA073; // csrrs  x0, mie, x27
        ROM.rom[109] = 32'h30046073; // csrrsi x0, mstatus, 8  (MIE = 1)
        ROM.rom[110] = 32'h00000C93; // addi   x25, x0, 0
        // wait_irq @ index 111 (PC = 0x1BC):
        ROM.rom[111] = 32'h000C8063; // beq    x25, x0, 0      (wait_irq)
        ROM.rom[112] = 32'hBEEF0D37; // lui    x26, 0xBEEF0
        ROM.rom[113] = 32'h001D0D13; // addi   x26, x26, 1     (x26 = 0xBEEF0001)
        // Halt @ index 114
        ROM.rom[114] = 32'h0000006F; // j .

        // ECALL Handler @ 0x200 (ROM.rom[128..132])
        ROM.rom[128] = 32'h34202A73; // csrrs  x20, mcause, x0
        ROM.rom[129] = 32'h34102E73; // csrrs  x28, mepc, x0
        ROM.rom[130] = 32'h004E0E13; // addi   x28, x28, 4
        ROM.rom[131] = 32'h341E1073; // csrrw  x0, mepc, x28
        ROM.rom[132] = 32'h30200073; // mret

        // CLIC ISR @ 0x300 (ROM.rom[192..196])
        ROM.rom[192] = 32'h34202B73; // csrrs  x22, mcause, x0
        ROM.rom[193] = 32'h080C2B83; // lw     x23, 0x80(x24)  (read IP)
        ROM.rom[194] = 32'h080C2023; // sw     x0,  0x80(x24)  (clear IP)
        ROM.rom[195] = 32'h00100C93; // addi   x25, x0, 1
        ROM.rom[196] = 32'h30200073; // mret

        // Wait until Phase 1 instructions (up to JALR at PC=288) execute
        wait(uut.pc == 32'd292);
        @(negedge clk);
        // Take snapshot of registers before M-extension modifies them
        for (idx = 1; idx <= 31; idx = idx + 1) begin
            reg_snap[idx] = uut.reg_file.registers[idx];
        end

        // Wait until M-extension, CSR, and ECALL tests reach wait_irq (PC = 0x1BC)
        #3000;
        // Pulse CLIC source 3 for 2 cycles
        @(negedge clk);
        clic_intr_src = 16'h0008;
        repeat(2) @(negedge clk);
        clic_intr_src = 16'h0000;

        // Wait for CLIC ISR + MRET + post-ISR instruction to complete
        #500;

        $display("====================");
        $display("Begin Verification");
        $display("====================");

        // Test 1: ADD
        if (reg_snap[6] == 32'h00000008) begin
            $display("Test 1 Passed: ADD");
            passed_tests = passed_tests + 1;
            test_status[1] = 1'b1;
        end else begin
            $display("Test 1 Failed: ADD");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000008, Got: 0x%h", reg_snap[6]);
        $display("--------------------");

        // Test 2: SUB
        if (reg_snap[7] == 32'h00000002) begin
            $display("Test 2 Passed: SUB");
            passed_tests = passed_tests + 1;
            test_status[2] = 1'b1;
        end else begin
            $display("Test 2 Failed: SUB");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000002, Got: 0x%h", reg_snap[7]);
        $display("--------------------");

        // Test 3: SLL
        if (reg_snap[8] == 32'h00000028) begin
            $display("Test 3 Passed: SLL");
            passed_tests = passed_tests + 1;
            test_status[3] = 1'b1;
        end else begin
            $display("Test 3 Failed: SLL");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000028, Got: 0x%h", reg_snap[8]);
        $display("--------------------");

        // Test 4: SLT
        if (reg_snap[9] == 32'h00000001) begin
            $display("Test 4 Passed: SLT");
            passed_tests = passed_tests + 1;
            test_status[4] = 1'b1;
        end else begin
            $display("Test 4 Failed: SLT");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000001, Got: 0x%h", reg_snap[9]);
        $display("--------------------");

        // Test 5: SLTU
        if (reg_snap[10] == 32'h00000000) begin
            $display("Test 5 Passed: SLTU");
            passed_tests = passed_tests + 1;
            test_status[5] = 1'b1;
        end else begin
            $display("Test 5 Failed: SLTU");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000000, Got: 0x%h", reg_snap[10]);
        $display("--------------------");

        // Test 6: XOR
        if (reg_snap[11] == 32'h00000006) begin
            $display("Test 6 Passed: XOR");
            passed_tests = passed_tests + 1;
            test_status[6] = 1'b1;
        end else begin
            $display("Test 6 Failed: XOR");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000006, Got: 0x%h", reg_snap[11]);
        $display("--------------------");

        // Test 7: SRL
        if (reg_snap[12] == 32'h00000000) begin
            $display("Test 7 Passed: SRL");
            passed_tests = passed_tests + 1;
            test_status[7] = 1'b1;
        end else begin
            $display("Test 7 Failed: SRL");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000000, Got: 0x%h", reg_snap[12]);
        $display("--------------------");

        // Test 8: SRA
        if (reg_snap[13] == 32'hFFFFFFFF) begin
            $display("Test 8 Passed: SRA");
            passed_tests = passed_tests + 1;
            test_status[8] = 1'b1;
        end else begin
            $display("Test 8 Failed: SRA");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0xFFFFFFFF, Got: 0x%h", reg_snap[13]);
        $display("--------------------");

        // Test 9: OR
        if (reg_snap[14] == 32'h00000007) begin
            $display("Test 9 Passed: OR");
            passed_tests = passed_tests + 1;
            test_status[9] = 1'b1;
        end else begin
            $display("Test 9 Failed: OR");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000007, Got: 0x%h", reg_snap[14]);
        $display("--------------------");

        // Test 10: AND
        if (reg_snap[15] == 32'h00000001) begin
            $display("Test 10 Passed: AND");
            passed_tests = passed_tests + 1;
            test_status[10] = 1'b1;
        end else begin
            $display("Test 10 Failed: AND");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000001, Got: 0x%h", reg_snap[15]);
        $display("--------------------");

        // Test 11: ADDI
        if (reg_snap[16] == 32'h0000000F) begin
            $display("Test 11 Passed: ADDI");
            passed_tests = passed_tests + 1;
            test_status[11] = 1'b1;
        end else begin
            $display("Test 11 Failed: ADDI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x0000000F, Got: 0x%h", reg_snap[16]);
        $display("--------------------");

        // Test 12: SLLI
        if (reg_snap[17] == 32'h00000014) begin
            $display("Test 12 Passed: SLLI");
            passed_tests = passed_tests + 1;
            test_status[12] = 1'b1;
        end else begin
            $display("Test 12 Failed: SLLI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000014, Got: 0x%h", reg_snap[17]);
        $display("--------------------");

        // Test 13: SLTI
        if (reg_snap[18] == 32'h00000001) begin
            $display("Test 13 Passed: SLTI");
            passed_tests = passed_tests + 1;
            test_status[13] = 1'b1;
        end else begin
            $display("Test 13 Failed: SLTI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000001, Got: 0x%h", reg_snap[18]);
        $display("--------------------");

        // Test 14: XORI
        if (reg_snap[19] == 32'h0000000A) begin
            $display("Test 14 Passed: XORI");
            passed_tests = passed_tests + 1;
            test_status[14] = 1'b1;
        end else begin
            $display("Test 14 Failed: XORI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x0000000A, Got: 0x%h", reg_snap[19]);
        $display("--------------------");

        // Test 15: SRLI
        if (reg_snap[20] == 32'h00000002) begin
            $display("Test 15 Passed: SRLI");
            passed_tests = passed_tests + 1;
            test_status[15] = 1'b1;
        end else begin
            $display("Test 15 Failed: SRLI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000002, Got: 0x%h", reg_snap[20]);
        $display("--------------------");

        // Test 16: SRAI
        if (reg_snap[21] == 32'hFFFFFFFF) begin
            $display("Test 16 Passed: SRAI");
            passed_tests = passed_tests + 1;
            test_status[16] = 1'b1;
        end else begin
            $display("Test 16 Failed: SRAI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0xFFFFFFFF, Got: 0x%h", reg_snap[21]);
        $display("--------------------");

        // Test 17: ORI
        if (reg_snap[22] == 32'h0000000D) begin
            $display("Test 17 Passed: ORI");
            passed_tests = passed_tests + 1;
            test_status[17] = 1'b1;
        end else begin
            $display("Test 17 Failed: ORI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x0000000D, Got: 0x%h", reg_snap[22]);
        $display("--------------------");

        // Test 18: ANDI
        if (reg_snap[23] == 32'h00000004) begin
            $display("Test 18 Passed: ANDI");
            passed_tests = passed_tests + 1;
            test_status[18] = 1'b1;
        end else begin
            $display("Test 18 Failed: ANDI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000004, Got: 0x%h", reg_snap[23]);
        $display("--------------------");

        // Test 19: LB
        if (reg_snap[24] == 32'hFFFFFFEF) begin
            $display("Test 19 Passed: LB");
            passed_tests = passed_tests + 1;
            test_status[19] = 1'b1;
        end else begin
            $display("Test 19 Failed: LB");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0xFFFFFFEF, Got: 0x%h", reg_snap[24]);
        $display("--------------------");

        // Test 20: LH
        if (reg_snap[25] == 32'hFFFFCDEF) begin
            $display("Test 20 Passed: LH");
            passed_tests = passed_tests + 1;
            test_status[20] = 1'b1;
        end else begin
            $display("Test 20 Failed: LH");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0xFFFFCDEF, Got: 0x%h", reg_snap[25]);
        $display("--------------------");

        // Test 21: LW
        if (reg_snap[26] == 32'h89ABCDEF) begin
            $display("Test 21 Passed: LW");
            passed_tests = passed_tests + 1;
            test_status[21] = 1'b1;
        end else begin
            $display("Test 21 Failed: LW");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x89ABCDEF, Got: 0x%h", reg_snap[26]);
        $display("--------------------");

        // Test 22: LBU
        if (reg_snap[27] == 32'h000000EF) begin
            $display("Test 22 Passed: LBU");
            passed_tests = passed_tests + 1;
            test_status[22] = 1'b1;
        end else begin
            $display("Test 22 Failed: LBU");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x000000EF, Got: 0x%h", reg_snap[27]);
        $display("--------------------");

        // Test 23: LHU
        if (reg_snap[28] == 32'h0000CDEF) begin
            $display("Test 23 Passed: LHU");
            passed_tests = passed_tests + 1;
            test_status[23] = 1'b1;
        end else begin
            $display("Test 23 Failed: LHU");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x0000CDEF, Got: 0x%h", reg_snap[28]);
        $display("--------------------");
        
        // Test 24: SW
        if (mem.ram[17] == 32'h00000007) begin
            $display("Test 24 Passed: SW");
            passed_tests = passed_tests + 1;
            test_status[24] = 1'b1;
        end else begin
            $display("Test 24 Failed: SW");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000007, Got: 0x%h", mem.ram[17]);
        $display("--------------------");

        // Test 25: SH
        if (mem.ram[18] == 32'h5a5a0007) begin
            $display("Test 25 Passed: SH");
            passed_tests = passed_tests + 1;
            test_status[25] = 1'b1;
        end else begin
            $display("Test 25 Failed: SH");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x5a5a0007, Got: 0x%h", mem.ram[18]);
        $display("--------------------");

        // Test 26: SB
        if (mem.ram[19] == 32'h12345607) begin
            $display("Test 26 Passed: SB");
            passed_tests = passed_tests + 1;
            test_status[26] = 1'b1;
        end else begin
            $display("Test 26 Failed: SB");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x12345607, Got: 0x%h", mem.ram[19]);
        $display("--------------------");

        // Test 27: BEQ Not Taken
        if (reg_snap[30] == 32'h0000000A) begin
            $display("Test 27 Passed: BEQ Not Taken");
            passed_tests = passed_tests + 1;
            test_status[27] = 1'b1;
        end else begin
            $display("Test 27 Failed: BEQ Not Taken");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x0000000A, Got: 0x%h", reg_snap[30]);
        $display("--------------------");

        // Test 28: BEQ Taken
        if (reg_snap[31] == 32'h0000001E) begin
            $display("Test 28 Passed: BEQ Taken");
            passed_tests = passed_tests + 1;
            test_status[28] = 1'b1;
        end else begin
            $display("Test 28 Failed: BEQ Taken");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x0000001E, Got: 0x%h", reg_snap[31]);
        $display("--------------------");

        // Test 29: BNE Taken
        if (reg_snap[1] == 32'h00000032) begin
            $display("Test 29 Passed: BNE Taken");
            passed_tests = passed_tests + 1;
            test_status[29] = 1'b1;
        end else begin
            $display("Test 29 Failed: BNE Taken");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000032, Got: 0x%h", reg_snap[1]);
        $display("--------------------");

        // Test 30: BLT Taken
        if (reg_snap[2] == 32'h0000003C) begin
            $display("Test 30 Passed: BLT Taken");
            passed_tests = passed_tests + 1;
            test_status[30] = 1'b1;
        end else begin
            $display("Test 30 Failed: BLT Taken");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x0000003C, Got: 0x%h", reg_snap[2]);
        $display("--------------------");

        // Test 31: BGE Taken
        if (reg_snap[3] == 32'h00000050) begin
            $display("Test 31 Passed: BGE Taken");
            passed_tests = passed_tests + 1;
            test_status[31] = 1'b1;
        end else begin
            $display("Test 31 Failed: BGE Taken");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000050, Got: 0x%h", reg_snap[3]);
        $display("--------------------");

        // Test 32: BLTU Not Taken
        if (reg_snap[4] == 32'h00000064) begin
            $display("Test 32 Passed: BLTU Not Taken");
            passed_tests = passed_tests + 1;
            test_status[32] = 1'b1;
        end else begin
            $display("Test 32 Failed: BLTU Not Taken");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000064, Got: 0x%h", reg_snap[4]);
        $display("--------------------");

        // Test 33: BGEU Taken
        if (reg_snap[5] == 32'h00000078) begin
            $display("Test 33 Passed: BGEU Taken");
            passed_tests = passed_tests + 1;
            test_status[33] = 1'b1;
        end else begin
            $display("Test 33 Failed: BGEU Taken");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000078, Got: 0x%h", reg_snap[5]);
        $display("--------------------");

        // Test 34: LUI
        if (mem.ram[20] == 32'h12345000) begin
            $display("Test 34 Passed: LUI");
            passed_tests = passed_tests + 1;
            test_status[34] = 1'b1;
        end else begin
            $display("Test 34 Failed: LUI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x12345000, Got: 0x%h", mem.ram[20]);
        $display("--------------------");

        // Test 35: AUIPC
        if (mem.ram[24] == 32'h222220F8) begin
            $display("Test 35 Passed: AUIPC");
            passed_tests = passed_tests + 1;
            test_status[35] = 1'b1;
        end else begin
            $display("Test 35 Failed: AUIPC");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x222220F8, Got: 0x%h", mem.ram[24]);
        $display("--------------------");

        // Test 36: JAL
        if (mem.ram[28] == 32'h00000104 && (mem.ram[36] == 32'h0 || $isunknown(mem.ram[36]))) begin
            $display("Test 36 Passed: JAL");
            passed_tests = passed_tests + 1;
            test_status[36] = 1'b1;
        end else begin
            $display("Test 36 Failed: JAL");
            failed_tests = failed_tests + 1;
        end
        $display("Expected Return: 0x00000104, Got: 0x%h", mem.ram[28]);
        $display("Expected Skip Success (RAM[36]!=0X00000104): Got: 0x%h", mem.ram[36]);
        $display("--------------------");

        // Test 37: JALR
        if (mem.ram[32] == 32'h0000022c && (mem.ram[40] == 32'h0 || $isunknown(mem.ram[40]))) begin
            $display("Test 37 Passed: JALR");
            passed_tests = passed_tests + 1;
            test_status[37] = 1'b1;
        end else begin
            $display("Test 37 Failed: JALR");
            failed_tests = failed_tests + 1;
        end
        $display("Expected Return: 0x0000022C, Got: 0x%h", mem.ram[32]);
        $display("Expected Skip Success (RAM[40]=0xXXXXXXXX): Got: 0x%h", mem.ram[40]);
        $display("--------------------");

        // ===== M-Extension Verification =====

        // Test 38: MUL  7 * 3 = 21 = 0x00000015
        if (uut.reg_file.registers[5] == 32'h00000015) begin
            $display("Test 38 Passed: MUL");
            passed_tests = passed_tests + 1;
            test_status[38] = 1'b1;
        end else begin
            $display("Test 38 Failed: MUL");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000015, Got: 0x%h", uut.reg_file.registers[5]);
        $display("--------------------");

        // Test 39: MULH  (-5)*(-3)=15, upper 32 = 0x00000000
        if (uut.reg_file.registers[6] == 32'h00000000) begin
            $display("Test 39 Passed: MULH");
            passed_tests = passed_tests + 1;
            test_status[39] = 1'b1;
        end else begin
            $display("Test 39 Failed: MULH");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000000, Got: 0x%h", uut.reg_file.registers[6]);
        $display("--------------------");

        // Test 40: MULHSU  (-5 signed) * (3 unsigned) = -15, upper 32 = 0xFFFFFFFF
        if (uut.reg_file.registers[7] == 32'hFFFFFFFF) begin
            $display("Test 40 Passed: MULHSU");
            passed_tests = passed_tests + 1;
            test_status[40] = 1'b1;
        end else begin
            $display("Test 40 Failed: MULHSU");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0xFFFFFFFF, Got: 0x%h", uut.reg_file.registers[7]);
        $display("--------------------");

        // Test 41: MULHU  7 * 3 = 21, upper 32 = 0x00000000
        if (uut.reg_file.registers[8] == 32'h00000000) begin
            $display("Test 41 Passed: MULHU");
            passed_tests = passed_tests + 1;
            test_status[41] = 1'b1;
        end else begin
            $display("Test 41 Failed: MULHU");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000000, Got: 0x%h", uut.reg_file.registers[8]);
        $display("--------------------");

        // Test 42: DIV  (-5) / 3 = -1 = 0xFFFFFFFF
        if (uut.reg_file.registers[9] == 32'hFFFFFFFF) begin
            $display("Test 42 Passed: DIV");
            passed_tests = passed_tests + 1;
            test_status[42] = 1'b1;
        end else begin
            $display("Test 42 Failed: DIV");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0xFFFFFFFF, Got: 0x%h", uut.reg_file.registers[9]);
        $display("--------------------");

        // Test 43: DIVU  7 / 3 = 2 = 0x00000002
        if (uut.reg_file.registers[10] == 32'h00000002) begin
            $display("Test 43 Passed: DIVU");
            passed_tests = passed_tests + 1;
            test_status[43] = 1'b1;
        end else begin
            $display("Test 43 Failed: DIVU");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000002, Got: 0x%h", uut.reg_file.registers[10]);
        $display("--------------------");

        // Test 44: REM  (-5) % 3 = -2 = 0xFFFFFFFE
        if (uut.reg_file.registers[11] == 32'hFFFFFFFE) begin
            $display("Test 44 Passed: REM");
            passed_tests = passed_tests + 1;
            test_status[44] = 1'b1;
        end else begin
            $display("Test 44 Failed: REM");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0xFFFFFFFE, Got: 0x%h", uut.reg_file.registers[11]);
        $display("--------------------");

        // Test 45: REMU  7 % 3 = 1 = 0x00000001
        if (uut.reg_file.registers[12] == 32'h00000001) begin
            $display("Test 45 Passed: REMU");
            passed_tests = passed_tests + 1;
            test_status[45] = 1'b1;
        end else begin
            $display("Test 45 Failed: REMU");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000001, Got: 0x%h", uut.reg_file.registers[12]);
        $display("--------------------");

        // ===== CSR, Trap & CLIC Verification =====

        // Test 46: CSRRW (x13=0, x14=7)
        if (uut.reg_file.registers[13] == 32'h00000000 && uut.reg_file.registers[14] == 32'h00000007) begin
            $display("Test 46 Passed: CSRRW");
            passed_tests = passed_tests + 1;
            test_status[46] = 1'b1;
        end else begin
            $display("Test 46 Failed: CSRRW");
            failed_tests = failed_tests + 1;
        end
        $display("Expected x13=0, x14=7, Got: x13=0x%h, x14=0x%h", uut.reg_file.registers[13], uut.reg_file.registers[14]);
        $display("--------------------");

        // Test 47: CSRRS (x15=3)
        if (uut.reg_file.registers[15] == 32'h00000003) begin
            $display("Test 47 Passed: CSRRS");
            passed_tests = passed_tests + 1;
            test_status[47] = 1'b1;
        end else begin
            $display("Test 47 Failed: CSRRS");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000003, Got: 0x%h", uut.reg_file.registers[15]);
        $display("--------------------");

        // Test 48: CSRRC (x16=7)
        if (uut.reg_file.registers[16] == 32'h00000007) begin
            $display("Test 48 Passed: CSRRC");
            passed_tests = passed_tests + 1;
            test_status[48] = 1'b1;
        end else begin
            $display("Test 48 Failed: CSRRC");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000007, Got: 0x%h", uut.reg_file.registers[16]);
        $display("--------------------");

        // Test 49: CSRRWI (x17=4)
        if (uut.reg_file.registers[17] == 32'h00000004) begin
            $display("Test 49 Passed: CSRRWI");
            passed_tests = passed_tests + 1;
            test_status[49] = 1'b1;
        end else begin
            $display("Test 49 Failed: CSRRWI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x00000004, Got: 0x%h", uut.reg_file.registers[17]);
        $display("--------------------");

        // Test 50: CSRRSI (x18=15)
        if (uut.reg_file.registers[18] == 32'h0000000F) begin
            $display("Test 50 Passed: CSRRSI");
            passed_tests = passed_tests + 1;
            test_status[50] = 1'b1;
        end else begin
            $display("Test 50 Failed: CSRRSI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x0000000F, Got: 0x%h", uut.reg_file.registers[18]);
        $display("--------------------");

        // Test 51: CSRRCI (x19=31)
        if (uut.reg_file.registers[19] == 32'h0000001F) begin
            $display("Test 51 Passed: CSRRCI");
            passed_tests = passed_tests + 1;
            test_status[51] = 1'b1;
        end else begin
            $display("Test 51 Failed: CSRRCI");
            failed_tests = failed_tests + 1;
        end
        $display("Expected: 0x0000001F, Got: 0x%h", uut.reg_file.registers[19]);
        $display("--------------------");

        // Test 52: ECALL + MRET (x20=11, x21=0x12345678)
        if (uut.reg_file.registers[20] == 32'h0000000B && uut.reg_file.registers[21] == 32'h12345678) begin
            $display("Test 52 Passed: ECALL + MRET");
            passed_tests = passed_tests + 1;
            test_status[52] = 1'b1;
        end else begin
            $display("Test 52 Failed: ECALL + MRET");
            failed_tests = failed_tests + 1;
        end
        $display("Expected x20=0xB, x21=0x12345678, Got: x20=0x%h, x21=0x%h", uut.reg_file.registers[20], uut.reg_file.registers[21]);
        $display("--------------------");

        // Test 53: CLIC AHB Interrupt (x22=0x8000000B, x23=0x8, x25=1, x26=0xBEEF0001)
        if (uut.reg_file.registers[22] == 32'h8000000B &&
            uut.reg_file.registers[23] == 32'h00000008 &&
            uut.reg_file.registers[25] == 32'h00000001 &&
            uut.reg_file.registers[26] == 32'hBEEF0001) begin
            $display("Test 53 Passed: CLIC AHB Interrupt");
            passed_tests = passed_tests + 1;
            test_status[53] = 1'b1;
        end else begin
            $display("Test 53 Failed: CLIC AHB Interrupt");
            failed_tests = failed_tests + 1;
        end
        $display("Expected mcause=0x8000000B, IP=0x8, x25=1, x26=0xBEEF0001 | Got: mcause=0x%h, IP=0x%h, x25=0x%h, x26=0x%h",
                 uut.reg_file.registers[22], uut.reg_file.registers[23], uut.reg_file.registers[25], uut.reg_file.registers[26]);
        $display("--------------------");

        $display("====================");
        $display("Final Results");
        $display("====================");
        $display("Passed: %0d / 53", passed_tests);
        $display("Failed: %0d / 53", failed_tests);
        $display("");
        $display("--- Passed Tests ---");
        for (idx = 1; idx <= 53; idx = idx + 1) begin
            if (test_status[idx] == 1'b1) begin
                $display("  - Test %0d: %s", idx, test_names[idx]);
            end
        end
        $display("");
        $display("--- Failed Tests ---");
        for (idx = 1; idx <= 53; idx = idx + 1) begin
            if (test_status[idx] == 1'b0) begin
                $display("  - Test %0d: %s", idx, test_names[idx]);
            end
        end
        $display("====================");
        $finish;
    end

    initial begin
        $dumpfile("cpu_sim.vcd");
        $dumpvars(0, top_tb);
    end
endmodule