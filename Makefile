#  NERV -- Naive Educational RISC-V Processor
#
#  Copyright (C) 2020  N. Engelhardt <nak@yosyshq.com>
#  Copyright (C) 2020  Claire Xenia Wolf <claire@yosyshq.com>
#
#  Permission to use, copy, modify, and/or distribute this software for any
#  purpose with or without fee is hereby granted, provided that the above
#  copyright notice and this permission notice appear in all copies.
#
#  THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
#  WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
#  MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
#  ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
#  WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
#  ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
#  OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.

TOOLCHAIN_PREFIX?=riscv64-elf-

RISCV_ARCH?=rv32i$(shell $(TOOLCHAIN_PREFIX)as -march=rv32i_zicsr --dump-config 2>/dev/null && echo _zicsr)

test: firmware.hex testbench
	vvp -N testbench +vcd

firmware.elf: firmware.s vectors.s firmware.c
	$(TOOLCHAIN_PREFIX)gcc -march=$(RISCV_ARCH) -mabi=ilp32 -Os -Wall -Wextra -Wl,-Bstatic,-T,sections.lds,--strip-debug -ffreestanding -nostdlib -o $@ $^

firmware.hex: firmware.elf
	$(TOOLCHAIN_PREFIX)objcopy -O verilog $< $@

testbench: testbench.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv
	iverilog -g2012 -o testbench -D STALL -D NERV_DBGREGS testbench.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv

# ── Tagged Load Instruction Test ──────────────────────────────────────────────
test_loads: test_loads.hex tag_testbench_bin
	vvp -N tag_testbench_bin

test_loads.elf: test_loads.s
	$(TOOLCHAIN_PREFIX)gcc -march=$(RISCV_ARCH) -mabi=ilp32 -nostdlib -Ttext=0x0 -o $@ $^

test_loads.hex: test_loads.elf
	$(TOOLCHAIN_PREFIX)objcopy -O verilog $< $@

tag_testbench_bin: tag_testbench.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv
	iverilog -g2012 -o tag_testbench_bin -D NERV_DBGREGS tag_testbench.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv

# ── Tagged Store Instruction Test ─────────────────────────────────────────────
test_stores: test_stores.hex tag_testbench_stores_bin
	vvp -N tag_testbench_stores_bin

test_stores.elf: test_stores.s
	$(TOOLCHAIN_PREFIX)gcc -march=$(RISCV_ARCH) -mabi=ilp32 -nostdlib -Ttext=0x0 -o $@ $^

test_stores.hex: test_stores.elf
	$(TOOLCHAIN_PREFIX)objcopy -O verilog $< $@

tag_testbench_stores_bin: tag_testbench_stores.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv
	iverilog -g2012 -o tag_testbench_stores_bin -D NERV_DBGREGS tag_testbench_stores.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv

# ── Alfageme memcpy Benchmark ─────────────────────────────────────────────────
test_memcpy: test_memcpy.hex test_memcpy_bin
	vvp -N test_memcpy_bin

test_memcpy.elf: test_memcpy.s
	$(TOOLCHAIN_PREFIX)gcc -march=$(RISCV_ARCH) -mabi=ilp32 -nostdlib -Ttext=0x0 -o $@ $^

test_memcpy.hex: test_memcpy.elf
	$(TOOLCHAIN_PREFIX)objcopy -O verilog $< $@

test_memcpy_bin: tag_testbench_memcpy.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv
	iverilog -g2012 -o test_memcpy_bin -D NERV_DBGREGS tag_testbench_memcpy.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv

# ── Baig & Dalsgaard Fibonacci Benchmark ──────────────────────────────────────
test_fibonacci: test_fibonacci.hex test_fibonacci_bin
	vvp -N test_fibonacci_bin

test_fibonacci.elf: test_fibonacci.s
	$(TOOLCHAIN_PREFIX)gcc -march=$(RISCV_ARCH) -mabi=ilp32 -nostdlib -Ttext=0x0 -o $@ $^

test_fibonacci.hex: test_fibonacci.elf
	$(TOOLCHAIN_PREFIX)objcopy -O verilog $< $@

test_fibonacci_bin: tag_testbench_fibonacci.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv
	iverilog -g2012 -o test_fibonacci_bin -D NERV_DBGREGS tag_testbench_fibonacci.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv

