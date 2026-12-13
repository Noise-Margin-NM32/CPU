#!/usr/bin/env python3
"""
NM32 32-bit Pipelined RISC-V (RV32IM) CPU — High-Resolution Microarchitecture Diagram Generator
Generates a publication-grade microarchitecture block diagram PNG with:
  - Clear divides between Stage 1 (IF), Stage 2 (ID/EX), and Stage 3 (MEM/WB)
  - Full-height IF/ID and EX/MEM hardware pipeline register pillars
  - Every RTL functional unit and multiplexer represented as a distinct block
  - Orthogonal (Manhattan) bus routing strictly inside dedicated channels so zero wires cross over blocks or text
"""

import os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.patches as patches

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCS_DIR = os.path.join(REPO_ROOT, "docs")
os.makedirs(DOCS_DIR, exist_ok=True)

OUT_MICROARCH_PNG = os.path.join(DOCS_DIR, "cpu_microarchitecture.png")
OUT_FIG_PIPELINE_PNG = os.path.join(DOCS_DIR, "fig_pipeline_arch.png")


def draw_box(ax, x, y, w, h, title="", subtitle="", details=None,
             fc="#FFFFFF", ec="#2B6CB0", lw=1.6, radius=0.08,
             title_color="#1A365D", sub_color="#2D3748", detail_color="#4A5568",
             title_size=8.6, sub_size=7.2, detail_size=6.5,
             header_bg=None, header_h=0.34, ls='-', zorder=3):
    """Draws a styled hardware unit block with optional header bar, title, subtitle, and bullet/detail lines."""
    shadow = patches.FancyBboxPatch(
        (x + 0.03, y - 0.03), w, h,
        boxstyle=f"round,pad=0.0,rounding_size={radius}",
        fc="#CBD5E0", ec="none", alpha=0.45, zorder=zorder - 1
    )
    ax.add_patch(shadow)

    box = patches.FancyBboxPatch(
        (x, y), w, h,
        boxstyle=f"round,pad=0.0,rounding_size={radius}",
        fc=fc, ec=ec, lw=lw, ls=ls, zorder=zorder
    )
    ax.add_patch(box)

    if header_bg:
        hdr = patches.FancyBboxPatch(
            (x, y + h - header_h), w, header_h,
            boxstyle=f"round,pad=0.0,rounding_size={radius}",
            fc=header_bg, ec=ec, lw=lw, zorder=zorder + 0.2
        )
        ax.add_patch(hdr)
        sq = patches.Rectangle(
            (x + 0.01, y + h - header_h), w - 0.02, header_h * 0.45,
            fc=header_bg, ec="none", zorder=zorder + 0.3
        )
        ax.add_patch(sq)
        ax.plot([x, x + w], [y + h - header_h, y + h - header_h], color=ec, lw=lw * 0.85, zorder=zorder + 0.4)
        ax.text(
            x + w / 2.0, y + h - header_h / 2.0, title,
            ha='center', va='center', fontsize=title_size, fontweight='bold',
            color="#FFFFFF", zorder=zorder + 0.5
        )
        content_top = y + h - header_h - 0.05
        content_bottom = y + 0.05
        content_center = (content_top + content_bottom) / 2.0
        if subtitle and details:
            ax.text(
                x + w / 2.0, content_top - 0.12, subtitle,
                ha='center', va='top', fontsize=sub_size, fontweight='bold',
                color=sub_color, zorder=zorder + 0.5
            )
            detail_text = "\n".join(details)
            ax.text(
                x + w / 2.0, (content_top - 0.28 + content_bottom) / 2.0, detail_text,
                ha='center', va='center', fontsize=detail_size,
                color=detail_color, linespacing=1.20, zorder=zorder + 0.5
            )
        elif subtitle:
            ax.text(
                x + w / 2.0, content_center, subtitle,
                ha='center', va='center', fontsize=sub_size, fontweight='bold',
                color=sub_color, linespacing=1.20, zorder=zorder + 0.5
            )
        elif details:
            detail_text = "\n".join(details)
            ax.text(
                x + w / 2.0, content_center, detail_text,
                ha='center', va='center', fontsize=detail_size,
                color=detail_color, linespacing=1.22, zorder=zorder + 0.5
            )
    else:
        lines = []
        if title:
            lines.append(("title", title))
        if subtitle:
            lines.append(("sub", subtitle))
        if details:
            lines.append(("details", "\n".join(details)))

        if len(lines) == 1:
            ax.text(
                x + w / 2.0, y + h / 2.0, title,
                ha='center', va='center', fontsize=title_size, fontweight='bold',
                color=title_color, linespacing=1.18, zorder=zorder + 0.5
            )
        elif len(lines) == 2:
            ax.text(
                x + w / 2.0, y + h * 0.66, title,
                ha='center', va='center', fontsize=title_size, fontweight='bold',
                color=title_color, linespacing=1.15, zorder=zorder + 0.5
            )
            second_txt = lines[1][1]
            second_sz = sub_size if lines[1][0] == "sub" else detail_size
            second_col = sub_color if lines[1][0] == "sub" else detail_color
            ax.text(
                x + w / 2.0, y + h * 0.30, second_txt,
                ha='center', va='center', fontsize=second_sz,
                color=second_col, linespacing=1.18, zorder=zorder + 0.5
            )
        elif len(lines) == 3:
            ax.text(
                x + w / 2.0, y + h * 0.80, title,
                ha='center', va='center', fontsize=title_size, fontweight='bold',
                color=title_color, zorder=zorder + 0.5
            )
            ax.text(
                x + w / 2.0, y + h * 0.57, subtitle,
                ha='center', va='center', fontsize=sub_size, fontweight='bold',
                color=sub_color, zorder=zorder + 0.5
            )
            ax.text(
                x + w / 2.0, y + h * 0.26, "\n".join(details),
                ha='center', va='center', fontsize=detail_size,
                color=detail_color, linespacing=1.18, zorder=zorder + 0.5
            )


def draw_mux_trapezoid(ax, x, y, w, h, label="MUX", sublabel="", fc="#EDF2F7", ec="#2D3748", lw=1.6, zorder=4):
    """Draws a classic hardware trapezoid multiplexer (left edge taller than right edge)."""
    inset = h * 0.15
    verts = [
        (x, y),
        (x, y + h),
        (x + w, y + h - inset),
        (x + w, y + inset),
        (x, y)
    ]
    poly = patches.Polygon(verts, closed=True, fc=fc, ec=ec, lw=lw, zorder=zorder)
    ax.add_patch(poly)
    if sublabel:
        ax.text(x + w / 2.0, y + h * 0.68, label, ha='center', va='center',
                fontsize=7.6, fontweight='bold', color="#1A202C", zorder=zorder + 0.5)
        ax.text(x + w / 2.0, y + h * 0.36, sublabel, ha='center', va='center',
                fontsize=6.1, color="#334155", linespacing=1.18, zorder=zorder + 0.5)
    else:
        ax.text(x + w / 2.0, y + h / 2.0, label, ha='center', va='center',
                fontsize=7.6, fontweight='bold', color="#1A202C", zorder=zorder + 0.5)


