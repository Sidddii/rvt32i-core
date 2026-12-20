# Testbench assembly for signed/unsigned comparisons (SLT, SLTI) and branches (BLT, BGE)
# Checks mixed tag combinations across u8, i8, u16, i16, u32, i32
# Results get stored at 0x2000, then writes 0xAA to 0x02000000 when finished

.macro lwu rd, imm, rs1
    .word (((\imm) & 0xfff) << 20) | ((\rs1) << 15) | (6 << 12) | ((\rd) << 7) | 0x03
.endm

.section .text
.global main

main:
    li   x5, 0x1000         # base addr for test values
    li   x6, 0x2000         # base addr for storing results

    # store test patterns into memory first
    li   x7, 0x000000C8     # 200 as u8, -56 as i8
    sb   x7, 0(x5)

    li   x7, 0x0000EA60     # 60000 as u16, -5536 as i16
    sb   x7, 4(x5)

    li   x7, 0xFFFFFFFF     # -1 as i32, 4294967295 as u32
    sb   x7, 8(x5)

    li   x7, 0xEE6B2800     # 4000000000 as u32
    sb   x7, 12(x5)

    li   x7, 2
    sb   x7, 16(x5)

    li   x7, 10
    sb   x7, 20(x5)

    li   x7, 0x80000000     # INT32_MIN (-2147483648 as i32, 2147483648 as u32)
    sb   x7, 24(x5)

    li   x7, 0x7FFFFFFF     # INT32_MAX (+2147483647)
    sb   x7, 28(x5)

    li   x7, 0x00008080     # byte 0 = 0x80 (-128 as i8, 128 as u8), half 0 = 0x8080
    sb   x7, 32(x5)

    li   x7, 0x00008000     # half 0 = 0x8000 (-32768 as i16, 32768 as u16)
    sb   x7, 36(x5)

    # load values with their tags
    lbu  x10, 0(x5)         # 200 (u8)
    lb   x11, 0(x5)         # -56 (i8)
    lhu  x12, 4(x5)         # 60000 (u16)
    lh   x13, 4(x5)         # -5536 (i16)
    lw   x14, 8(x5)         # -1 (i32)
    lwu  15,  8, 5          # 4294967295 (u32)
    lwu  16,  12, 5         # 4000000000 (u32)
    lw   x17, 16(x5)        # 2 (i32)
    lbu  x18, 20(x5)        # 10 (u8)
    lwu  19,  0, 5          # 200 (u32)

    # --- SLT tests ---
    slt  x20, x10, x14      # u8(200) < i32(-1) -> 0
    sb   x20, 0(x6)

    slt  x20, x14, x10      # i32(-1) < u8(200) -> 1
    sb   x20, 4(x6)

    slt  x20, x12, x13      # u16(60000) < i16(-5536) -> 0
    sb   x20, 8(x6)

    slt  x20, x11, x10      # i8(-56) < u8(200) -> 1
    sb   x20, 12(x6)

    slt  x20, x10, x18      # u8(200) < u8(10) -> 0
    sb   x20, 16(x6)

    slt  x20, x18, x10      # u8(10) < u8(200) -> 1
    sb   x20, 20(x6)

    slt  x20, x14, x17      # i32(-1) < i32(2) -> 1
    sb   x20, 24(x6)

    slt  x20, x15, x17      # u32(4.29B) < i32(2) -> 0 (unsigned)
    sb   x20, 28(x6)

    slt  x20, x16, x14      # u32(4B) < i32(-1) -> 1 (promotes to u32)
    sb   x20, 32(x6)

    slt  x28, x19, x13      # u32(200) < i16(-5536) -> 1, keep in x28 to check tag
    sb   x28, 36(x6)

    # --- SLTI tests ---
    slti x20, x10, -1       # u8(200) < -1 -> 0
    sb   x20, 40(x6)

    slti x20, x12, -5       # u16(60000) < -5 -> 0
    sb   x20, 44(x6)

    slti x20, x11, 10       # i8(-56) < 10 -> 1
    sb   x20, 48(x6)

    slti x20, x15, 2        # u32(4.29B) < 2 -> 0
    sb   x20, 52(x6)

    slti x29, x19, -1       # u32(200) < -1 -> 1, keep in x29 to check tag
    sb   x29, 56(x6)

    # --- BLT branch tests ---
    li   x20, 0
    blt  x10, x14, blt1_t   # u8(200) < i32(-1) -> not taken
    j    blt1_d
