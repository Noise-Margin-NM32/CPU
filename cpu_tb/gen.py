#!/usr/bin/env python3
"""Mini RV32IM assembler + ISS used to generate cpu_tb programs, expected
results and expected PC traces.  Writes *.hex files into the given out dir."""
import sys, os
M32 = 0xFFFFFFFF
DM_BASE = 0x10000000
def sx(v, b):
    v &= (1 << b) - 1
    return v - (1 << b) if v >> (b - 1) else v

def enc_r(op, f3, f7, rd, a, b): return (f7 << 25) | (b << 20) | (a << 15) | (f3 << 12) | (rd << 7) | op
def enc_i(op, f3, rd, a, imm):   return ((imm & 0xFFF) << 20) | (a << 15) | (f3 << 12) | (rd << 7) | op
def enc_s(op, f3, a, b, imm):    return (((imm >> 5) & 0x7F) << 25) | (b << 20) | (a << 15) | (f3 << 12) | ((imm & 0x1F) << 7) | op
def enc_b(f3, a, b, imm):
    return (((imm >> 12) & 1) << 31) | (((imm >> 5) & 0x3F) << 25) | (b << 20) | (a << 15) | (f3 << 12) | (((imm >> 1) & 0xF) << 8) | (((imm >> 11) & 1) << 7) | 0x63
def enc_u(op, rd, imm20):        return ((imm20 & 0xFFFFF) << 12) | (rd << 7) | op
def enc_j(rd, imm):
    return (((imm >> 20) & 1) << 31) | (((imm >> 1) & 0x3FF) << 21) | (((imm >> 11) & 1) << 20) | (((imm >> 12) & 0xFF) << 12) | (rd << 7) | 0x6F

class Asm:
    def __init__(self, base):
        self.base = base; self.items = []; self.labels = {}
    @property
    def pc(self): return self.base + 4 * len(self.items)
    def label(self, n): self.labels[n] = self.pc
    def emit(self, f): self.items.append(f)
    def raw(self, w): self.emit(lambda pc, L: w)
    def addi(self, rd, a, imm): self.raw(enc_i(0x13, 0, rd, a, imm))
    def slli(self, rd, a, sh): self.raw(enc_i(0x13, 1, rd, a, sh))
    def srli(self, rd, a, sh): self.raw(enc_i(0x13, 5, rd, a, sh))
    def andi(self, rd, a, imm): self.raw(enc_i(0x13, 7, rd, a, imm))
    def add(self, rd, a, b): self.raw(enc_r(0x33, 0, 0, rd, a, b))
    def mul(self, rd, a, b): self.raw(enc_r(0x33, 0, 1, rd, a, b))
    def div(self, rd, a, b): self.raw(enc_r(0x33, 4, 1, rd, a, b))
    def rem(self, rd, a, b): self.raw(enc_r(0x33, 6, 1, rd, a, b))
    def lui(self, rd, imm20): self.raw(enc_u(0x37, rd, imm20))
    def auipc(self, rd, imm20): self.raw(enc_u(0x17, rd, imm20))
    def lw(self, rd, a, imm): self.raw(enc_i(0x03, 2, rd, a, imm))
    def lbu(self, rd, a, imm): self.raw(enc_i(0x03, 4, rd, a, imm))
    def lh(self, rd, a, imm): self.raw(enc_i(0x03, 1, rd, a, imm))
    def sw(self, b, a, imm): self.raw(enc_s(0x23, 2, a, b, imm))
    def sb(self, b, a, imm): self.raw(enc_s(0x23, 0, a, b, imm))
    def sh(self, b, a, imm): self.raw(enc_s(0x23, 1, a, b, imm))
    def jalr(self, rd, a, imm): self.raw(enc_i(0x67, 0, rd, a, imm))
    def csr(self, f3, rd, csr, rs): self.raw(enc_i(0x73, f3, rd, rs, csr))
    def csrrw(self, rd, csr, rs): self.csr(1, rd, csr, rs)
    def csrrs(self, rd, csr, rs): self.csr(2, rd, csr, rs)
    def csrrsi(self, rd, csr, z): self.csr(6, rd, csr, z)
    def ebreak(self): self.raw(0x00100073)
    def dret(self): self.raw(0x7B200073)
    def nop(self): self.addi(0, 0, 0)
    def bne(self, a, b, l): self.emit(lambda pc, L: enc_b(1, a, b, L[l] - pc))
    def beq(self, a, b, l): self.emit(lambda pc, L: enc_b(0, a, b, L[l] - pc))
    def jal(self, rd, l): self.emit(lambda pc, L: enc_j(rd, L[l] - pc))
    def addi_lbl(self, rd, a, l, from_pc_label):
        self.emit(lambda pc, L: enc_i(0x13, 0, rd, a, L[l] - L[from_pc_label]))
    def words(self): return [f(self.base + 4 * i, self.labels) & M32 for i, f in enumerate(self.items)]