def draw_ortho_arrow(ax, points, color="#2D3748", lw=1.5, ls='-', arrow=True,
                     mutation_scale=11, zorder=5, label="", label_pos=None,
                     label_color=None, label_size=6.5, label_bg="#FFFFFF", label_border="none"):
    """Draws an orthogonal (Manhattan) multi-segment wire with an arrowhead at the final segment."""
    if len(points) < 2:
        return
    if len(points) > 2:
        p_prev = points[-2]
        p_end = points[-1]
        ax.plot([p[0] for p in points[:-1]], [p[1] for p in points[:-1]],
                color=color, lw=lw, ls=ls, solid_capstyle='round', solid_joinstyle='round', zorder=zorder)
        if arrow:
            ax.annotate(
                "", xy=p_end, xytext=p_prev,
                arrowprops=dict(arrowstyle="-|>", color=color, lw=lw, ls=ls,
                                mutation_scale=mutation_scale, shrinkA=0, shrinkB=0),
                zorder=zorder
            )
        else:
            ax.plot([p_prev[0], p_end[0]], [p_prev[1], p_end[1]],
                    color=color, lw=lw, ls=ls, zorder=zorder)
    else:
        p_start, p_end = points[0], points[1]
        if arrow:
            ax.annotate(
                "", xy=p_end, xytext=p_start,
                arrowprops=dict(arrowstyle="-|>", color=color, lw=lw, ls=ls,
                                mutation_scale=mutation_scale, shrinkA=0, shrinkB=0),
                zorder=zorder
            )
        else:
            ax.plot([p_start[0], p_end[0]], [p_start[1], p_end[1]],
                    color=color, lw=lw, ls=ls, zorder=zorder)

    if label and label_pos:
        lcol = label_color if label_color else color
        bbox_props = dict(boxstyle="round,pad=0.14", fc=label_bg, ec=label_border, lw=0.7, alpha=0.94) if label_bg else None
        ax.text(
            label_pos[0], label_pos[1], label,
            ha='center', va='center', fontsize=label_size, fontweight='bold',
            color=lcol, bbox=bbox_props, zorder=zorder + 1
        )


def draw_junction_dot(ax, x, y, color="#2D3748", radius=0.045, zorder=6):
    """Draws a solder dot at a T-junction of two orthogonal wires."""
    dot = patches.Circle((x, y), radius=radius, fc=color, ec="none", zorder=zorder)
    ax.add_patch(dot)


def draw_clock_triangle(ax, cx, y_bottom, size=0.13, ec="#1A202C", fc="#EDF2F7", zorder=5):
    """Draws a standard IEEE synchronous clock edge triangle at the bottom of a register block."""
    verts = [
        (cx - size, y_bottom),
        (cx + size, y_bottom),
        (cx, y_bottom + size * 1.35),
        (cx - size, y_bottom)
    ]
    poly = patches.Polygon(verts, closed=True, fc=fc, ec=ec, lw=1.1, zorder=zorder)
    ax.add_patch(poly)


