import struct
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge
from helpers.memory import Memory

def to_unsigned(value, bits):
    """Convert signed integer to unsigned representation for given bit width using two's complement"""
    return value & ((1 << bits) - 1)

def ADD(rd, rs1, rs2):
    # R-type: funct7=0000000, rs2, rs1, funct3=000, rd, opcode=0110011
    return f"0b0000000{rs2:05b}{rs1:05b}000{rd:05b}0110011"

def SUB(rd, rs1, rs2):
    # R-type: funct7=0100000, rs2, rs1, funct3=000, rd, opcode=0110011
    return f"0b0100000{rs2:05b}{rs1:05b}000{rd:05b}0110011"

def ADDI(rd, rs1, imm):
    # I-type: imm[11:0], rs1, funct3=000, rd, opcode=0010011
    uimm = to_unsigned(imm, 12)
    return f"0b{uimm:012b}{rs1:05b}000{rd:05b}0010011"

def NOP():
    return ADDI(0, 0, 0)

def LI(rd, imm):
    return ADDI(rd, 0, imm)

def SW(rs2, imm, rs1):
    # S-type: imm[11:5], rs2, rs1, funct3=010, imm[4:0], opcode=0100011
    uimm = to_unsigned(imm, 12)
    bimm = f"{uimm:012b}"
    return f"0b{bimm[0:7]}{rs2:05b}{rs1:05b}010{bimm[7:12]}0100011"

def SH(rs2, imm, rs1):
    # S-type: imm[11:5], rs2, rs1, funct3=001, imm[4:0], opcode=0100011
    uimm = to_unsigned(imm, 12)
    bimm = f"{uimm:012b}"
    return f"0b{bimm[0:7]}{rs2:05b}{rs1:05b}001{bimm[7:12]}0100011"

def SB(rs2, imm, rs1):
    # S-type: imm[11:5], rs2, rs1, funct3=000, imm[4:0], opcode=0100011
    uimm = to_unsigned(imm, 12)
    bimm = f"{uimm:012b}"
    return f"0b{bimm[0:7]}{rs2:05b}{rs1:05b}000{bimm[7:12]}0100011"

def LW(rd, rs1, imm):
    uimm = to_unsigned(imm, 12)
    return f"0b{uimm:012b}{rs1:05b}010{rd:05b}0000011"

def JAL(rd, offset):
    # J-type: imm[20|10:1|11|19:12], rd, opcode=1101111
    # Offset is byte offset (must be even for 2-byte alignment)
    # Encoding uses 21 bits: imm[20:0] where bit 0 is typically 0 for alignment
    uoff = to_unsigned(offset, 21)
    boff = f"{uoff:021b}"
    # Scramble bits: imm[20], imm[10:1], imm[11], imm[19:12]
    boff_part = f"{boff[0]}{boff[10:20]}{boff[9]}{boff[1:9]}"
    out = f"0b{boff_part}{rd:05b}1101111"
    return out

def BEQ(rs1, rs2, offset):
    uoff = to_unsigned(offset, 13)
    boff = f"{uoff:013b}"
    return f"0b{boff[0]}{boff[2:8]}{rs2:05b}{rs1:05b}000{boff[8:12]}{boff[1]}1100011"

def BNE(rs1, rs2, offset):
    uoff = to_unsigned(offset, 13)
    boff = f"{uoff:013b}"
    return f"0b{boff[0]}{boff[2:8]}{rs2:05b}{rs1:05b}001{boff[8:12]}{boff[1]}1100011"

@cocotb.test()
async def test_main(dut):
    # TODO: Setup clock
    clock = Clock(dut.clk, 10, unit="ns")
    cocotb.start_soon(clock.start())

    program = [LI(1, 0), LI(4, 13), SW(4, 128, 0), LW(2, 0, 128), LI(3, 33)]
    program += [
        SW(2, 0, 1),
        ADDI(1, 1, 1),
        ADDI(2, 2, 1),
        NOP(),
        # JAL(0, -4)
        BNE(2, 3, -4),
        NOP(),
        JAL(0, -1)
    ]
    program[0] = LI(1, len(program))
    mem_data = [0] * 256
    for i, instr in enumerate(program):
        assert len(instr) == 34, i
        mem_data[i] = int(instr, 2)
    mem = Memory(dut, mem_data)

    # TODO: Reset
    dut.reset.value = 1
    await RisingEdge(dut.clk)
    dut.reset.value = 0

    def dump_regs():
        print([int(r.value) for r in regs.data])
    def dump_mem():
        print("mem =", ",".join([str(d) for d in mem_data]))

    for i in range(4000):
        # print(f"{dut.memc_req_valid_mux.inputs.value} {dut.memc_req_valid_mux.select.value} {dut.emem_read_valid.value} {dut.emem_write_valid.value}")
        # print(f"{memc.memc_state.value} {dut.memc_state.value} {memc.req_valid.value}")
        # print(dut.instr_arg0.value, dut.instr_arg1.value)
        # print("mem =", ",".join([str(d) for d in mem_data]))
        sch = dut.scheduler_instance
        memc = dut.memc_instance
        dec = dut.decoder_instance
        regs = dut.rfile
        alu = dut.alu_instance
        if sch.scheduler_state.value == 0b101:
            pass
        mem.run()
        # print("mem =", ",".join([str(d) for d in mem_data]))
        # print(f"PC = {dut.pc.value} es = {execi.exec_state.value} ms = {memc.memc_state.value} mrdy = {memc.req_ready.value}")
        await cocotb.triggers.ReadOnly()
        await RisingEdge(dut.clk)

    print("mem =", ",".join([str(d) for d in mem_data]))
    pass
