#!/usr/bin/env python3
"""
CLIC Interface Technical Report PDF Generator
Generates docs/CLIC_Interface_Report.pdf with architectural & timing diagrams.
"""

import os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.patches as patches

from reportlab.lib.pagesizes import letter
from reportlab.lib import colors
from reportlab.lib.units import inch
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.platypus import (
    SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle, Image, PageBreak, KeepTogether, HRFlowable
)

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCS_DIR = os.path.join(ROOT_DIR, "docs")
os.makedirs(DOCS_DIR, exist_ok=True)
PDF_PATH = os.path.join(DOCS_DIR, "CLIC_Interface_Report.pdf")

IMG_ARCH = "/tmp/clic_arch_diagram.png"
IMG_SEQ = "/tmp/clic_seq_diagram.png"


def draw_box(ax, x, y, w, h, title, subtitle="", facecolor="#EEF4FF", edgecolor="#2B5B84"):
    rect = patches.FancyBboxPatch(
        (x, y), w, h, boxstyle="round,pad=0.02,rounding_size=0.03",
        facecolor=facecolor, edgecolor=edgecolor, linewidth=1.6
    )
    ax.add_patch(rect)
    if subtitle:
        ax.text(x + w / 2, y + h * 0.63, title, ha="center", va="center",
                fontsize=9.5, fontweight="bold", color="#1A2B3C")
        ax.text(x + w / 2, y + h * 0.30, subtitle, ha="center", va="center",
                fontsize=7.5, color="#334E68")
    else:
        ax.text(x + w / 2, y + h / 2, title, ha="center", va="center",
                fontsize=9.5, fontweight="bold", color="#1A2B3C")


def generate_arch_diagram(out_path):
    fig, ax = plt.subplots(figsize=(9.5, 3.6), dpi=220)
    ax.set_xlim(0, 10)
    ax.set_ylim(0, 4.2)
    ax.axis("off")

    draw_box(ax, 0.3, 2.2, 2.2, 1.3, "SoC Peripherals", "intr_src_i[15:0]\n(16 IRQ Lines)", "#FFF8E7", "#B7791F")
    draw_box(ax, 3.3, 2.0, 2.7, 1.7, "clic_ahb", "AHB Slave @ 0x7000_0000\nIP, IE, PRIO[0..15], THRESH", "#E6FFFA", "#2C7A7B")
    draw_box(ax, 6.9, 2.0, 2.8, 1.7, "top_piplined", "RV32IM + csr_unit\n+ Trap / MRET Ctrl", "#EEF4FF", "#2B5B84")
    draw_box(ax, 3.3, 0.25, 2.7, 1.15, "AHB Decoder", "addr[31:12] == 20'h70000\n-> hsel_i to clic_ahb", "#F7FAFC", "#4A5568")
    draw_box(ax, 6.9, 0.25, 2.8, 1.15, "data_mem", "Data RAM (AHB Slave)\nAll other addresses", "#F0FFF4", "#2F855A")

    # Arrows
    arrow_kw = dict(arrowstyle="-|>", lw=1.6, color="#2D3748", mutation_scale=13)
    ax.annotate("", xy=(3.28, 2.85), xytext=(2.52, 2.85), arrowprops=arrow_kw)
    ax.text(2.9, 3.05, "intr_src_i", ha="center", fontsize=7.5, color="#2D3748")

    ax.annotate("", xy=(6.88, 2.85), xytext=(6.02, 2.85), arrowprops=dict(arrowstyle="-|>", lw=1.8, color="#C53030", mutation_scale=13))
    ax.text(6.45, 3.12, "irq_valid_o ->\nirq_external_i", ha="center", fontsize=7.5, fontweight="bold", color="#C53030")

    # CPU Data AHB -> Decoder -> CLIC / DMEM
    ax.annotate("", xy=(4.65, 1.42), xytext=(7.8, 1.98), arrowprops=dict(arrowstyle="-|>", lw=1.5, color="#2B5B84", mutation_scale=12, connectionstyle="angle,angleA=-90,angleB=0,rad=6"))
    ax.text(6.65, 1.62, "Data AHB Master", ha="center", fontsize=7.5, color="#2B5B84")

    ax.annotate("", xy=(4.65, 1.98), xytext=(4.65, 1.42), arrowprops=arrow_kw)
    ax.text(5.18, 1.70, "hsel_i", ha="center", fontsize=7.5, color="#2D3748")

    ax.annotate("", xy=(6.88, 0.82), xytext=(6.02, 0.82), arrowprops=arrow_kw)
    ax.text(6.45, 0.98, "else", ha="center", fontsize=7.5, color="#2D3748")

    fig.tight_layout(pad=0.2)
    fig.savefig(out_path, dpi=220)
    plt.close(fig)