def generate_microarch_diagram(output_paths=None):
    if output_paths is None:
        output_paths = [OUT_MICROARCH_PNG, OUT_FIG_PIPELINE_PNG]

    fig, ax = plt.subplots(figsize=(22.4, 13.8), dpi=300)
    ax.set_xlim(0, 22.4)
    ax.set_ylim(0, 13.8)
    ax.axis('off')
    fig.patch.set_facecolor("#F8FAFC")

    # =========================================================================
    # COLOR PALETTE
    # =========================================================================
    s1_bg = "#EFF6FF"
    s1_border = "#1D4ED8"
    s1_hdr = "#1E40AF"

    s2_bg = "#F0FDFA"
    s2_border = "#0F766E"
    s2_hdr = "#115E59"

    s3_bg = "#FFFBEB"
    s3_border = "#B45309"
    s3_hdr = "#92400E"

    reg_bg = "#1E293B"
    reg_border = "#0F172A"
    reg_cell_bg = "#334155"
    reg_cell_ec = "#94A3B8"

    c_branch = "#DC2626"   # Crimson red for Early Branch & Flush control
    c_fwd = "#2563EB"      # Royal blue for Writeback & RAW Operand Forwarding
    c_stall = "#7C3AED"    # Deep violet for Hazard & Stall interlock
    c_ahb = "#0369A1"      # Ocean blue for AHB bus interfaces
    c_wire = "#334155"     # Dark slate for primary datapath wires

    # =========================================================================
    # 1. TOP TITLE BANNER (y = 12.92 to 13.60)
    # =========================================================================
    title_banner = patches.FancyBboxPatch(
        (0.30, 12.92), 21.80, 0.66,
        boxstyle="round,pad=0.0,rounding_size=0.08",
        fc="#0F172A", ec="#1E293B", lw=1.8, zorder=2
    )
    ax.add_patch(title_banner)
    ax.text(
        11.20, 13.36,
        "NM32 32-BIT PIPELINED RISC-V (RV32IM) CPU CORE — MICROARCHITECTURE BLOCK DIAGRAM (top_piplined.v)",
        ha='center', va='center', fontsize=12.4, fontweight='bold', color="#FFFFFF", zorder=3
    )
    ax.text(
        11.20, 13.08,
        "3-Stage Forward-Executing Pipeline (IF  →  ID/EX  →  MEM/WB)   •   Decoupled Multi-Unit ALU (1-Cycle INT, 2-Cycle MUL, 32-Cycle Fast-Exit DIV)   •   Stage-2 Early Branch Resolution   •   Dual AMBA AHB-Lite Master Ports",
        ha='center', va='center', fontsize=8.1, color="#93C5FD", fontweight='bold', zorder=3
    )

    # =========================================================================
    # 2. PIPELINE STAGE CONTAINERS & BOUNDARY DIVIDERS (y = 2.60 to 12.75)
    # =========================================================================
    # Notice the stage headers are at the VERY TOP (y = 12.08 to 12.75),
    # leaving a dedicated internal top channel (y = 11.25 to 12.02) below the headers
    # so the Early Branch & Jump Feedback bus never crosses stage header banners!

    # Stage 1 Container: x = 0.30 to 5.25
    s1_box = patches.FancyBboxPatch(
        (0.30, 2.60), 4.95, 10.15,
        boxstyle="round,pad=0.0,rounding_size=0.10",
        fc=s1_bg, ec=s1_border, lw=2.2, zorder=1
    )
    ax.add_patch(s1_box)
    s1_hdr_box = patches.FancyBboxPatch(
        (0.30, 12.08), 4.95, 0.67,
        boxstyle="round,pad=0.0,rounding_size=0.10",
        fc=s1_hdr, ec=s1_border, lw=2.0, zorder=2
    )
    ax.add_patch(s1_hdr_box)
    ax.text(2.775, 12.51, "STAGE 1: IF  (INSTRUCTION FETCH)",
            ha='center', va='center', fontsize=10.2, fontweight='bold', color="#FFFFFF", zorder=3)
    ax.text(2.775, 12.23, "Program Counter, AHB-Lite Instruction Master & Fetch Skid Buffer",
            ha='center', va='center', fontsize=7.3, color="#DBEAFE", zorder=3)

    # Stage 2 Container: x = 6.05 to 16.15
    s2_box = patches.FancyBboxPatch(
        (6.05, 2.60), 10.10, 10.15,
        boxstyle="round,pad=0.0,rounding_size=0.10",
        fc=s2_bg, ec=s2_border, lw=2.2, zorder=1
    )
    ax.add_patch(s2_box)
    s2_hdr_box = patches.FancyBboxPatch(
        (6.05, 12.08), 10.10, 0.67,
        boxstyle="round,pad=0.0,rounding_size=0.10",
        fc=s2_hdr, ec=s2_border, lw=2.0, zorder=2
    )
    ax.add_patch(s2_hdr_box)
    ax.text(11.10, 12.51, "STAGE 2: ID / EX  (DECODE, REGISTER READ, EARLY BRANCH & MULTI-UNIT EXECUTE)",
            ha='center', va='center', fontsize=10.2, fontweight='bold', color="#FFFFFF", zorder=3)
    ax.text(11.10, 12.23, "Instruction Decoder, 32×32 RegFile w/ Write-Through Bypass, RAW Forwarding MUXes, Early Branch Unit & Decoupled ALU",
            ha='center', va='center', fontsize=7.3, color="#CCFBF1", zorder=3)

    # Stage 3 Container: x = 16.95 to 22.10
    s3_box = patches.FancyBboxPatch(
        (16.95, 2.60), 5.15, 10.15,
        boxstyle="round,pad=0.0,rounding_size=0.10",
        fc=s3_bg, ec=s3_border, lw=2.2, zorder=1
    )
    ax.add_patch(s3_box)
    s3_hdr_box = patches.FancyBboxPatch(
        (16.95, 12.08), 5.15, 0.67,
        boxstyle="round,pad=0.0,rounding_size=0.10",
        fc=s3_hdr, ec=s3_border, lw=2.0, zorder=2
    )
    ax.add_patch(s3_hdr_box)
    ax.text(19.525, 12.51, "STAGE 3: MEM / WB  (MEMORY & WRITEBACK)",
            ha='center', va='center', fontsize=10.2, fontweight='bold', color="#FFFFFF", zorder=3)
    ax.text(19.525, 12.23, "Store Formatter, AHB Data Master FSM, Load Aligner & Writeback MUX",
            ha='center', va='center', fontsize=7.3, color="#FEF3C7", zorder=3)

    # Vertical Stage Divide Dashed Lines
    ax.plot([5.65, 5.65], [2.45, 12.82], color="#475569", lw=1.5, ls="--", zorder=1)
    ax.plot([16.55, 16.55], [2.45, 12.82], color="#475569", lw=1.5, ls="--", zorder=1)

    # =========================================================================
    # 3. INTER-STAGE PIPELINE REGISTER PILLARS (IF/ID & EX/MEM)
    # =========================================================================
    # --- IF/ID PIPELINE REGISTER (x = 5.35 to 5.95, y = 2.60 to 12.75) ---
    ifid_pillar = patches.FancyBboxPatch(
        (5.35, 2.60), 0.60, 10.15,
        boxstyle="round,pad=0.0,rounding_size=0.06",
        fc=reg_bg, ec=reg_border, lw=2.0, zorder=3
    )
    ax.add_patch(ifid_pillar)
    ax.text(5.65, 12.38, "IF / ID\nREG", ha='center', va='center',
            fontsize=8.0, fontweight='bold', color="#F8FAFC", zorder=4)

    # 1. if_id_pc[31:0]
    ax.add_patch(patches.FancyBboxPatch(
        (5.40, 9.10), 0.50, 1.55, boxstyle="round,pad=0.0,rounding_size=0.04",
        fc=reg_cell_bg, ec=reg_cell_ec, lw=1.1, zorder=4
    ))
    ax.text(5.65, 9.875, "if_id_pc\n[31:0]", ha='center', va='center',
            fontsize=6.8, fontweight='bold', color="#93C5FD", rotation=90, zorder=5)

    # 2. if_id_instr[31:0]
    ax.add_patch(patches.FancyBboxPatch(
        (5.40, 6.25), 0.50, 2.50, boxstyle="round,pad=0.0,rounding_size=0.04",
        fc=reg_cell_bg, ec=reg_cell_ec, lw=1.1, zorder=4
    ))
    ax.text(5.65, 7.50, "if_id_instr [31:0]\n(Instruction Latch)", ha='center', va='center',
            fontsize=6.8, fontweight='bold', color="#FDE68A", rotation=90, zorder=5)

    # 3. IF/ID Control & Flush status cell
    ax.add_patch(patches.FancyBboxPatch(
        (5.40, 3.25), 0.50, 2.65, boxstyle="round,pad=0.0,rounding_size=0.04",
        fc="#0F172A", ec="#64748B", lw=1.0, zorder=4
    ))
    ax.text(5.65, 4.575, "EN: if_id_enable\nFLUSH → NOP\n(0x00000013)", ha='center', va='center',
            fontsize=6.3, fontweight='bold', color="#FCA5A5", rotation=90, zorder=5)

    draw_clock_triangle(ax, 5.65, 2.60, size=0.13, ec="#F8FAFC", fc="#38BDF8", zorder=5)
    ax.text(5.65, 2.86, "CLK", ha='center', va='center', fontsize=6.0, fontweight='bold', color="#38BDF8", zorder=5)

    # --- EX/MEM PIPELINE REGISTER (x = 16.25 to 16.85, y = 2.60 to 12.75) ---
    exmem_pillar = patches.FancyBboxPatch(
        (16.25, 2.60), 0.60, 10.15,
        boxstyle="round,pad=0.0,rounding_size=0.06",
        fc=reg_bg, ec=reg_border, lw=2.0, zorder=3
    )
    ax.add_patch(exmem_pillar)
    ax.text(16.55, 12.38, "EX / MEM\nREG", ha='center', va='center',
            fontsize=7.6, fontweight='bold', color="#F8FAFC", zorder=4)

    # 1. Control signals latch
    ax.add_patch(patches.FancyBboxPatch(
        (16.30, 9.20), 0.50, 1.75, boxstyle="round,pad=0.0,rounding_size=0.04",
        fc=reg_cell_bg, ec=reg_cell_ec, lw=1.1, zorder=4
    ))
    ax.text(16.55, 10.075, "ex_mem_ctrl\ninstr_type[3:0]\nload_size[2:0]\nwrite_en / en_wr", ha='center', va='center',
            fontsize=5.8, fontweight='bold', color="#A7F3D0", rotation=90, zorder=5)

    # 2. ex_mem_write_reg[4:0]
    ax.add_patch(patches.FancyBboxPatch(
        (16.30, 7.70), 0.50, 1.30, boxstyle="round,pad=0.0,rounding_size=0.04",
        fc=reg_cell_bg, ec=reg_cell_ec, lw=1.1, zorder=4
    ))
    ax.text(16.55, 8.35, "ex_mem_write_reg\nrd [4:0]", ha='center', va='center',
            fontsize=6.2, fontweight='bold', color="#DDD6FE", rotation=90, zorder=5)

    # 3. ex_mem_alu_result[31:0]
    ax.add_patch(patches.FancyBboxPatch(
        (16.30, 5.80), 0.50, 1.70, boxstyle="round,pad=0.0,rounding_size=0.04",
        fc=reg_cell_bg, ec=reg_cell_ec, lw=1.1, zorder=4
    ))
    ax.text(16.55, 6.65, "ex_mem_alu_result\n[31:0]", ha='center', va='center',
            fontsize=6.4, fontweight='bold', color="#FDE68A", rotation=90, zorder=5)

    # 4. ex_mem_write_data[31:0]
    ax.add_patch(patches.FancyBboxPatch(
        (16.30, 4.20), 0.50, 1.40, boxstyle="round,pad=0.0,rounding_size=0.04",
        fc=reg_cell_bg, ec=reg_cell_ec, lw=1.1, zorder=4
    ))
    ax.text(16.55, 4.90, "ex_mem_write_data\n[31:0] (Store rs2)", ha='center', va='center',
            fontsize=6.1, fontweight='bold', color="#BAE6FD", rotation=90, zorder=5)

    # 5. EX/MEM Control & Bubble status cell
    ax.add_patch(patches.FancyBboxPatch(
        (16.30, 2.98), 0.50, 1.05, boxstyle="round,pad=0.0,rounding_size=0.04",
        fc="#0F172A", ec="#64748B", lw=1.0, zorder=4
    ))
    ax.text(16.55, 3.505, "EN: !freeze_all\nCLR: insert_bubble", ha='center', va='center',
            fontsize=5.8, fontweight='bold', color="#C4B5FD", rotation=90, zorder=5)

    draw_clock_triangle(ax, 16.55, 2.60, size=0.13, ec="#F8FAFC", fc="#38BDF8", zorder=5)
    ax.text(16.55, 2.86, "CLK", ha='center', va='center', fontsize=6.0, fontweight='bold', color="#38BDF8", zorder=5)

    # =========================================================================
    # 4. STAGE 1 (IF) FUNCTIONAL BLOCKS (x = 0.30 to 5.25)
    # =========================================================================
    # 4.1 PC Target MUX (Trapezoid)
    draw_mux_trapezoid(
        ax, x=0.55, y=7.65, w=0.62, h=1.45,
        label="PC\nMUX", sublabel="0: pc+4\n1: target",
        fc="#DBEAFE", ec=s1_border, lw=1.6, zorder=4
    )

    # 4.2 Program Counter (program_counter.v)
    draw_box(
        ax, x=1.45, y=7.55, w=1.65, h=1.65,
        title="Program Counter (PC)",
        subtitle="program_counter.v",
        details=[
            "32-bit Sync Register",
            "Reset: 0x0000_0000",
            "EN: pc_enable | HALT: !en"
        ],
        fc="#FFFFFF", ec=s1_border, header_bg=s1_border, header_h=0.34,
        title_size=8.1, sub_size=6.9, detail_size=6.4
    )
    draw_clock_triangle(ax, 2.275, 7.55, size=0.11, ec=s1_border, fc="#DBEAFE", zorder=5)

    # 4.3 PC + 4 Adder Unit
    draw_box(
        ax, x=1.55, y=9.65, w=1.45, h=0.92,
        title="PC + 4 Adder",
        subtitle="Sequential Incrementer",
        details=["pc_next = pc + 32'd4"],
        fc="#FFFFFF", ec="#2563EB", lw=1.4,
        title_size=8.0, sub_size=6.6, detail_size=6.4
    )

    # 4.4 Instruction Memory / AHB-Lite Read Engine (instruction_mem.v)
    draw_box(
        ax, x=0.55, y=4.75, w=2.55, h=2.20,
        title="Instruction Memory / ROM",
        subtitle="instruction_mem.v (4096 × 32-bit)",
        details=[
            "AHB-Lite Pipelined Read Slave / Bus",
            "Address Phase: HADDR[13:2], HTRANS[1]",
            "Data Phase: HRDATA[31:0], HREADY",
            "Default / Uninit Word: NOP (0x00000013)"
        ],
        fc="#FFFFFF", ec=s1_border, header_bg=s1_border, header_h=0.34,
        title_size=8.1, sub_size=6.9, detail_size=6.3
    )

    # 4.5 External AHB-Lite Instruction Master Interface Block
    draw_box(
        ax, x=0.55, y=2.95, w=2.55, h=1.35,
        title="AHB-Lite Instruction Master Port",
        subtitle="Read-Only Master Interface (instr_*)",
        details=[
            "Out: instr_haddr[31:0], instr_htrans[1:0]",
            "Tie-offs: hwrite=0, hsize=3'b010 (32-bit)",
            "In: instr_hrdata[31:0], instr_hready, hresp"
        ],
        fc="#E0F2FE", ec=c_ahb, lw=1.5,
        title_color="#0C4A6E", sub_color="#0369A1", detail_color="#0F172A",
        title_size=7.7, sub_size=6.5, detail_size=6.1
    )

    # 4.6 Fetch Tracker & Skid Buffer Unit (top_piplined.v)
    draw_box(
        ax, x=3.40, y=4.75, w=1.70, h=4.45,
        title="Fetch Tracker &\nSkid Buffer",
        subtitle="Decoupled Bus Latch",
        details=[
            "• fetch_pc [31:0]",
            "• fetch_valid (1-bit)",
            "───────────────",
            "• skid_instr [31:0]",
            "• skid_pc [31:0]",
            "• skid_valid (1-bit)",
            "───────────────",
            "Captures in-flight",
            "instr_hrdata when",
            "stall_stage1_2=1",
            "& instr_hready=1;",
            "Flushes to NOP on",
            "branch_taken | jump"
        ],
        fc="#FFFFFF", ec=s1_border, header_bg="#1E3A8A", header_h=0.46,
        title_size=7.9, sub_size=6.8, detail_size=6.2
    )

    # =========================================================================
    # 5. STAGE 2 (ID/EX) FUNCTIONAL BLOCKS (x = 6.05 to 16.15)
    # =========================================================================
    # Open vertical routing corridors in Stage 2:
    #   Corridor A: x = 6.14 (between IF/ID Reg and Sub-col 2A)
    #   Corridor B: x = 8.92 to 9.10 (between Sub-col 2A [x=6.28..8.78] and Sub-col 2B [x=9.22..11.22])
    #   Corridor C: x = 11.34 to 11.50 (between Sub-col 2B [x=9.22..11.22] and Sub-col 2C [x=11.62..15.95])
    #   Corridor D: x = 16.06 (between Sub-col 2C and EX/MEM Reg)
    # Open horizontal routing corridors in Stage 2:
    #   Top Track 1 (Branch Feedback): y = 11.42
    #   Top Track 2 (Control Bus):     y = 10.88
    #   Top Track 3 (if_id_pc Bus):    y = 10.62
    #   Middle Track (rd / rs1 / rs2): y = 8.15
    #   Mid-Low Track (fwd_a / fwd_b): y = 5.32
    #   Bottom Track (Store Data):     y = 2.78

    # --- Sub-column 2A: Decode, Register File, Immediate Gen (x = 6.28 to 8.78) ---
    # 5.1 Control Unit & Decoder (control_unit.v)
    draw_box(
        ax, x=6.28, y=8.35, w=2.50, h=2.12,
        title="Control Unit & Decoder",
        subtitle="control_unit.v (RV32IM Decoder)",
        details=[
            "Decodes opcode[6:0], funct3, funct7",
            "• reg_sel_a[4:0] (rs1), reg_sel_b[4:0] (rs2)",
            "• write_reg[4:0] (rd), en_write, write_en",
            "• alu_op[4:0], alu_en, instr_type[3:0], load_size[2:0]"
        ],
        fc="#FFFFFF", ec=s2_border, header_bg=s2_border, header_h=0.34,
        title_size=8.2, sub_size=6.8, detail_size=6.2
    )

    # 5.2 Register File (register_file.v)
    draw_box(
        ax, x=6.28, y=5.15, w=2.50, h=2.80,
        title="Register File (32 × 32-bit GPR)",
        subtitle="register_file.v  (x0 Hardwired to 0)",
        details=[
            "• Dual Async Read Ports:",
            "  read_reg1 → read_data1[31:0]",
            "  read_reg2 → read_data2[31:0]",
            "• Sync Write Port (on posedge clk):",
            "  write_reg[4:0], write_data[31:0]",
            "• Internal Write-Through Bypass:",
            "  Same-cycle rd == rs1/rs2 forwards",
            "  write_data in 0 cycles"
        ],
        fc="#FFFFFF", ec=s2_border, header_bg=s2_border, header_h=0.34,
        title_size=8.0, sub_size=6.7, detail_size=6.2
    )
    draw_clock_triangle(ax, 7.53, 5.15, size=0.11, ec=s2_border, fc="#CCFBF1", zorder=5)

    # 5.3 Immediate Extractor & Sign-Extender
    draw_box(
        ax, x=6.28, y=3.02, w=2.50, h=1.72,
        title="Immediate Generator & Sign-Ext",
        subtitle="I / S / B / U / J-Type Formatter",
        details=[
            "• Sign-Ext 12/20-bit: {{12{imm[19]}}, imm}",
            "• Upper Imm (LUI/AUIPC): {imm, 12'h000}",
            "• Branch/JAL Scaled Offset: imm << 1"
        ],
        fc="#FFFFFF", ec="#0D9488", header_bg="#0D9488", header_h=0.33,
        title_size=7.9, sub_size=6.7, detail_size=6.2
    )

    # --- Sub-column 2B: RAW Forwarding MUXes & ALU Input MUXes (x = 9.22 to 11.22) ---
    # 5.4 RAW Operand Forwarding Unit & MUXes
    draw_box(
        ax, x=9.22, y=5.55, w=2.00, h=2.40,
        title="RAW Forwarding\nUnit & MUXes",
        subtitle="Stage 3 → Stage 2 Bypass",
        details=[
            "forward_a: ex_mem_rd == rs1",
            "forward_b: ex_mem_rd == rs2",
            "(when ex_mem_en_write & rd!=0)",
            "─────────────────",
            "Outputs:",
            "• fwd_data_a [31:0]",
            "• fwd_data_b [31:0]"
        ],
        fc="#FFFFFF", ec=c_fwd, header_bg=c_fwd, header_h=0.42,
        title_size=7.8, sub_size=6.6, detail_size=6.1
    )

    # 5.5 ALU Input Operand MUXes (alu_A & alu_B)
    draw_box(
        ax, x=9.22, y=3.02, w=2.00, h=2.12,
        title="ALU Operand MUXes",
        subtitle="alu_A[31:0] & alu_B[31:0]",
        details=[
            "alu_A MUX:",
            "• fwd_data_a (Default)",
            "• if_id_pc (AUIPC/JAL/JALR)",
            "alu_B MUX:",
            "• fwd_data_b (R / B-type)",
            "• Sign-Ext Imm / Upper Imm",
            "• 32'd4 (JAL / JALR Link)"
        ],
        fc="#FFFFFF", ec="#0D9488", header_bg="#0F766E", header_h=0.33,
        title_size=7.8, sub_size=6.6, detail_size=6.0
    )

    # --- Sub-column 2C: Early Branch Unit & Decoupled ALU Subsystem (x = 11.62 to 15.95) ---
    # 5.6 Early Branch & Jump Evaluation Unit (y = 8.85 to 10.47)
    draw_box(
        ax, x=11.62, y=8.85, w=4.33, h=1.62,
        title="Stage-2 Early Branch & Jump Evaluation Unit",
        subtitle="0-Cycle Not-Taken  |  1-Cycle Flush if Taken (BEQ..BGEU, JAL, JALR)",
        details=[
            "• Condition Eval: zero_flag, slt_result, sltu_result + load_size[2:0]",
            "• Target Adder: if_id_pc + imm (Branch/JAL) or (fwd_data_a + imm) & ~1 (JALR)",
            "• Outputs branch_target[31:0] & asserts branch_taken || jump to Stage 1"
        ],
        fc="#FEF2F2", ec=c_branch, header_bg=c_branch, header_h=0.33,
        title_size=8.2, sub_size=6.5, detail_size=6.1,
        sub_color="#991B1B", detail_color="#7F1D1D"
    )

    # 5.7 Decoupled ALU Subsystem Outer Container (alu.sv) (y = 3.02 to 8.45)
    alu_container = patches.FancyBboxPatch(
        (11.62, 3.02), 4.33, 5.43,
        boxstyle="round,pad=0.0,rounding_size=0.08",
        fc="#E6FFFA", ec="#0F766E", lw=1.9, zorder=2
    )
    ax.add_patch(alu_container)
    alu_hdr = patches.FancyBboxPatch(
        (11.62, 8.07), 4.33, 0.38,
        boxstyle="round,pad=0.0,rounding_size=0.08",
        fc="#134E4A", ec="#0F766E", lw=1.6, zorder=3
    )
    ax.add_patch(alu_hdr)
    ax.text(13.35, 8.26, "DECOUPLED ALU SUBSYSTEM (alu.sv)",
            ha='center', va='center', fontsize=7.8, fontweight='bold', color="#FFFFFF", zorder=4)

    # Inside alu.sv:
    # (a) Issue Demux (left vertical bar inside ALU)
    draw_box(
        ax, x=11.74, y=3.18, w=0.62, h=4.72,
        title="ISSUE\nDEMUX",
        subtitle="alu_op\n[4:0]",
        details=[
            "is_int",
            "────",
            "is_mul",
            "────",
            "is_div"
        ],
        fc="#CCFBF1", ec="#0F766E", lw=1.3,
        title_size=6.9, sub_size=6.2, detail_size=6.0
    )

    # (b) Unit 1: 1-Cycle Integer ALU (alu_int.sv)
    draw_box(
        ax, x=12.54, y=6.50, w=2.44, h=1.40,
        title="1-Cycle Integer ALU (alu_int.sv)",
        subtitle="Combinational Datapath (CPI = 1.0)",
        details=[
            "ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND, LUI",
            "Generates zero_flag, slt_result, sltu_result & carry"
        ],
        fc="#FFFFFF", ec="#1D4ED8", header_bg="#1D4ED8", header_h=0.29,
        title_size=7.4, sub_size=6.4, detail_size=5.9
    )

    # (c) Unit 2: 2-Cycle Pipelined Multiplier (multiplier.sv)
    draw_box(
        ax, x=12.54, y=4.84, w=2.44, h=1.40,
        title="2-Cycle Multiplier (multiplier.sv)",
        subtitle="33×33-bit Signed / Unsigned Pipeline",
        details=[
            "RV32M: MUL, MULH, MULHSU, MULHU",
            "FSM: M_IDLE → M_PIPE → M_DONE (mul_busy, mul_done)"
        ],
        fc="#FFFFFF", ec="#B45309", header_bg="#B45309", header_h=0.29,
        title_size=7.4, sub_size=6.4, detail_size=5.9
    )

    # (d) Unit 3: 32-Cycle Iterative Divider (divider.sv)
    draw_box(
        ax, x=12.54, y=3.18, w=2.44, h=1.40,
        title="32-Cycle Divider (divider.sv)",
        subtitle="Non-Restoring + 1-Cycle Fast Exit",
        details=[
            "RV32M: DIV, DIVU, REM, REMU (64-bit Shift-Sub)",
            "1-Cycle Fast Exit: B == 0 & INT_MIN / -1"
        ],
        fc="#FFFFFF", ec="#B91C1C", header_bg="#B91C1C", header_h=0.29,
        title_size=7.4, sub_size=6.4, detail_size=5.9
    )

    # (e) ALU Output MUX & Scoreboard (right vertical bar inside ALU)
    draw_box(
        ax, x=15.16, y=3.18, w=0.66, h=4.72,
        title="ALU\nMUX",
        subtitle="active\nunit\n[1:0]",
        details=[
            "00: INT",
            "01: MUL",
            "10: DIV",
            "─────",
            "alu_busy",
            "alu_done"
        ],
        fc="#CCFBF1", ec="#0F766E", lw=1.3,
        title_size=6.9, sub_size=6.1, detail_size=5.9
    )

    # =========================================================================
    # 6. STAGE 3 (MEM/WB) FUNCTIONAL BLOCKS (x = 16.95 to 22.10)
    # =========================================================================
    # 6.1 Store Sub-Word Formatter & HSIZE Decoder
    draw_box(
        ax, x=17.18, y=8.90, w=2.82, h=1.80,
        title="Store Formatter & HSIZE Calc",
        subtitle="Sub-Word Write Lane Replication",
        details=[
            "• SB (Byte): {4{write_data[7:0]}}  (hsize=000)",
            "• SH (Half): {2{write_data[15:0]}} (hsize=001)",
            "• SW (Word): write_data[31:0]      (hsize=010)",
            "• Qualifies dmem_req = is_load || write_en"
        ],
        fc="#FFFFFF", ec=s3_border, header_bg=s3_border, header_h=0.33,
        title_size=7.9, sub_size=6.7, detail_size=6.1
    )

    # 6.2 AHB Data Master FSM & Data RAM (data_mem.v)
    draw_box(
        ax, x=17.18, y=6.05, w=2.82, h=2.20,
        title="AHB Data Master FSM & Data RAM",
        subtitle="D_IDLE / D_DATA FSM  +  data_mem.v (4096×32)",
        details=[
            "• D_IDLE: Drives NONSEQ Addr Phase (hbusreq=1)",
            "• D_DATA: Executes Data Phase; waits on HREADY",
            "• Byte/Halfword Write Strobe Steering in RAM",
            "• Asserts stall_dmem to freeze core on wait-state"
        ],
        fc="#FFFFFF", ec=s3_border, header_bg="#78350F", header_h=0.33,
        title_size=7.9, sub_size=6.6, detail_size=6.1
    )

    # 6.3 External AHB Data Master Port Interface Badge
    draw_box(
        ax, x=17.18, y=4.50, w=2.82, h=1.18,
        title="AMBA AHB Data Master Port (data_*)",
        subtitle="Full Read/Write Bus Master Interface",
        details=[
            "Out: hbusreq, htrans[1:0], haddr[31:0], hwrite, hsize, hwdata",
            "In:  data_hgrant, data_hrdata[31:0], data_hready, data_hresp"
        ],
        fc="#E0F2FE", ec=c_ahb, lw=1.5,
        title_color="#0C4A6E", sub_color="#0369A1", detail_color="#0F172A",
        title_size=7.5, sub_size=6.4, detail_size=5.9
    )

    # 6.4 Load Data Shifter & Sign/Zero Extender
    draw_box(
        ax, x=17.18, y=2.85, w=2.82, h=1.32,
        title="Load Shifter & Sign/Zero Extender",
        subtitle="Byte/Halfword Extraction (data_hrdata >> 8*addr[1:0])",
        details=[
            "• LB / LH: Sign-extended from bit 7 / bit 15 to 32-bit",
            "• LBU / LHU: Zero-extended to 32-bit   • LW: 32-bit Word"
        ],
        fc="#FFFFFF", ec=s3_border, header_bg=s3_border, header_h=0.30,
        title_size=7.7, sub_size=6.4, detail_size=6.0
    )

    # 6.5 Writeback Selector MUX
    draw_mux_trapezoid(
        ax, x=20.48, y=4.80, w=1.32, h=2.95,
        label="WRITEBACK\nMUX",
        sublabel="0: ex_mem_alu_result\n1: aligned_load_data\n(sel: is_load)\n───────────\nwrite_back_data\n[31:0]",
        fc="#FEF3C7", ec=s3_border, lw=1.8, zorder=4
    )

    # =========================================================================
    # 7. GLOBAL HAZARD DETECTION, SCOREBOARD & STALL CONTROLLER (y = 0.25 to 1.55)
    # =========================================================================
    hazard_outer = patches.FancyBboxPatch(
        (0.30, 0.25), 21.80, 1.30,
        boxstyle="round,pad=0.0,rounding_size=0.08",
        fc="#F5F3FF", ec=c_stall, lw=2.0, zorder=2
    )
    ax.add_patch(hazard_outer)
    hazard_hdr = patches.FancyBboxPatch(
        (0.30, 1.20), 21.80, 0.35,
        boxstyle="round,pad=0.0,rounding_size=0.08",
        fc="#4C1D95", ec=c_stall, lw=1.6, zorder=3
    )
    ax.add_patch(hazard_hdr)
    ax.text(
        11.20, 1.375,
        "GLOBAL HAZARD DETECTION, SCOREBOARD & PIPELINE STALL CONTROLLER (top_piplined.v)",
        ha='center', va='center', fontsize=8.8, fontweight='bold', color="#FFFFFF", zorder=4
    )

    draw_box(
        ax, x=0.55, y=0.36, w=4.75, h=0.74,
        title="1. Instruction Bus Wait Detector (stall_imem)",
        subtitle="Trigger: fetch_valid && !instr_hready",
        details=["Action: Holds PC & IF/ID; Skid Buffer captures in-flight instruction"],
        fc="#FFFFFF", ec="#6D28D9", lw=1.2, title_color="#4C1D95",
        title_size=7.3, sub_size=6.4, detail_size=6.0
    )
    draw_box(
        ax, x=5.60, y=0.36, w=5.25, h=0.74,
        title="2. Load-Use Data Hazard Interlock (stall_load_use)",
        subtitle="Trigger: (ex_mem_instr_type == LOAD) && (ex_mem_rd == rs1 || rs2)",
        details=["Action: Stalls PC & IF/ID for 1 cycle; asserts insert_bubble into EX/MEM"],
        fc="#FFFFFF", ec="#6D28D9", lw=1.2, title_color="#4C1D95",
        title_size=7.3, sub_size=6.4, detail_size=6.0
    )
    draw_box(
        ax, x=11.15, y=0.36, w=5.25, h=0.74,
        title="3. Multi-Cycle ALU Scoreboard Interlock (stall_alu_busy)",
        subtitle="Trigger: alu_busy == 1 (mul_busy || div_busy)",
        details=["Action: Stalls Stage 1 & Stage 2; injects NOP bubbles into EX/MEM until alu_done"],
        fc="#FFFFFF", ec="#6D28D9", lw=1.2, title_color="#4C1D95",
        title_size=7.3, sub_size=6.4, detail_size=6.0
    )
    draw_box(
        ax, x=16.70, y=0.36, w=5.15, h=0.74,
        title="4. Data Memory Bus Wait Freeze (freeze_all = stall_dmem)",
        subtitle="Trigger: (d_state == D_IDLE) ? dmem_req : !data_hready",
        details=["Action: Freezes PC, IF/ID, EX/MEM & RegFile Write Port across entire pipeline"],
        fc="#FFFFFF", ec="#6D28D9", lw=1.2, title_color="#4C1D95",
        title_size=7.3, sub_size=6.4, detail_size=6.0
    )

    # =========================================================================
    # 8. ORTHOGONAL DATAPATH & CONTROL ROUTING (STRICT CHANNEL ROUTING)
    # =========================================================================

    # --- STAGE 1 INTERNAL WIRES ---
    # PC MUX -> PC
    draw_ortho_arrow(ax, [(1.17, 8.38), (1.45, 8.38)], color=c_wire, lw=1.7,
                     label="d_in", label_pos=(1.31, 8.58), label_size=6.1)
    # PC -> PC+4 Adder (up)
    draw_ortho_arrow(ax, [(2.275, 9.20), (2.275, 9.65)], color=c_wire, lw=1.6)
    # PC+4 Adder -> PC MUX (input 0) via x=1.28 corridor
    draw_ortho_arrow(ax, [(1.55, 10.11), (1.28, 10.11), (1.28, 8.80), (0.55, 8.80)],
                     color=c_wire, lw=1.5, label="pc + 4", label_pos=(1.02, 9.52), label_size=6.3)
    # PC -> Fetch Tracker / Skid Buffer (pc[31:0])
    draw_ortho_arrow(ax, [(3.10, 8.38), (3.40, 8.38)], color=c_wire, lw=1.7,
                     label="pc[31:0]", label_pos=(3.25, 8.62), label_size=6.1)
    draw_junction_dot(ax, 3.22, 8.38, color=c_wire)
    # PC -> Instruction Memory (instr_haddr = pc)
    draw_ortho_arrow(ax, [(3.22, 8.38), (3.22, 7.22), (1.82, 7.22), (1.82, 6.95)],
                     color=s1_border, lw=1.5, label="instr_haddr = pc[31:0]", label_pos=(2.30, 7.36), label_size=6.2)
    # Instruction Memory <-> AHB-Lite Instruction Master Port
    draw_ortho_arrow(ax, [(1.35, 4.75), (1.35, 4.30)], color=c_ahb, lw=1.6,
                     label="HADDR / HTRANS", label_pos=(0.98, 4.52), label_size=5.9)
    draw_ortho_arrow(ax, [(2.30, 4.30), (2.30, 4.75)], color=c_ahb, lw=1.6,
                     label="HRDATA / HREADY", label_pos=(2.70, 4.52), label_size=5.9)
    # Instruction Memory -> Fetch Tracker & Skid Buffer (instr_hrdata[31:0])
    draw_ortho_arrow(ax, [(3.10, 5.85), (3.40, 5.85)], color=s1_border, lw=1.7,
                     label="hrdata", label_pos=(3.25, 6.08), label_size=6.0)
    # Fetch Tracker & Skid Buffer -> IF/ID Register (pc & instr)
    draw_ortho_arrow(ax, [(5.10, 8.85), (5.24, 8.85), (5.24, 9.875), (5.40, 9.875)], color=c_wire, lw=1.7)
    draw_ortho_arrow(ax, [(5.10, 7.50), (5.40, 7.50)], color=c_wire, lw=1.8)

    # --- STAGE 2 INTERNAL WIRES (STRICTLY IN OPEN CORRIDORS) ---
    # 1. if_id_pc[31:0] from IF/ID (x=5.90, y=9.875) -> up in Corridor A (x=6.12) to Track 3 (y=10.64) -> across to Corridor C (x=11.38)
    draw_ortho_arrow(
        ax,
        [(5.90, 9.875), (6.12, 9.875), (6.12, 10.64), (11.38, 10.64), (11.38, 9.95), (11.62, 9.95)],
        color=c_wire, lw=1.5, label="if_id_pc[31:0]", label_pos=(8.80, 10.64), label_size=6.3
    )
    draw_junction_dot(ax, 11.38, 9.95, color=c_wire)
    # Branch of if_id_pc down Corridor C (x=11.38) to ALU Operand MUXes (y=4.70)
    draw_ortho_arrow(
        ax, [(11.38, 9.95), (11.38, 4.70), (11.22, 4.70)],
        color=c_wire, lw=1.4
    )

    # 2. if_id_instr[31:0] from IF/ID (x=5.90, y=7.50) -> Corridor A (x=6.14) -> Control Unit, RegFile, Immediate Gen
    draw_ortho_arrow(ax, [(5.90, 7.50), (6.14, 7.50), (6.14, 9.35), (6.28, 9.35)], color=c_wire, lw=1.7)
    draw_junction_dot(ax, 6.14, 7.50, color=c_wire)
    draw_ortho_arrow(ax, [(6.14, 7.50), (6.28, 7.50)], color=c_wire, lw=1.7)
    draw_ortho_arrow(ax, [(6.14, 7.50), (6.14, 3.88), (6.28, 3.88)], color=c_wire, lw=1.6)

    # 3. Control Unit -> Register File (rs1, rs2) in Middle Track (y=8.15)
    draw_ortho_arrow(ax, [(7.53, 8.35), (7.53, 7.95)], color=s2_border, lw=1.5,
                     label="rs1, rs2 [4:0]", label_pos=(8.08, 8.15), label_size=6.2)

    # 4. Control Unit -> EX/MEM Register (ctrl bus) via Top Track 2 (y=10.92)
    draw_ortho_arrow(
        ax,
        [(7.53, 10.47), (7.53, 10.92), (16.10, 10.92), (16.10, 10.075), (16.30, 10.075)],
        color=s2_border, lw=1.5,
        label="ctrl (instr_type[3:0], load_size[2:0], write_en, en_write)",
        label_pos=(11.95, 10.92), label_size=6.3
    )

    # 5. Control Unit -> EX/MEM Register (write_reg rd[4:0]) via Middle Track (y=8.55)
    draw_ortho_arrow(
        ax,
        [(8.78, 8.55), (16.06, 8.55), (16.06, 8.35), (16.30, 8.35)],
        color="#6D28D9", lw=1.4, ls="--",
        label="write_reg (rd[4:0])", label_pos=(10.22, 8.55), label_size=6.2
    )

    # 6. Register File -> RAW Forwarding MUXes (read_data1, read_data2) across Corridor B
    draw_ortho_arrow(ax, [(8.78, 7.15), (9.22, 7.15)], color=c_wire, lw=1.6,
                     label="rdata1", label_pos=(9.00, 7.36), label_size=6.0)
    draw_ortho_arrow(ax, [(8.78, 6.35), (9.22, 6.35)], color=c_wire, lw=1.6,
                     label="rdata2", label_pos=(9.00, 6.56), label_size=6.0)

    # 7. Control Unit imm[19:0] -> Early Branch Unit (y=9.25) & Immediate Sign-Extender -> ALU Operand MUXes
    draw_ortho_arrow(
        ax,
        [(8.78, 9.25), (11.62, 9.25)],
        color="#0D9488", lw=1.4, ls="--",
        label="imm[19:0]", label_pos=(10.22, 9.25), label_size=6.2
    )
    draw_ortho_arrow(ax, [(8.78, 3.60), (9.22, 3.60)], color=c_wire, lw=1.6,
                     label="imm_ext", label_pos=(9.00, 3.38), label_size=5.9)

    # 8. RAW Forwarding MUXes -> ALU Operand MUXes (fwd_data_a, fwd_data_b)
    draw_ortho_arrow(ax, [(10.22, 5.55), (10.22, 5.14)], color=c_wire, lw=1.6,
                     label="fwd_a / fwd_b", label_pos=(10.68, 5.34), label_size=6.1)
    # fwd_data_a -> Early Branch Unit (for JALR target) via Corridor C (x=11.30)
    draw_ortho_arrow(ax, [(11.22, 7.10), (11.30, 7.10), (11.30, 9.58), (11.62, 9.58)],
                     color=c_wire, lw=1.3)
    # fwd_data_b -> EX/MEM write_data (Store data bypass) via Corridor C (x=11.30) and Bottom Track (y=2.72)
    draw_ortho_arrow(
        ax,
        [(11.22, 6.00), (11.30, 6.00), (11.30, 2.72), (16.12, 2.72), (16.12, 4.90), (16.30, 4.90)],
        color=c_wire, lw=1.4, label="fwd_data_b[31:0] (Store Data)", label_pos=(13.75, 2.84), label_size=6.2
    )

    # 9. ALU Operand MUXes -> ALU Issue Demux (alu_A, alu_B)
    draw_ortho_arrow(ax, [(11.22, 4.25), (11.74, 4.25)], color=c_wire, lw=1.7,
                     label="A[31:0]", label_pos=(11.48, 4.46), label_size=6.0)
    draw_ortho_arrow(ax, [(11.22, 3.55), (11.74, 3.55)], color=c_wire, lw=1.7,
                     label="B[31:0]", label_pos=(11.48, 3.34), label_size=6.0)

    # 10. Inside Decoupled ALU Subsystem:
    draw_ortho_arrow(ax, [(12.36, 7.20), (12.54, 7.20)], color="#1D4ED8", lw=1.5)
    draw_ortho_arrow(ax, [(12.36, 5.54), (12.54, 5.54)], color="#B45309", lw=1.5)
    draw_ortho_arrow(ax, [(12.36, 3.88), (12.54, 3.88)], color="#B91C1C", lw=1.5)

    draw_ortho_arrow(ax, [(14.98, 7.20), (15.16, 7.20)], color="#1D4ED8", lw=1.5)
    draw_ortho_arrow(ax, [(14.98, 5.54), (15.16, 5.54)], color="#B45309", lw=1.5)
    draw_ortho_arrow(ax, [(14.98, 3.88), (15.16, 3.88)], color="#B91C1C", lw=1.5)

    # 1-Cycle INT ALU -> Early Branch Unit (zero_flag, slt_result, sltu_result) at x=14.80 (clears header text)
    draw_ortho_arrow(ax, [(14.80, 7.90), (14.80, 8.85)], color=c_branch, lw=1.6,
                     label="zero / slt / sltu", label_pos=(15.42, 8.68), label_size=6.1)

    # ALU Output MUX -> EX/MEM Register (alu_result[31:0])
    draw_ortho_arrow(ax, [(15.82, 6.65), (16.30, 6.65)], color=c_wire, lw=1.8,
                     label="alu_res", label_pos=(16.04, 6.89), label_size=6.0)

    # --- STAGE 3 INTERNAL WIRES ---
    # EX/MEM ctrl & write_data -> Store Formatter
    draw_ortho_arrow(ax, [(16.80, 9.80), (17.18, 9.80)], color=s3_border, lw=1.5)
    draw_ortho_arrow(ax, [(16.80, 4.90), (17.02, 4.90), (17.02, 9.25), (17.18, 9.25)], color=c_wire, lw=1.5)
    # Store Formatter -> AHB Data Master FSM
    draw_ortho_arrow(ax, [(18.59, 8.90), (18.59, 8.25)], color=s3_border, lw=1.6,
                     label="formatted_wdata & hsize", label_pos=(18.59, 8.50), label_size=6.1)
    # EX/MEM alu_result -> AHB Data Master FSM (mem_addr) AND -> Writeback MUX (input 0) via y=8.70 track
    draw_ortho_arrow(ax, [(16.80, 6.65), (17.18, 6.65)], color=c_wire, lw=1.7)
    draw_junction_dot(ax, 16.92, 6.65, color=c_wire)
    draw_ortho_arrow(
        ax,
        [(16.92, 6.65), (16.92, 10.92), (20.24, 10.92), (20.24, 6.88), (20.48, 6.88)],
        color=c_wire, lw=1.6, label="ex_mem_alu_result[31:0] (ALU Bypass)",
        label_pos=(18.60, 10.92), label_size=6.2
    )
    # AHB Data Master FSM <-> External AHB Data Bus Port
    draw_ortho_arrow(ax, [(17.95, 6.05), (17.95, 5.68)], color=c_ahb, lw=1.6)
    draw_ortho_arrow(ax, [(19.20, 5.68), (19.20, 6.05)], color=c_ahb, lw=1.6)
    # External AHB Data Bus / FSM -> Load Shifter & Sign/Zero Extender (data_hrdata)
    draw_ortho_arrow(ax, [(18.59, 4.50), (18.59, 4.17)], color=c_ahb, lw=1.6)
    # Load Shifter -> Writeback MUX (input 1: aligned_load_data)
    draw_ortho_arrow(
        ax,
        [(20.00, 3.51), (20.24, 3.51), (20.24, 5.58), (20.48, 5.58)],
        color=s3_border, lw=1.7, label="aligned_load_data[31:0]",
        label_pos=(19.35, 4.33), label_size=6.1
    )

    # =========================================================================
    # 9. DEDICATED TOP ROUTING CHANNEL: EARLY BRANCH & JUMP FEEDBACK (y = 11.42)
    # =========================================================================
    # Routes cleanly BELOW the Stage Header Banners (y=12.08..12.75) and ABOVE all Stage 1 & 2 blocks!
    draw_ortho_arrow(
        ax,
        [(13.785, 10.47), (13.785, 11.42), (0.86, 11.42), (0.86, 8.98)],
        color=c_branch, lw=2.2, zorder=6,
        label="EARLY BRANCH & JUMP FEEDBACK BUS:  branch_target[31:0],  branch_taken || jump  (1-Cycle Flush Penalty if Taken  |  0-Cycle if Not-Taken)",
        label_pos=(7.55, 11.72), label_color=c_branch, label_size=7.4, label_bg="#FEF2F2", label_border="#FECACA"
    )
    draw_junction_dot(ax, 4.25, 11.42, color=c_branch)
    draw_junction_dot(ax, 5.65, 11.42, color=c_branch)

    # Tap down to Fetch Tracker & Skid Buffer (flush in-flight fetch)
    draw_ortho_arrow(
        ax, [(4.25, 11.42), (4.25, 9.20)],
        color=c_branch, lw=1.7, ls="--", zorder=6,
        label="Flush Fetch/Skid", label_pos=(4.25, 10.25), label_color=c_branch, label_size=6.3, label_bg="#FEF2F2"
    )
    # Tap down to IF/ID Register (flush wrong-path instruction to NOP)
    draw_ortho_arrow(
        ax, [(5.65, 11.42), (5.65, 10.65)],
        color=c_branch, lw=1.8, ls="--", zorder=6
    )

    # =========================================================================
    # 10. DEDICATED BOTTOM ROUTING CHANNEL: WRITEBACK & RAW FORWARDING (y = 2.05)
    # =========================================================================
    # Writeback MUX output (x=21.80, y=6.275) -> RIGHT to x=21.95 -> DOWN to y=2.05 -> LEFT to Corridor B (x=9.00)
    # Then UP strictly inside Corridor B (x=9.00, between x=8.78 and x=9.22) so ZERO blocks are crossed!
    draw_ortho_arrow(
        ax,
        [(21.80, 6.275), (21.95, 6.275), (21.95, 2.05), (9.00, 2.05), (9.00, 5.48), (8.78, 5.48)],
        color=c_fwd, lw=2.2, zorder=6,
        label="STAGE 3 → STAGE 2  WRITEBACK & RAW OPERAND FORWARDING BUS:   write_back_data[31:0],  ex_mem_write_reg[4:0],  ex_mem_en_write",
        label_pos=(15.20, 2.28), label_color=c_fwd, label_size=7.4, label_bg="#EFF6FF", label_border="#BFDBFE"
    )
    draw_junction_dot(ax, 9.00, 5.48, color=c_fwd)
    # Branch right from Corridor B (x=9.00, y=5.82) into RAW Forwarding Unit & MUXes (x=9.22, y=5.82)
    draw_ortho_arrow(
        ax, [(9.00, 5.48), (9.00, 5.82), (9.22, 5.82)],
        color=c_fwd, lw=2.0, zorder=6,
        label="RAW Bypass", label_pos=(9.00, 4.88), label_color=c_fwd, label_size=6.1, label_bg="#EFF6FF"
    )

    # =========================================================================
    # 11. HAZARD & STALL INTERLOCK CONNECTIONS (y = 1.55 to 2.60)
    # =========================================================================
    # 1. stall_imem -> PC & IF/ID enable
    draw_ortho_arrow(
        ax, [(2.275, 1.55), (2.275, 2.60)],
        color=c_stall, lw=1.5, ls="--", zorder=5,
        label="pc_enable", label_pos=(2.275, 1.84), label_color=c_stall, label_size=6.2, label_bg="#F5F3FF"
    )
    draw_ortho_arrow(
        ax, [(5.65, 1.55), (5.65, 2.60)],
        color=c_stall, lw=1.5, ls="--", zorder=5,
        label="if_id_enable", label_pos=(5.65, 1.84), label_color=c_stall, label_size=6.2, label_bg="#F5F3FF"
    )
    # 2. alu_busy from ALU MUX down to Scoreboard Interlock
    draw_ortho_arrow(
        ax, [(15.49, 3.18), (15.49, 1.55)],
        color=c_stall, lw=1.5, ls="--", zorder=5,
        label="alu_busy / done", label_pos=(15.49, 2.48), label_color=c_stall, label_size=6.1, label_bg="#F5F3FF"
    )
    # 3. insert_bubble & freeze_all up to EX/MEM Register
    draw_ortho_arrow(
        ax, [(16.55, 1.55), (16.55, 2.60)],
        color=c_stall, lw=1.6, ls="--", zorder=5,
        label="insert_bubble / freeze_all", label_pos=(16.55, 1.84), label_color=c_stall, label_size=6.2, label_bg="#F5F3FF"
    )
    # 4. stall_dmem from Stage 3 AHB Data Master FSM down to Freeze Controller via x=20.12 corridor
    draw_ortho_arrow(
        ax, [(20.00, 6.45), (20.12, 6.45), (20.12, 1.55)],
        color=c_stall, lw=1.5, ls="--", zorder=5,
        label="stall_dmem (!hready)", label_pos=(20.12, 2.75), label_color=c_stall, label_size=6.1, label_bg="#F5F3FF"
    )

    plt.tight_layout(pad=0.15)
    for out_path in output_paths:
        plt.savefig(out_path, dpi=300, bbox_inches='tight', facecolor=fig.get_facecolor())
        print(f"[+] Saved high-resolution microarchitecture diagram to: {out_path}")
    plt.close(fig)


if __name__ == "__main__":
    generate_microarch_diagram()