blt1_t:
    li   x20, 1
blt1_d:
    sb   x20, 60(x6)

    li   x20, 0
    blt  x14, x10, blt2_t   # i32(-1) < u8(200) -> taken
    j    blt2_d
blt2_t:
    li   x20, 1
blt2_d:
    sb   x20, 64(x6)

    li   x20, 0
    blt  x15, x17, blt3_t   # u32(4.29B) < i32(2) -> not taken
    j    blt3_d
blt3_t:
    li   x20, 1
blt3_d:
    sb   x20, 68(x6)

    li   x20, 0
    blt  x16, x14, blt4_t   # u32(4B) < i32(-1) -> taken
    j    blt4_d
blt4_t:
    li   x20, 1
blt4_d:
    sb   x20, 72(x6)

    li   x20, 0
    blt  x11, x13, blt5_t   # i8(-56) < i16(-5536) -> not taken
    j    blt5_d
blt5_t:
    li   x20, 1
blt5_d:
    sb   x20, 76(x6)

    # --- BGE branch tests ---
    li   x20, 0
    bge  x10, x14, bge1_t   # u8(200) >= i32(-1) -> taken
    j    bge1_d
bge1_t:
    li   x20, 1
bge1_d:
    sb   x20, 80(x6)

    li   x20, 0
    bge  x14, x10, bge2_t   # i32(-1) >= u8(200) -> not taken
    j    bge2_d
bge2_t:
    li   x20, 1
bge2_d:
    sb   x20, 84(x6)

    li   x20, 0
    bge  x15, x17, bge3_t   # u32(4.29B) >= i32(2) -> taken
    j    bge3_d
bge3_t:
    li   x20, 1
bge3_d:
    sb   x20, 88(x6)

    li   x20, 0
    bge  x16, x14, bge4_t   # u32(4B) >= i32(-1) -> not taken
    j    bge4_d
bge4_t:
    li   x20, 1
bge4_d:
    sb   x20, 92(x6)

    li   x20, 0
    bge  x10, x10, bge5_t   # u8(200) >= u8(200) -> taken (equal)
    j    bge5_d
bge5_t:
    li   x20, 1
bge5_d:
    sb   x20, 96(x6)

    # --- Extra boundary edge cases ---
    lw   x21, 24(x5)        # INT32_MIN (i32)
    lw   x22, 28(x5)        # INT32_MAX (i32)
    lwu  23,  24, 5         # 0x80000000 (u32 = +2.14B)

    slt  x20, x21, x22      # i32(INT_MIN) < i32(INT_MAX) -> 1
    sb   x20, 100(x6)

    slt  x20, x23, x22      # u32(0x80000000) < i32(0x7FFFFFFF) -> 0 (unsigned!)
    sb   x20, 104(x6)

    slt  x20, x0, x23       # x0(0, i32) < u32(0x80000000) -> 1
    sb   x20, 108(x6)

    slt  x20, x23, x0       # u32(0x80000000) < x0(0, i32) -> 0
    sb   x20, 112(x6)

    lb   x24, 32(x5)        # i8(-128)
    lbu  x25, 32(x5)        # u8(128)
    slt  x20, x24, x25      # i8(-128) < u8(128) -> 1
    sb   x20, 116(x6)

    lh   x26, 36(x5)        # i16(-32768)
    lhu  x27, 36(x5)        # u16(32768)
    slt  x20, x26, x27      # i16(-32768) < u16(32768) -> 1
    sb   x20, 120(x6)

    slt  x20, x10, x19      # u8(200) < u32(200) -> 0 (equal across different tags)
    sb   x20, 124(x6)

    li   x20, 0
    bge  x10, x19, bge6_t   # u8(200) >= u32(200) -> 1 (equal across different tags)
    j    bge6_d
bge6_t:
    li   x20, 1
bge6_d:
    sb   x20, 128(x6)

    # done flag
    li   x7, 0x02000000
    li   x8, 0xAA
    sb   x8, 0(x7)

hang:
    j    hang