# Signedness comparison and branch test
test_signedness: test_signedness.hex tag_testbench_signedness_bin
	vvp -N tag_testbench_signedness_bin

test_signedness.elf: test_signedness.s
	$(TOOLCHAIN_PREFIX)gcc -march=$(RISCV_ARCH) -mabi=ilp32 -nostdlib -Ttext=0x0 -o $@ $^

test_signedness.hex: test_signedness.elf
	$(TOOLCHAIN_PREFIX)objcopy -O verilog $< $@

tag_testbench_signedness_bin: tag_testbench_signedness.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv
	iverilog -g2012 -o tag_testbench_signedness_bin -D NERV_DBGREGS tag_testbench_signedness.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv

# STAG (Store Tag) test
test_stag: test_stag.hex tag_testbench_stag_bin
	vvp -N tag_testbench_stag_bin

test_stag.elf: test_stag.s
	$(TOOLCHAIN_PREFIX)gcc -march=$(RISCV_ARCH) -mabi=ilp32 -nostdlib -Ttext=0x0 -o $@ $^

test_stag.hex: test_stag.elf
	$(TOOLCHAIN_PREFIX)objcopy -O verilog $< $@

tag_testbench_stag_bin: tag_testbench_stag.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv
	iverilog -g2012 -o tag_testbench_stag_bin -D NERV_DBGREGS tag_testbench_stag.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv

# LTAG (Load Tag) test
test_ltag: test_ltag.hex tag_testbench_ltag_bin
	vvp -N tag_testbench_ltag_bin

test_ltag.elf: test_ltag.s
	$(TOOLCHAIN_PREFIX)gcc -march=$(RISCV_ARCH) -mabi=ilp32 -nostdlib -Ttext=0x0 -o $@ $^

test_ltag.hex: test_ltag.elf
	$(TOOLCHAIN_PREFIX)objcopy -O verilog $< $@

tag_testbench_ltag_bin: tag_testbench_ltag.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv
	iverilog -g2012 -o tag_testbench_ltag_bin -D NERV_DBGREGS tag_testbench_ltag.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv

# Cast instructions (CTUB..CTSW) test
test_casts: test_casts.hex tag_testbench_casts_bin
	vvp -N tag_testbench_casts_bin

test_casts.elf: test_casts.s
	$(TOOLCHAIN_PREFIX)gcc -march=$(RISCV_ARCH) -mabi=ilp32 -nostdlib -Ttext=0x0 -o $@ $^

test_casts.hex: test_casts.elf
	$(TOOLCHAIN_PREFIX)objcopy -O verilog $< $@

tag_testbench_casts_bin: tag_testbench_casts.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv
	iverilog -g2012 -o tag_testbench_casts_bin -D NERV_DBGREGS tag_testbench_casts.sv nerv.sv tag_regfile.sv tag_canonicalizer.sv


checks:
	python3 ../../checks/genchecks.py
	$(MAKE) -C checks

check: checks
	bash cexdata.sh
	cat cexdata/warnings.txt
	cat cexdata/status.txt

show:
	gtkwave testbench.vcd testbench.gtkw >> gtkwave.log 2>&1 &

trace:
	gtkwave cexdata/checks_$(TRACE_CHECK)_ch0.vcd trace.gtkw >> gtkwave.log 2>&1 &

clean:
	rm -rf firmware.elf firmware.hex testbench testbench.vcd gtkwave.log
	rm -rf test_loads.elf test_loads.hex tag_testbench_bin
	rm -rf test_stores.elf test_stores.hex tag_testbench_stores_bin
	rm -rf test_memcpy.elf test_memcpy.hex test_memcpy_bin
	rm -rf test_fibonacci.elf test_fibonacci.hex test_fibonacci_bin
	rm -rf test_signedness.elf test_signedness.hex tag_testbench_signedness_bin
	rm -rf test_stag.elf test_stag.hex tag_testbench_stag_bin
	rm -rf test_ltag.elf test_ltag.hex tag_testbench_ltag_bin
	rm -rf test_casts.elf test_casts.hex tag_testbench_casts_bin
	rm -rf disasm.o disasm.s checks/ cexdata/
