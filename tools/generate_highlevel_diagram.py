#!/usr/bin/env python3
"""
NM32 RV32IM CPU - high-level (Ibex-style) microarchitecture block diagram.
Palette: blue / dark blue / light yellow.
Writes docs/cpu_microarchitecture.png and docs/fig_pipeline_arch.png.
(The older, very detailed version is still in generate_microarch_diagram.py.)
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

# Palette: blue / dark blue / light yellow
NAVY = "#0B2A6B"
BLUE = "#2E6FD8"
SKY = "#DCE9FF"
CORE_BG = "#FFFBE6"
STAGE_BG = "#FFF1B8"
BLK_BG = "#FFFFFF"
WIRE = NAVY
WB = "#1E6BFF"
BR = "#B7791F"
STALL = "#5A6B8C"


def rbox(ax, x0, y0, x1, y1, fc, ec, lw=1.6, z=2, r=0.12):
    ax.add_patch(patches.FancyBboxPatch(
        (x0, y0), x1 - x0, y1 - y0, boxstyle=f"round,pad=0,rounding_size={r}",
        fc=fc, ec=ec, lw=lw, zorder=z))


def block(ax, x0, y0, x1, y1, text, fc=BLK_BG, tc=NAVY, fs=11, clk=True, z=4):
    rbox(ax, x0, y0, x1, y1, fc, NAVY, lw=1.6, z=z, r=0.08)
    ax.text((x0 + x1) / 2, (y0 + y1) / 2, text, ha='center', va='center',
            fontsize=fs, fontweight='bold', color=tc, zorder=z + 1, linespacing=1.15)
    if clk:
        cx = (x0 + x1) / 2
        ax.add_patch(patches.Polygon([(cx - .07, y0), (cx + .07, y0), (cx, y0 + .13)],
                                     closed=True, fc="white", ec=NAVY, lw=1, zorder=z + 1))


def stage(ax, x0, y0, x1, y1, text):
    rbox(ax, x0, y0, x1, y1, STAGE_BG, NAVY, lw=1.4, z=1)
    ax.text(x0 + 0.12, y1 - 0.12, text, ha='left', va='top', fontsize=12,
            fontweight='bold', color=NAVY, zorder=2)


def bar(ax, x0, y0, x1, y1, text):
    rbox(ax, x0, y0, x1, y1, SKY, NAVY, lw=1.8, z=2, r=0.08)
    ax.text((x0 + x1) / 2, (y0 + y1) / 2 + 1.5, text, ha='center', va='center',
            fontsize=12, fontweight='bold', rotation=90, color=NAVY, zorder=3)
    cx = (x0 + x1) / 2
    ax.add_patch(patches.Polygon([(cx - .1, y0), (cx + .1, y0), (cx, y0 + .17)],
                                 closed=True, fc="white", ec=NAVY, lw=1, zorder=3))


def arrow(ax, pts, color=WIRE, lw=1.6, ls='-', head=True):
    xs, ys = zip(*pts)
    if head:
        ax.plot(xs[:-1], ys[:-1], color=color, lw=lw, ls=ls, zorder=6, solid_joinstyle='round')
        ax.annotate("", xy=pts[-1], xytext=pts[-2], zorder=6,
                    arrowprops=dict(arrowstyle="-|>", color=color, lw=lw, ls=ls,
                                    mutation_scale=11, shrinkA=0, shrinkB=0))
    else:
        ax.plot(xs, ys, color=color, lw=lw, ls=ls, zorder=6, solid_joinstyle='round')


def dot(ax, x, y, c=WIRE):
    ax.add_patch(patches.Circle((x, y), 0.055, fc=c, ec="none", zorder=7))


def label(ax, x, y, t, c=WIRE, fs=9):
    ax.text(x, y, t, ha='center', va='center', fontsize=fs, color=c, fontweight='bold',
            zorder=8, bbox=dict(boxstyle="round,pad=0.12", fc=CORE_BG, ec="none", alpha=0.92))


def generate_microarch_diagram(output_paths=None):
    if output_paths is None:
        output_paths = [OUT_MICROARCH_PNG, OUT_FIG_PIPELINE_PNG]

    fig, ax = plt.subplots(figsize=(16, 8.4), dpi=300)
    ax.set_xlim(0, 16)
    ax.set_ylim(0, 8.4)
    ax.axis('off')
    fig.patch.set_facecolor("white")

    # Core outline
    rbox(ax, 1.55, 0.55, 14.45, 7.55, CORE_BG, NAVY, lw=3.2, z=0, r=0.2)
    ax.text(1.8, 7.3, "NM32 Core", ha='left', va='center', fontsize=22,
            fontweight='bold', color=NAVY, zorder=2)
    ax.text(14.2, 7.3, "RV32IM  |  3-stage pipeline", ha='right', va='center',
            fontsize=11, color=BLUE, fontweight='bold', zorder=2)

    # External memories
    for (x0, x1, t) in [(0.15, 0.95, "Instruction Mem"), (15.05, 15.85, "Data Mem")]:
        rbox(ax, x0, 1.6, x1, 6.0, SKY, NAVY, lw=1.8, z=3, r=0.1)
        ax.text((x0 + x1) / 2, 3.8, t, rotation=90, ha='center', va='center',
                fontsize=13, fontweight='bold', color=NAVY, zorder=4)

    # Stage 1: IF
    stage(ax, 1.85, 1.6, 4.3, 6.55, "IF Stage")
    block(ax, 2.1, 4.4, 4.05, 5.5, "Program\nCounter")
    block(ax, 2.1, 2.1, 4.05, 3.5, "Fetch /\nSkid Buffer")
    bar(ax, 4.55, 1.4, 5.05, 6.65, "IF / ID")

    # Stage 2: ID
    stage(ax, 5.3, 1.6, 8.45, 6.55, "ID Stage")
    block(ax, 5.55, 5.0, 8.2, 5.85, "Decoder /\nControl Unit", clk=False)
    block(ax, 6.2, 3.75, 8.2, 4.45, "Hazard Unit", fs=10, clk=False)
    block(ax, 5.55, 2.0, 6.95, 3.3, "Reg File\n32 x 32", fc=BLUE, tc="white", clk=False)
    block(ax, 7.3, 2.0, 8.2, 3.3, "Fwd\nMUX", fs=10, clk=False)

    # EX block
    stage(ax, 8.85, 1.6, 11.3, 6.55, "EX Block")
    block(ax, 9.1, 5.1, 11.05, 5.75, "Branch Unit", fs=10, clk=False)
    block(ax, 9.1, 4.15, 11.05, 4.8, "ALU", fs=12, clk=False)
    block(ax, 9.1, 3.2, 11.05, 3.85, "MULT (2-cyc)", fc=BLUE, tc="white", fs=10)
    block(ax, 9.1, 2.0, 11.05, 2.9, "DIV (32-cyc)\n1-cyc fast exit", fc=BLUE, tc="white", fs=10)
    bar(ax, 11.55, 1.4, 12.05, 6.65, "EX / MEM")

    # Stage 3: MEM/WB
    stage(ax, 12.3, 1.6, 14.25, 6.55, "MEM / WB")
    block(ax, 12.5, 3.9, 14.05, 5.5, "LSU\n(AHB Data\nMaster)")
    block(ax, 12.5, 2.0, 14.05, 3.1, "WB MUX", clk=False)

    # ---- Wires ----
    arrow(ax, [(2.1, 5.15), (0.95, 5.15)])
    label(ax, 1.5, 5.35, "addr_o", fs=8)
    arrow(ax, [(0.95, 2.8), (2.1, 2.8)])
    label(ax, 1.5, 3.0, "rdata_i", fs=8)
    arrow(ax, [(3.075, 4.4), (3.075, 3.5)], lw=1.2)
    arrow(ax, [(4.05, 2.8), (4.55, 2.8)])
    arrow(ax, [(5.05, 5.4), (5.55, 5.4)])
    arrow(ax, [(5.05, 2.65), (5.55, 2.65)])
    arrow(ax, [(5.3, 5.4), (5.3, 2.65)], head=False)
    dot(ax, 5.3, 5.4)
    dot(ax, 5.3, 2.65)
    arrow(ax, [(6.95, 2.65), (7.3, 2.65)])
    arrow(ax, [(8.2, 2.65), (8.65, 2.65), (8.65, 5.42), (9.1, 5.42)])
    for y in (4.48, 3.52, 2.45):
        arrow(ax, [(8.65, y), (9.1, y)])
        dot(ax, 8.65, y)
    label(ax, 8.65, 1.8, "operands", fs=8)
    arrow(ax, [(8.2, 5.7), (8.85, 5.7)], color=STALL, lw=1.2, ls='--')
    label(ax, 8.55, 5.95, "ctrl", c=STALL, fs=8)
    for y in (4.48, 3.52, 2.45):
        arrow(ax, [(11.05, y), (11.35, y)], head=False)
    arrow(ax, [(11.35, 2.45), (11.35, 4.48)], head=False)
    arrow(ax, [(11.35, 3.5), (11.55, 3.5)])
    dot(ax, 11.35, 3.5)
    label(ax, 11.2, 1.8, "result", fs=8)
    arrow(ax, [(12.05, 4.7), (12.5, 4.7)])
    arrow(ax, [(12.05, 2.55), (12.5, 2.55)])
    arrow(ax, [(14.05, 5.2), (15.05, 5.2)])
    label(ax, 14.55, 5.42, "addr_o / wdata_o", fs=7.5)
    arrow(ax, [(15.05, 4.2), (14.05, 4.2)])
    label(ax, 14.55, 4.0, "rdata_i", fs=8)
    arrow(ax, [(13.28, 3.9), (13.28, 3.1)])

    # Writeback / forwarding
    arrow(ax, [(13.28, 2.0), (13.28, 1.0), (6.25, 1.0), (6.25, 2.0)], color=WB, lw=2)
    arrow(ax, [(7.75, 1.0), (7.75, 2.0)], color=WB, lw=2)
    dot(ax, 7.75, 1.0, WB)
    label(ax, 10.0, 1.0, "writeback data / RAW forwarding", c=WB, fs=9)

    # Branch redirect
    arrow(ax, [(11.05, 5.42), (11.18, 5.42), (11.18, 6.9), (3.075, 6.9), (3.075, 5.5)],
          color=BR, lw=2)
    label(ax, 7.2, 6.9, "branch target / flush", c=BR, fs=9)

    # Stall
    arrow(ax, [(6.2, 4.1), (4.3, 4.1)], color=STALL, lw=1.6, ls='--')
    label(ax, 5.55, 3.95, "stall", c=STALL, fs=8.5)

    ax.text(1.55, 0.25,
            "Amber: branch redirect   |   Bright blue: writeback & forwarding   |   Grey dashed: stall / control   |   Solid blue fill: register file & M-extension units",
            fontsize=9, color=NAVY, ha='left', va='center')

    for p in output_paths:
        fig.savefig(p, dpi=300, bbox_inches='tight', facecolor=fig.get_facecolor())
        print(f"[+] Saved {p}")
    plt.close(fig)


if __name__ == "__main__":
    generate_microarch_diagram()
