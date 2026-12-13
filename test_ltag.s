# Test for LTAG (3 cycle load of 32 bit value + 1 byte tag from 8 byte stack slot)
# Spills all 6 tags with STAG, clears the registers, reloads with LTAG,
# checks canonicalizing + padding ignore, and checks all 3 LTAG traps.

.macro lwu rd, imm, rs1
    .word (((\imm) & 0xfff) << 20) | ((\rs1) << 15) | (6 << 12) | ((\rd) << 7) | 0x03
.endm

.macro stag rs2, imm, rs1
    .word ((((\imm) >> 5) & 0x7f) << 25) | ((\rs2) << 20) | ((\rs1) << 15) | (7 << 12) | (((\imm) & 0x1f) << 7) | 0x23
.endm

.macro ltag rd, imm, rs1
    .word (((\imm) & 0xfff) << 20) | ((\rs1) << 15) | (7 << 12) | ((\rd) << 7) | 0x03
.endm

.section .text
.global main

main:
    # Traps jump back to 0x0, so use 0x3000 as a stage counter to move through trap tests
    li   x3, 0x3000
    lw   x4, 0(x3)
    li   x5, 1
    beq  x4, x5, trap_test_2
    li   x5, 2
    beq  x4, x5, trap_test_3
    li   x5, 3
    beq  x4, x5, trap_test_4
    li   x5, 4
    beq  x4, x5, all_done

    # Stage 0: STAG -> wipe -> LTAG roundtrip for all 6 tags
    li   x5, 0x1000
    li   x6, 0x2000

    li   x7, 0x000000C8     # 200 as u8, -56 as i8
    sw   x7, 0(x5)
    li   x7, 0x0000EA60     # 60000 as u16, -5536 as i16
    sw   x7, 4(x5)
    li   x7, 0x89ABCDEF
    sw   x7, 8(x5)
    li   x7, 0x12345678
    sw   x7, 12(x5)

    lbu  x10, 0(x5)         # u8
    lb   x11, 0(x5)         # i8
    lhu  x12, 4(x5)         # u16
    lh   x13, 4(x5)         # i16
    lwu  14,  8, 5          # u32
    lw   x15, 12(x5)        # i32

    # save all 6 to stack with STAG
    stag 10, 0,  6
    stag 11, 8,  6
    stag 12, 16, 6
    stag 13, 24, 6
    stag 14, 32, 6
    stag 15, 40, 6

    # clear x10..x15 so we know LTAG actually restored both value and tag from RAM
    li   x10, 0
    li   x11, 0
    li   x12, 0
    li   x13, 0
    li   x14, 0
    li   x15, 0

    # reload all 6 back-to-back with LTAG
    ltag 10, 0,  6
    ltag 11, 8,  6
    ltag 12, 16, 6
    ltag 13, 24, 6
    ltag 14, 32, 6
    ltag 15, 40, 6

    # test loading uncanonicalized RAM data + garbage padding bytes 5..7
    li   x7, 0x123456FE
    sw   x7, 48(x6)
    li   x7, 0xAABBCC04     # byte 4 = i8 (004), padding = 0xAABBCC
    sw   x7, 52(x6)

    li   x7, 0x123456FE
    sw   x7, 56(x6)
    li   x7, 0x55667700     # byte 4 = u8 (000), padding = 0x556677
    sw   x7, 60(x6)

    ltag 16, 48, 6          # should become 0xFFFFFFFE (i8)
    ltag 17, 56, 6          # should become 0x000000FE (u8)

    # check x0 stays 0/i32 and next instruction after LTAG still runs
    ltag 0,  0,  6
    addi x18, x0, 99

    # negative offset (-8), back-to-back STAG->LTAG same slot, and immediate load-use dependency
    addi x21, x6, 96        # base = 0x2060, offset -8 -> 0x2058
    stag 10, -8, 21         # spill u8(200) to 0x2058
    ltag 22, -8, 21         # immediately reload same slot into x22 (no NOPs!)
    addi x23, x22, 1        # immediate load-use on restored x22 -> 201 (i32)

    # verify restored u8 tag on x22 works immediately in polymorphic store (ST)
    li   x7, 0xFFFFFFFF
    sw   x7, 104(x6)        # pre-fill 0x2068 with 0xFFFFFFFF
    sb   x22, 104(x6)       # ST (funct3=000): u8 tag writes only byte 0 -> 0xFFFFFFC8!
    lw   x24, 104(x6)       # read back word -> must be 0xFFFFFFC8

    # move stage to 1 and tell testbench phase 0 is done
    li   x7, 1
    sw   x7, 0(x3)
    li   x7, 0x02000000
    li   x8, 0xAA
    sw   x8, 0(x7)

    # Trap 1: misaligned LTAG at 0x2044 (not multiple of 8)
    ltag 19, 68, 6
    j    fail_hang

trap_test_2:
    # Trap 2: upper 5 bits of tag byte non-zero (0x80) at 0x2040
    li   x6, 0x2000
    li   x7, 0x11223344
    sw   x7, 64(x6)
    li   x7, 0x00000080
    sw   x7, 68(x6)

    li   x19, 0xCAFEBABE    # should stay unchanged when trap fires

    li   x7, 2
    sw   x7, 0(x3)
    ltag 19, 64, 6
    j    fail_hang

trap_test_3:
    # Trap 3: reserved tag 011 (0x03) at 0x2048
    li   x6, 0x2000
    li   x7, 0x55667788
    sw   x7, 72(x6)
    li   x7, 0x00000003
    sw   x7, 76(x6)

    li   x20, 0xCAFEBABE    # should stay unchanged when trap fires

    li   x7, 3
    sw   x7, 0(x3)
    ltag 20, 72, 6
    j    fail_hang

trap_test_4:
    # Trap 4: reserved tag 111 (0x07) at 0x2050
    li   x6, 0x2000
    li   x7, 0x99AABBCC
    sw   x7, 80(x6)
    li   x7, 0x00000007
    sw   x7, 84(x6)

    li   x25, 0xCAFEBABE    # should stay unchanged when trap fires

    li   x7, 4
    sw   x7, 0(x3)
    ltag 25, 80, 6
    j    fail_hang

all_done:
    li   x7, 0x02000000
    li   x8, 0xAD
    sw   x8, 0(x7)

fail_hang:
    j    fail_hang
