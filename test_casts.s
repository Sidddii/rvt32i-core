# Test for RVT32I Cast Instructions (OPCODE_CUSTOM_3 = 7'b1111011)
# Tests CTUB, CTUH, CTUW, CTSB, CTSH, CTSW, narrowing/widening conversions,
# cast -> polymorphic ST/SR/SLT integration, x0 protection, and illegal cast traps.

.macro cast_raw upper17, tag3, rd
    .word (((\upper17) & 0x1ffff) << 15) | (((\tag3) & 0x7) << 12) | (((\rd) & 0x1f) << 7) | 0x7b
.endm

.macro ctub rd
    cast_raw 0, 0, \rd
.endm
.macro ctuh rd
    cast_raw 0, 1, \rd
.endm
.macro ctuw rd
    cast_raw 0, 2, \rd
.endm
.macro ctsb rd
    cast_raw 0, 4, \rd
.endm
.macro ctsh rd
    cast_raw 0, 5, \rd
.endm
.macro ctsw rd
    cast_raw 0, 6, \rd
.endm

.section .text
.global main

main:
    # Traps jump back to 0x0, use 0x3000 as stage counter for trap tests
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

    # Stage 0: All 6 Cast Instructions + Conversions
    # Test 1: CTUB on 0x123456FE -> 0x000000FE (u8)
    li   x10, 0x123456FE
    ctub 10

    # Test 2: CTUH on 0x12348001 -> 0x00008001 (u16)
    li   x11, 0x12348001
    ctuh 11

    # Test 3: CTUW on 0x89ABCDEF -> 0x89ABCDEF (u32)
    li   x12, 0x89ABCDEF
    ctuw 12

    # Test 4: CTSB on 0x123456FE -> 0xFFFFFFFE (i8, -2)
    li   x13, 0x123456FE
    ctsb 13

    # Test 5: CTSH on 0x12348001 -> 0xFFFF8001 (i16, -32767)
    li   x14, 0x12348001
    ctsh 14

    # Test 6: CTSW on 0x89ABCDEF (from u32) -> 0x89ABCDEF (i32)
    li   x15, 0x89ABCDEF
    ctuw 15
    ctsw 15

    # Test 7: Widening signed byte (-2) -> i32 via CTSW keeps 0xFFFFFFFE (i32)
    li   x16, 0x000000FE
    ctsb 16                 # -2 as i8 (0xFFFFFFFE)
    ctsw 16                 # -2 as i32 (0xFFFFFFFE)

    # Test 8: Widening unsigned byte (254) -> i32 via CTSW keeps 0x000000FE (i32)
    li   x17, 0xFFFFFFFE
    ctub 17                 # 254 as u8 (0x000000FE)
    ctsw 17                 # +254 as i32 (0x000000FE)

    # Test 9: Cast u32 -> logical right shift vs Cast i32 -> arithmetic right shift
    li   x18, 0x80000000
    ctuw 18
    srli x18, x18, 4        # u32 logical shift -> 0x08000000 (u32)

    li   x19, 0x80000000
    ctsw 19
    srli x19, x19, 4        # i32 arithmetic shift (polymorphic SRI) -> 0xF8000000 (i32)

    # Test 10: Cast i32 -> u8 then polymorphic store ST writes ONLY 1 byte
    li   x5, 0x2000
    li   x7, 0xFFFFFFFF
    sb   x7, 0(x5)
    li   x20, 0x123456AB
    ctub 20                 # tag becomes u8 (0x000000AB)
    sb   x20, 0(x5)         # polymorphic ST writes 1 byte -> 0xFFFFFFAB
    lw   x21, 0(x5)

    # Test 11: x0 protection (ctub x0 must keep x0 = 0, tag i32)
    ctub 0

    # Signal stage 0 done (0xAA) and advance stage to 1
    li   x7, 1
    sb   x7, 0(x3)
    li   x7, 0x02000000
    li   x8, 0xAA
    sb   x8, 0(x7)

    # Trap 1: non-zero rs1 field [19:15] = 1 -> must trap
    li   x22, 0xCAFEBABE
    cast_raw 1, 0, 22
    j    fail_hang

trap_test_2:
    # Trap 2: non-zero upper bits [31:20] = 1 (upper17 = 0x20) -> must trap
    li   x23, 0xCAFEBABE
    li   x7, 2
    sb   x7, 0(x3)
    cast_raw 0x20, 0, 23
    j    fail_hang

trap_test_3:
    # Trap 3: reserved tag 3'b011 -> must trap
    li   x24, 0xCAFEBABE
    li   x7, 3
    sb   x7, 0(x3)
    cast_raw 0, 3, 24
    j    fail_hang

trap_test_4:
    # Trap 4: reserved tag 3'b111 -> must trap
    li   x25, 0xCAFEBABE
    li   x7, 4
    sb   x7, 0(x3)
    cast_raw 0, 7, 25
    j    fail_hang

all_done:
    li   x7, 0x02000000
    li   x8, 0xAD
    sb   x8, 0(x7)

fail_hang:
    j    fail_hang