def generate_seq_diagram(out_path):
    fig, ax = plt.subplots(figsize=(9.5, 3.3), dpi=220)
    ax.set_xlim(0, 10)
    ax.set_ylim(0, 4.0)
    ax.axis("off")

    steps = [
        (0.4, 2.4, 1.9, 1.1, "1. CLIC Assert", "winner_prio > THRESH\nirq_valid_o = 1", "#E6FFFA", "#2C7A7B"),
        (2.8, 2.4, 2.1, 1.1, "2. Safe Gate", "!freeze_all &&\n!alu_busy && !stall_imem", "#FFF8E7", "#B7791F"),
        (5.4, 2.4, 2.0, 1.1, "3. Trap Entry", "mepc <= if_id_pc\nmcause <= 0x8000000B\nMIE <= 0, PC <= mtvec", "#FED7D7", "#9B2C2C"),
        (7.8, 2.4, 1.9, 1.1, "4. Flush", "Flush IF/ID, skid_valid\nNOP bubble -> EX/MEM", "#EEF4FF", "#2B5B84"),
        (2.8, 0.5, 2.4, 1.1, "5. ISR (Software)", "Read IP (0x7000_0080)\nService & clear IP (W0C)", "#F0FFF4", "#2F855A"),
        (5.8, 0.5, 2.4, 1.1, "6. MRET Return", "MIE <= MPIE; MPIE <= 1\nFlush IF/ID; PC <= mepc", "#EEF4FF", "#2B5B84"),
    ]
    for (x, y, w, h, t, s, fc, ec) in steps:
        draw_box(ax, x, y, w, h, t, s, fc, ec)

    akw = dict(arrowstyle="-|>", lw=1.5, color="#2D3748", mutation_scale=12)
    ax.annotate("", xy=(2.78, 2.95), xytext=(2.32, 2.95), arrowprops=akw)
    ax.annotate("", xy=(5.38, 2.95), xytext=(4.92, 2.95), arrowprops=akw)
    ax.annotate("", xy=(7.78, 2.95), xytext=(7.42, 2.95), arrowprops=akw)
    ax.annotate("", xy=(4.0, 1.62), xytext=(8.75, 2.38),
                arrowprops=dict(arrowstyle="-|>", lw=1.5, color="#2D3748", mutation_scale=12, connectionstyle="angle,angleA=-90,angleB=0,rad=6"))
    ax.annotate("", xy=(5.78, 1.05), xytext=(5.22, 1.05), arrowprops=akw)

    fig.tight_layout(pad=0.2)
    fig.savefig(out_path, dpi=220)
    plt.close(fig)


def make_table(data, col_widths, header_bg="#1A365D"):
    t = Table(data, colWidths=col_widths, repeatRows=1)
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor(header_bg)),
        ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
        ("FONTSIZE", (0, 0), (-1, 0), 8.5),
        ("FONTNAME", (0, 1), (-1, -1), "Helvetica"),
        ("FONTSIZE", (0, 1), (-1, -1), 8),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#CBD5E0")),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#F7FAFC")]),
        ("LEFTPADDING", (0, 0), (-1, -1), 6),
        ("RIGHTPADDING", (0, 0), (-1, -1), 6),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
    ]))
    return t