CSR_MSTATUS, CSR_MIE, CSR_MTVEC, CSR_MEPC, CSR_MCAUSE = 0x300, 0x304, 0x305, 0x341, 0x342
DCSR, DPC, DS0, DS1 = 0x7B0, 0x7B1, 0x7B2, 0x7B3

def build_main(variant):
    a = Asm(0)
    a.label('start')
    a.auipc(29, 0); a.addi_lbl(29, 29, 'handler', 'start'); a.csrrw(0, CSR_MTVEC, 29)
    if variant == 'irq':
        a.addi(29, 0, 0x7FF); a.addi(29, 29, 1); a.csrrs(0, CSR_MIE, 29)   # 0x800 = MEIE
        a.csrrsi(0, CSR_MSTATUS, 8)
    if variant == 'illegal':
        a.csrrs(28, DCSR, 0)
        a.dret()
        a.csrrw(0, DPC, 0)
    a.lui(1, 2); a.addi(2, 0, 0); a.addi(3, 0, 40); a.addi(4, 0, 0)
    a.auipc(19, 0); a.addi(19, 19, 16); a.jalr(0, 19, 0); a.addi(21, 0, 99)   # jalr skips this
    a.label('loop')
    if variant == 'ebreak': a.ebreak()
    a.mul(6, 2, 2); a.add(4, 4, 6)
    a.sw(4, 1, 0); a.lw(7, 1, 0)
    a.addi(8, 2, 1); a.div(9, 7, 8); a.rem(10, 7, 8)
    a.sw(9, 1, 4); a.sw(10, 1, 8)
    a.slli(11, 2, 2); a.add(12, 1, 11)
    a.sb(2, 1, 0x100); a.sh(4, 1, 0x104); a.lbu(13, 1, 0x100); a.lh(14, 1, 0x104)
    a.add(15, 15, 13); a.add(15, 15, 14)
    a.sw(4, 12, 16)
    a.addi(2, 2, 1)
    a.bne(2, 3, 'loop')
    a.jal(16, 'end'); a.addi(22, 0, 77)
    a.label('end')
    a.lui(17, 2); a.addi(17, 17, 0x7FF); a.addi(17, 17, 1)   # 0x2800
    for k, r in enumerate([1,2,3,4,6,7,8,9,10,11,12,13,14,15,16,19,20,21,22,28]):
        a.sw(r, 17, 4 * k)
    a.lui(18, 4); a.sw(0, 18, 4)      # done marker -> 0x4004
    a.label('spin'); a.jal(0, 'spin')
    a.label('handler')
    a.lui(30, 3); a.csrrs(31, CSR_MCAUSE, 0); a.sw(31, 30, 0x80)
    a.emit(lambda pc, L: enc_b(4, 31, 0, L['irqp'] - pc))     # blt x31,x0,irqp
    a.lw(31, 30, 0x84); a.addi(31, 31, 1); a.sw(31, 30, 0x84)
    a.csrrs(31, CSR_MEPC, 0); a.addi(31, 31, 4); a.csrrw(0, CSR_MEPC, 31)
    a.raw(0x30200073)      # mret
    a.label('irqp')
    a.lui(31, 4); a.sw(0, 31, 0)       # ack: drop irq in TB
    a.lw(31, 30, 0x70); a.addi(31, 31, 1); a.sw(31, 30, 0x70)
    a.raw(0x30200073)
    return a

def build_rom():
    a = Asm(DM_BASE + 0x800)
    a.jal(0, 'halt'); a.nop(); a.nop(); a.nop(); a.jal(0, 'exc')   # 0x800 halt, 0x810 exception
    a.label('halt')
    a.csrrw(0, DS0, 5); a.lui(5, 3)
    a.lw(5, 5, 0x44); a.beq(5, 0, 'first')
    # re-entry at HaltAddress caused by an ebreak executed in Debug Mode (spec: ebreak in
    # debug mode jumps to the halt address). Count it at 0x30, restore x5, go to common tail.
    a.lui(5, 3); a.sw(0, 5, 0x44)
    a.lw(6, 5, 0x30); a.addi(6, 6, 1); a.sw(6, 5, 0x30)
    a.lw(6, 5, 0x48); a.csrrw(0, DS0, 6)
    a.jal(0, 'aeb')
    a.label('first')
    a.lui(5, 3)
    a.sw(6, 5, 0x10); a.sw(7, 5, 0x14)
    a.lw(6, 5, 0); a.slli(7, 6, 3); a.add(7, 7, 5)
    a.csrrs(6, DCSR, 0); a.sw(6, 7, 0x100)
    a.csrrs(6, DPC, 0);  a.sw(6, 7, 0x104)
    a.lw(6, 5, 0); a.addi(6, 6, 1); a.sw(6, 5, 0)
    a.lw(6, 5, 0x40); a.beq(6, 0, 'aeb')
    a.addi(6, 0, 1); a.sw(6, 5, 0x44); a.csrrs(6, DS0, 0); a.sw(6, 5, 0x48)
    a.ebreak()
    a.label('aeb')
    a.csrrs(6, DCSR, 0); a.sw(6, 5, 0x50)
    a.csrrs(6, DPC, 0);  a.sw(6, 5, 0x54)
    a.csrrs(6, CSR_MEPC, 0); a.sw(6, 5, 0x58)
    a.csrrs(6, CSR_MCAUSE, 0); a.sw(6, 5, 0x5C)
    a.csrrw(0, DS1, 6)
    a.csrrs(6, DCSR, 0); a.srli(6, 6, 6); a.andi(6, 6, 7); a.addi(6, 6, -1); a.bne(6, 0, 'noadj')
    a.csrrs(6, DPC, 0); a.addi(6, 6, 4); a.csrrw(0, DPC, 6)
    a.label('noadj')
    a.lw(6, 5, 0x20); a.csrrw(0, DCSR, 6)
    a.lw(6, 5, 0x10); a.lw(7, 5, 0x14)
    a.csrrs(5, DS0, 0)
    a.dret()
    a.label('exc')
    a.lw(6, 5, 0x30); a.addi(6, 6, 1); a.sw(6, 5, 0x30)
    a.label('exc_pc'); a.auipc(6, 0); a.addi_lbl(6, 6, 'aeb', 'exc_pc'); a.jalr(0, 6, 0)
    return a

