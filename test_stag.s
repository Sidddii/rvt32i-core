# Test for STAG (8 byte stack spill slot: 4 bytes data + 1 byte tag + 3 bytes padding)
# Checks all 6 tags, x0, back to back STAG, next instruction after STAG, and misalignment trap

.macro lwu rd, imm, rs1
    .word (((\imm) & 0xfff) << 20) | ((\rs1) << 15) | (6 << 12) | ((\rd) << 7) | 0x03
.endm

.macro stag rs2, imm, rs1
    .word ((((\imm) >> 5) & 0x7f) << 25) | ((\rs2) << 20) | ((\rs1) << 15) | (7 << 12) | (((\imm) & 0x1f) << 7) | 0x23
.endm

.section .text
.global main

main:
    li   x5, 0x1000         # test data addr
    li   x6, 0x2000         # stack spill addr (8 byte aligned)

    # put test values into memory first
    li   x7, 0x000000C8     # 200 as u8, -56 as i8
    sb   x7, 0(x5)

    li   x7, 0x0000EA60     # 60000 as u16, -5536 as i16
    sb   x7, 4(x5)

    li   x7, 0x89ABCDEF     # u32 test value
    sb   x7, 8(x5)

    li   x7, 0x12345678     # i32 test value
    sb   x7, 12(x5)

    # fill 0x2000..0x2057 with 0xDEADBEEF so we can see STAG only touches byte 4
    # and leaves the 3 padding bytes alone
    li   x7, 0xDEADBEEF
    li   x8, 0
    li   x9, 88
fill_loop:
    add  x20, x6, x8
    sb   x7, 0(x20)
    addi x8, x8, 4
    blt  x8, x9, fill_loop

    # load all 6 tag types into x10..x15
    lbu  x10, 0(x5)         # u8  (000)
    lb   x11, 0(x5)         # i8  (100)
    lhu  x12, 4(x5)         # u16 (001)
    lh   x13, 4(x5)         # i16 (101)
    lwu  14,  8, 5          # u32 (010)
    lw   x15, 12(x5)        # i32 (110)

    # store each register into its own 8 byte slot
    stag 10, 0,  6
    stag 11, 8,  6
    stag 12, 16, 6
    stag 13, 24, 6
    stag 14, 32, 6
    stag 15, 40, 6

    # check x0, back to back STAG, negative stack offset (-8), and immediate next instruction
    stag 0,  48, 6
    stag 15, 56, 6
    addi x21, x0, 77

    # negative offset like real stack frame (base = 0x2048, offset = -8 -> 0x2040)
    addi x22, x6, 72
    stag 11, -8, 22

    # done with valid STAG tests
    li   x7, 0x02000000
    li   x8, 0xAA
    sb   x8, 0(x7)

    # try misaligned STAG at 0x204C (not multiple of 8) -> should trap
    stag 10, 76, 6

hang:
    j    hang