def build_pdf():
    generate_arch_diagram(IMG_ARCH)
    generate_seq_diagram(IMG_SEQ)

    doc = SimpleDocTemplate(
        PDF_PATH, pagesize=letter,
        leftMargin=0.65 * inch, rightMargin=0.65 * inch,
        topMargin=0.65 * inch, bottomMargin=0.65 * inch,
        title="CLIC Interface Technical Report"
    )
    styles = getSampleStyleSheet()
    h1 = ParagraphStyle("H1", parent=styles["Heading1"], fontSize=18, textColor=colors.HexColor("#1A365D"), spaceAfter=6)
    h2 = ParagraphStyle("H2", parent=styles["Heading2"], fontSize=12.5, textColor=colors.HexColor("#2B5B84"), spaceBefore=12, spaceAfter=5)
    body = ParagraphStyle("Body", parent=styles["BodyText"], fontSize=9.2, leading=13, spaceAfter=6)
    cell = ParagraphStyle("Cell", parent=styles["BodyText"], fontSize=8, leading=10.5)
    mono = ParagraphStyle("Mono", parent=styles["Code"], fontSize=7.8, leading=10.5, backColor=colors.HexColor("#F7FAFC"),
                          borderColor=colors.HexColor("#CBD5E0"), borderWidth=0.5, borderPadding=6)

    story = []
    story.append(Paragraph("CLIC Interface &amp; Interrupt Architecture Report", h1))
    story.append(Paragraph("3-Stage Pipelined RV32IM CPU (<b>top_piplined</b>) + AHB CLIC IP (<b>clic_ahb</b>)", body))
    story.append(HRFlowable(width="100%", thickness=1.2, color=colors.HexColor("#2B5B84")))
    story.append(Spacer(1, 8))

    # 1. Overview
    story.append(Paragraph("1. Overview", h2))
    story.append(Paragraph(
        "The 3-stage pipelined RV32IM CPU (<b>rtl/top_piplined.v</b>) is integrated with the 16-source, 8-level "
        "AHB-Lite Core-Local Interrupt Controller (<b>rtl/soc/clic_ahb.v</b>, mapped at <b>0x7000_0000</b>) via a "
        "Machine-mode external interrupt input (<b>irq_external_i</b>), a dedicated CSR unit (<b>rtl/csr_unit.v</b>), "
        "SYSTEM (<b>7'b1110011</b>) instruction decoding (<b>rtl/control_unit.v</b>), and pipeline-safe trap/MRET "
        "control (<b>rtl/program_counter.v</b>).", body))
    story.append(Image(IMG_ARCH, width=6.9 * inch, height=2.6 * inch))
    story.append(Spacer(1, 6))

    # 2. Hardware Interfaces
    story.append(Paragraph("2. Hardware Interfaces", h2))
    iface_data = [
        ["Module", "Signal(s)", "Dir / Width", "Description"],
        ["top_piplined", "irq_external_i", "in / 1-bit", Paragraph("Active-high level-sensitive Machine External IRQ from clic_ahb.irq_valid_o. Reflected in mip.MEIP (bit 11).", cell)],
        ["clic_ahb", "hclk, hresetn", "in / 1-bit", "System AHB clock and active-low reset."],
        ["clic_ahb", "hsel_i, haddr_i, htrans_i, hwrite_i, hsize_i, hwdata_i", "in / AHB", "32-bit AHB-Lite slave request ports (selected when addr[31:12] == 20'h70000)."],
        ["clic_ahb", "hready_o, hrdata_o, hresp_o", "out / AHB", "Zero-wait-state AHB-Lite response (hready_o=1, hresp_o=0)."],
        ["clic_ahb", "intr_src_i[15:0]", "in / 16-bit", "Direct peripheral interrupt lines (sources 0..15)."],
        ["clic_ahb", "irq_valid_o, irq_id_o[3:0], irq_level_o[2:0]", "out / 1,4,3", "Asserted when highest pending & enabled priority strictly exceeds THRESHOLD."],
    ]
    story.append(make_table(iface_data, [1.0 * inch, 2.0 * inch, 0.9 * inch, 3.2 * inch]))

    # 3. clic_ahb Register Map
    story.append(Paragraph("3. clic_ahb Memory-Mapped Register Map (0x7000_0000)", h2))
    reg_data = [
        ["Offset", "Word Idx", "Name", "Access / Rst", "Behavior"],
        ["0x00 - 0x3C", "0x00 - 0x0F", "PRIO[0..15]", "R/W | 3'h0", Paragraph("3-bit priority (0-7) for source n. Priority 0 never fires because winner_prio > THRESHOLD is required.", cell)],
        ["0x80", "0x20", "IP", "R/W0C | 16'h0", Paragraph("Sticky Interrupt Pending. Set by intr_src_i. Software clears by writing 0 to target bit(s): (ip_reg & hwdata) | intr_src_i.", cell)],
        ["0x84", "0x21", "IE", "R/W | 16'h0", "16-bit Interrupt Enable mask (1 = enabled, 0 = masked)."],
        ["0x88", "0x22", "THRESHOLD", "R/W | 3'h0", "3-bit preemption floor. Only sources with PRIO[n] > THRESHOLD assert irq_valid_o."],
    ]
    story.append(make_table(reg_data, [0.9 * inch, 0.85 * inch, 0.95 * inch, 1.0 * inch, 3.4 * inch]))

    # 4. CPU Machine CSRs
    story.append(Paragraph("4. CPU Machine CSRs (rtl/csr_unit.v)", h2))
    csr_data = [
        ["CSR", "Addr", "Reset", "Fields", "Role"],
        ["mstatus", "0x300", "0x00001800", "MIE[3], MPIE[7], MPP[12:11]=11", Paragraph("Global IRQ enable. Trap saves MPIE<=MIE, MIE<=0; MRET restores MIE<=MPIE, MPIE<=1.", cell)],
        ["misa", "0x301", "0x40001100", "MXL=1, I, M (R/O)", "Reports RV32IM capability."],
        ["mie", "0x304", "0x00000000", "MEIE[11]", "Enables Machine External Interrupt (irq_external_i)."],
        ["mtvec", "0x305", "0x00000000", "BASE[31:2], MODE[1:0]", Paragraph("Direct (00): jumps to BASE. Vectored (01): jumps to BASE + 44 (4*11) on external IRQ.", cell)],
        ["mscratch", "0x340", "0x00000000", "[31:0]", "General-purpose ISR scratch register."],
        ["mepc", "0x341", "0x00000000", "[31:2] (aligned)", "Saved return PC on trap; target PC for MRET."],
        ["mcause", "0x342", "0x00000000", "IRQ[31], Code[30:0]", "0x8000_000B (CLIC IRQ), 11 (ECALL), 3 (EBREAK), 2 (Illegal Instr)."],
        ["mtval", "0x343", "0x00000000", "[31:0]", "Faulting instruction on illegal instr; 0 on external IRQ."],
        ["mip", "0x344", "0x00000000", "MEIP[11] (R/O)", "Live reflection of irq_external_i."],
        ["mhartid", "0xF14", "0x00000000", "0 (R/O)", "Hardware thread ID (0)."],
    ]
    story.append(make_table(csr_data, [0.75 * inch, 0.55 * inch, 0.85 * inch, 1.55 * inch, 3.4 * inch]))

    story.append(PageBreak())

    # 5. SYSTEM Instructions
    story.append(Paragraph("5. SYSTEM (7'b1110011) Instruction Support (rtl/control_unit.v)", h2))
    story.append(Paragraph(
        "All 10 SYSTEM instructions are decoded in Stage 2 (ID/EX). CSRRS/CSRRC/CSRRSI/CSRRCI suppress CSR writes "
        "when rs1 == x0 or zimm == 0; CSRRW/CSRRWI suppress register writeback when rd == x0. CSR writes are gated "
        "by <b>!stall_stage1_2 &amp;&amp; !trap_enter</b> to prevent duplicate writes during stalls.", body))
    sys_data = [
        ["Instruction", "funct3", "imm12 / csr", "Semantics & Pipeline Behavior"],
        ["CSRRW / CSRRWI", "001 / 101", "csr[11:0]", "rd <= CSR; CSR <= rs1 (or zero-ext zimm). Writeback suppressed if rd == x0."],
        ["CSRRS / CSRRSI", "010 / 110", "csr[11:0]", "rd <= CSR; CSR <= CSR | rs1 (or zimm). CSR write suppressed if rs1/zimm == 0."],
        ["CSRRC / CSRRCI", "011 / 111", "csr[11:0]", "rd <= CSR; CSR <= CSR & ~rs1 (or zimm). CSR write suppressed if rs1/zimm == 0."],
        ["ECALL", "000", "0x000", "Synchronous trap: mepc <= if_id_pc, mcause <= 11, PC <= mtvec."],
        ["EBREAK", "000", "0x001", "Synchronous trap: mepc <= if_id_pc, mcause <= 3, PC <= mtvec."],
        ["MRET", "000", "0x302", "Return from trap: mstatus.MIE <= MPIE, MPIE <= 1, flush IF/ID, PC <= mepc."],
        ["WFI", "000", "0x105", "Wait For Interrupt hint (treated as NOP; hardware IRQs fire normally)."],
    ]
    story.append(make_table(sys_data, [1.35 * inch, 0.75 * inch, 0.9 * inch, 4.1 * inch]))

    # 6. Pipeline Timing & Hazard Safety
    story.append(Paragraph("6. Pipeline Timing & Hazard Safety", h2))
    story.append(Image(IMG_SEQ, width=6.9 * inch, height=2.4 * inch))
    story.append(Spacer(1, 6))
    story.append(Paragraph(
        "<b>Key Guarantees:</b> (1) <b>trap_safe_stall = freeze_all || stall_alu_busy || stall_imem</b> ensures "
        "in-flight AHB data transfers, multi-cycle MUL/DIV operations, and AHB instruction wait-states complete before "
        "redirecting PC. (2) <b>trap_redirect</b> clears <b>fetch_valid</b> and <b>skid_valid</b> so no stale "
        "prefetched instruction leaks across a trap or MRET. (3) Stage 2 is cancelled via <b>insert_bubble</b> on "
        "trap entry, so <b>mepc</b> captures <b>if_id_pc</b> cleanly.", body))

    # 7. Functionality & How to Program the CLIC Interface
    story.append(Paragraph("7. CLIC Interface Functionality & Programming Guide", h2))
    story.append(Paragraph(
        "<b>7.1 Internal Functionality (clic_ahb + CPU):</b><br/>"
        "&bull; <b>Sticky Pending Latching (IP @ 0x7000_0080):</b> Any high pulse on <b>intr_src_i[n]</b> sets "
        "<b>ip_reg[n]</b> to 1. Because <b>ip_reg &lt;= (ip_reg &amp; hwdata) | intr_src_i</b> on writes, hardware "
        "assertions always win over same-cycle software clears. Software clears bit <i>n</i> by writing <b>0</b> "
        "to bit <i>n</i> (Write-0-to-Clear).<br/>"
        "&bull; <b>Masking &amp; Priority Arbitration:</b> Only sources where both <b>IP[n] == 1</b> and "
        "<b>IE[n] == 1</b> participate. The priority encoder selects the source with the highest 3-bit "
        "<b>PRIO[n]</b> (0-7); ties break in favor of the higher source index <i>n</i>.<br/>"
        "&bull; <b>Threshold Floor Gate:</b> <b>irq_valid_o</b> asserts only when <b>winner_prio &gt; THRESHOLD</b>. "
        "Because <b>PRIO[n]</b> resets to 0, an unconfigured source (PRIO=0) can never exceed THRESHOLD (&gt;=0).<br/>"
        "&bull; <b>CPU Handshake:</b> <b>irq_valid_o</b> drives <b>top_piplined.irq_external_i</b> (reflected in "
        "<b>mip.MEIP</b>). When <b>mstatus.MIE == 1</b> and <b>mie.MEIE == 1</b>, the CPU traps to <b>mtvec</b> "
        "with <b>mcause = 0x8000_000B</b>.", body))

    story.append(Paragraph(
        "<b>7.2 Step-by-Step Programming Sequence:</b><br/>"
        "1. <b>Set Trap Vector:</b> Write the ISR address to <b>mtvec</b> (bits [1:0] = 00 for Direct mode, or 01 for Vectored mode where external IRQ jumps to BASE + 44).<br/>"
        "2. <b>Configure Channel Priority:</b> Write a priority (1-7) to <b>PRIO[n]</b> at <b>0x7000_0000 + 4*n</b>.<br/>"
        "3. <b>Set Threshold Floor:</b> Write the minimum preemption floor (0-6) to <b>THRESHOLD</b> at <b>0x7000_0088</b>.<br/>"
        "4. <b>Enable Channel(s) in CLIC:</b> Set bit <i>n</i> in <b>IE</b> at <b>0x7000_0084</b>.<br/>"
        "5. <b>Enable CPU Interrupts:</b> Set <b>mie.MEIE</b> (bit 11 = 0x800) and global <b>mstatus.MIE</b> (bit 3 = 0x8).<br/>"
        "6. <b>Inside the ISR:</b> (a) Read <b>clic_ahb.IP</b> (0x7000_0080) to find active source(s); (b) service and "
        "clear the peripheral's IRQ output first (otherwise sticky IP re-latches); (c) write <b>~mask</b> (0 in bit <i>n</i>) "
        "to <b>0x7000_0080</b>; (d) execute <b>mret</b>.", body))

    sw_code = (
        "/* Bare-Metal C Example: Configuring &amp; Servicing CLIC Source 3 */\n"
        "#define CLIC_BASE      0x70000000u\n"
        "#define CLIC_PRIO(n)   (*(volatile unsigned int *)(CLIC_BASE + 4u * (n)))\n"
        "#define CLIC_IP        (*(volatile unsigned int *)(CLIC_BASE + 0x80u))\n"
        "#define CLIC_IE        (*(volatile unsigned int *)(CLIC_BASE + 0x84u))\n"
        "#define CLIC_THRESHOLD (*(volatile unsigned int *)(CLIC_BASE + 0x88u))\n\n"
        "void clic_init(void (*isr)(void)) {\n"
        "    asm volatile (\"csrw mtvec, %0\" :: \"r\"(isr));\n"
        "    CLIC_PRIO(3)   = 5;          // Priority 5 (&gt; threshold 2)\n"
        "    CLIC_THRESHOLD = 2;          // Block priorities &lt;= 2\n"
        "    CLIC_IE        = (1u &lt;&lt; 3);  // Enable source 3\n"
        "    asm volatile (\"csrs mie, %0\" :: \"r\"(1u &lt;&lt; 11)); // mie.MEIE\n"
        "    asm volatile (\"csrsi mstatus, 0x8\");                 // mstatus.MIE\n"
        "}\n\n"
        "__attribute__((interrupt(\"machine\"))) void clic_isr(void) {\n"
        "    unsigned int pending = CLIC_IP;\n"
        "    if (pending &amp; (1u &lt;&lt; 3)) {\n"
        "        /* 1. Service &amp; clear peripheral IRQ line here */\n"
        "        /* 2. Clear bit 3 in CLIC_IP (write 0 to bit 3, 1 to others) */\n"
        "        CLIC_IP = ~(1u &lt;&lt; 3);\n"
        "    }\n"
        "} // Compiler emits mret"
    )
    story.append(Paragraph(sw_code.replace("\n", "<br/>"), mono))

    # 8. Verification Summary
    story.append(Paragraph("8. Verification Summary", h2))
    ver_data = [
        ["Test Suite", "Command", "Result", "Scope Covered"],
        ["ISA + CSR + Trap + CLIC", "./run_sim.sh (sim/top_tb.v)", "53 / 53 Passed (0 Failed)",
         Paragraph("RV32IM (Tests 1-45), CSRRW/S/C/I (Tests 46-51), ECALL+MRET (Test 52), clic_ahb AHB config + intr_src_i[3] + ISR + IP clear + MRET (Test 53).", cell)],
        ["C Firmware & Hazards", "./run_c_sim.sh (sim/tb_c.v)", "All Passed",
         "RAW/WAR/WAW hazards, Load-Use/MUL/DIV stalls, AHB memory transfers."],
    ]
    story.append(make_table(ver_data, [1.4 * inch, 1.7 * inch, 1.4 * inch, 2.6 * inch]))

    doc.build(story)
    print(f"Generated: {PDF_PATH}")


if __name__ == "__main__":
    build_pdf()