def iss(words, maxn=100000):
    mem = bytearray(0x10000)
    for i, w in enumerate(words): mem[4*i:4*i+4] = (w & M32).to_bytes(4, 'little')
    x = [0]*32; pc = 0; trace = []
    def rd32(a): return int.from_bytes(mem[a:a+4], 'little')
    for _ in range(maxn):
        trace.append(pc)
        w = rd32(pc); op = w & 0x7F; rd = (w >> 7) & 31; f3 = (w >> 12) & 7
        a = (w >> 15) & 31; b = (w >> 20) & 31; f7 = w >> 25
        npc = pc + 4; A = x[a]; B = x[b]
        sg = lambda v: sx(v, 32)
        wr = None
        if op == 0x13:
            imm = sx(w >> 20, 12)
            if f3 == 0: wr = A + imm
            elif f3 == 1: wr = A << b
            elif f3 == 5: wr = A >> b
            elif f3 == 7: wr = A & imm
            else: raise Exception('iss op')
        elif op == 0x33:
            if f7 == 1:
                if f3 == 0: wr = A * B
                elif f3 == 4: wr = -1 if B == 0 else int(sg(A) / sg(B))
                elif f3 == 6: wr = A if B == 0 else sg(A) - int(sg(A) / sg(B)) * sg(B)
                else: raise Exception('iss m')
            else: wr = A + B
        elif op == 0x37: wr = w & 0xFFFFF000
        elif op == 0x17: wr = pc + (w & 0xFFFFF000)
        elif op == 0x03:
            ad = (A + sx(w >> 20, 12)) & M32
            if f3 == 2: wr = rd32(ad & ~3)
            elif f3 == 4: wr = mem[ad]
            elif f3 == 1: wr = sx(int.from_bytes(mem[ad:ad+2], 'little'), 16)
            else: raise Exception('iss ld')
        elif op == 0x23:
            ad = (A + sx(((w >> 25) << 5) | ((w >> 7) & 31), 12)) & M32
            if ad == 0x4004: break
            if ad < 0x10000:
                n = {0: 1, 1: 2, 2: 4}[f3]
                mem[ad:ad+n] = (B & ((1 << 8*n) - 1)).to_bytes(n, 'little')
        elif op == 0x63:
            imm = sx((((w>>31)&1)<<12)|(((w>>7)&1)<<11)|(((w>>25)&0x3F)<<5)|(((w>>8)&0xF)<<1), 13)
            if f3 == 1 and A != B: npc = pc + imm
            elif f3 == 0 and A == B: npc = pc + imm
        elif op == 0x6F:
            imm = sx((((w>>31)&1)<<20)|(((w>>12)&0xFF)<<12)|(((w>>20)&1)<<11)|(((w>>21)&0x3FF)<<1), 21)
            wr = pc + 4; npc = pc + imm
        elif op == 0x67:
            wr = pc + 4; npc = (A + sx(w >> 20, 12)) & ~1 & M32
        elif op == 0x73: pass
        else: raise Exception('iss unknown %08x at %x' % (w, pc))
        if wr is not None and rd != 0: x[rd] = wr & M32
        pc = npc
    return mem, trace

def wh(path, words):
    with open(path, 'w') as f:
        for w in words: f.write('%08x\n' % (w & M32))

if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    wh(out + '/rom.hex', build_rom().words())
    for v in ['base', 'irq', 'ebreak', 'illegal']:
        words = build_main(v).words()
        wh(out + '/mem_%s.hex' % v, words)
        mem, tr = iss(words)
        exp = [int.from_bytes(mem[0x2000 + 4*i:0x2000 + 4*i + 4], 'little') for i in range(0x240)]
        wh(out + '/exp_%s.hex' % v, exp)
        wh(out + '/trace_%s.hex' % v, tr)
        print(v, 'instrs', len(words), 'trace len', len(tr))
