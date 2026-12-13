// Testbench for LTAG (3 cycle load of 32 bit value + 1 byte tag from 8 byte stack slot)
// Checks STAG->LTAG roundtrip for all 6 tags, canonicalization, x0 protection, and all 3 LTAG traps

module tag_testbench_ltag;

localparam MEM_ADDR_WIDTH = 16;
localparam TIMEOUT = (1<<14);

`include "tag_defs.vh"

reg clock;
reg reset = 1'b1;
reg stall = 1'b0;
wire trap;

wire [31:0] imem_addr;
reg  [31:0] imem_data;

wire        dmem_valid;
wire [31:0] dmem_addr;
wire [ 3:0] dmem_wstrb;
wire [31:0] dmem_wdata;
reg  [31:0] dmem_rdata;

reg  [31:0] irq = 'b0;

always #5 clock = clock === 1'b0;
always @(posedge clock) reset <= 0;

reg [7:0] mem [0:(1<<MEM_ADDR_WIDTH)-1];

wire wr_in_mem_range = (dmem_addr[31:2] < (1<<MEM_ADDR_WIDTH));
wire wr_in_output    = (dmem_addr == 32'h 02000000);

reg phase0_done = 0;
reg all_done    = 0;
integer trap_count = 0;

always @(posedge clock) begin
    if (!stall && !reset && dmem_valid && wr_in_output && dmem_wstrb != 0) begin
        if (dmem_wdata[7:0] == 8'hAA)
            phase0_done <= 1;
        if (dmem_wdata[7:0] == 8'hAD)
            all_done <= 1;
    end
end

integer i;
always @(posedge clock) begin
    if (!stall && !reset) begin
        imem_data <= {
            mem[{imem_addr[MEM_ADDR_WIDTH-1:2], 2'b11}],
            mem[{imem_addr[MEM_ADDR_WIDTH-1:2], 2'b10}],
            mem[{imem_addr[MEM_ADDR_WIDTH-1:2], 2'b01}],
            mem[{imem_addr[MEM_ADDR_WIDTH-1:2], 2'b00}]
        };

        if (dmem_valid) begin
            dmem_rdata <= {
                mem[{dmem_addr[MEM_ADDR_WIDTH-1:2], 2'b11}],
                mem[{dmem_addr[MEM_ADDR_WIDTH-1:2], 2'b10}],
                mem[{dmem_addr[MEM_ADDR_WIDTH-1:2], 2'b01}],
                mem[{dmem_addr[MEM_ADDR_WIDTH-1:2], 2'b00}]
            };
            for (i=0; i<4; i=i+1) begin
                if (dmem_wstrb[i]) begin
                    if (wr_in_mem_range)
                        mem[{dmem_addr[MEM_ADDR_WIDTH-1:2], i[1:0]}] <= dmem_wdata[(i*8)+: 8];
                    dmem_rdata <= 'hx;
                end
            end
        end else begin
            dmem_rdata <= 32'h XXXX_XXXX;
        end
    end
end

initial begin
    $readmemh("test_ltag.hex", mem);
    // Start stage counter at 0
    mem[16'h3000] = 8'h00;
    mem[16'h3001] = 8'h00;
    mem[16'h3002] = 8'h00;
    mem[16'h3003] = 8'h00;
end

nerv dut (
    .clock(clock),
    .reset(reset),
    .stall(stall),
    .trap(trap),

    .imem_addr(imem_addr),
    .imem_data(stall ? 32'bx : imem_data),

    .dmem_valid(dmem_valid),
    .dmem_addr(dmem_addr),
    .dmem_wstrb(dmem_wstrb),
    .dmem_wdata(dmem_wdata),
    .dmem_rdata(stall ? 32'bx : dmem_rdata),

    .irq(irq)
);

integer pass_count = 0;
integer fail_count = 0;

task check_reg;
    input [255:0] name;
    input [31:0]  got_val;
    input [31:0]  exp_val;
    input [2:0]   got_tag;
    input [2:0]   exp_tag;
    begin
        if (got_val === exp_val && got_tag === exp_tag) begin
            $display("PASS: %-30s (val 0x%08h, tag %3b)", name, got_val, got_tag);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (got 0x%08h/%3b, exp 0x%08h/%3b)",
                     name, got_val, got_tag, exp_val, exp_tag);
            fail_count = fail_count + 1;
        end
    end
endtask

reg phase0_checked = 0;

always @(posedge clock) begin
    if (!reset && trap) begin
        if (!phase0_done) begin
            $display("ERROR: unexpected trap during phase 0 at pc = 0x%08h", dut.pc);
            $finish;
        end else begin
            trap_count <= trap_count + 1;
        end
    end

    // Snapshot and verify all phase 0 registers right when 0xAA is written
    if (phase0_done && !phase0_checked) begin
        phase0_checked <= 1;
        $display("\n--- LTAG (Load Tag) verification tests ---");
        check_reg("LTAG roundtrip u8  (x10)", dut.dbg_reg_x10, 32'h000000C8, dut.dbg_tag_x10, TAG_U8);
        check_reg("LTAG roundtrip i8  (x11)", dut.dbg_reg_x11, 32'hFFFFFFC8, dut.dbg_tag_x11, TAG_I8);
        check_reg("LTAG roundtrip u16 (x12)", dut.dbg_reg_x12, 32'h0000EA60, dut.dbg_tag_x12, TAG_U16);
        check_reg("LTAG roundtrip i16 (x13)", dut.dbg_reg_x13, 32'hFFFFEA60, dut.dbg_tag_x13, TAG_I16);
        check_reg("LTAG roundtrip u32 (x14)", dut.dbg_reg_x14, 32'h89ABCDEF, dut.dbg_tag_x14, TAG_U32);
        check_reg("LTAG roundtrip i32 (x15)", dut.dbg_reg_x15, 32'h12345678, dut.dbg_tag_x15, TAG_I32);
        check_reg("LTAG re-canon i8 + pad (x16)", dut.dbg_reg_x16, 32'hFFFFFFFE, dut.dbg_tag_x16, TAG_I8);
        check_reg("LTAG re-canon u8 + pad (x17)", dut.dbg_reg_x17, 32'h000000FE, dut.dbg_tag_x17, TAG_U8);
        check_reg("LTAG x0 protection (x0)",  dut.dbg_reg_x0,  32'h00000000, dut.dbg_tag_x0,  TAG_I32);

        if (dut.dbg_reg_x18 === 32'd99) begin
            $display("PASS: %-30s (x18 = %0d)", "Post-LTAG next insn", dut.dbg_reg_x18);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (x18 = %0d, expected 99)", "Post-LTAG next insn", dut.dbg_reg_x18);
            fail_count = fail_count + 1;
        end

        check_reg("LTAG neg off + b2b STAG (x22)", dut.dbg_reg_x22, 32'h000000C8, dut.dbg_tag_x22, TAG_U8);
        check_reg("LTAG immediate load-use (x23)", dut.dbg_reg_x23, 32'd201,      dut.dbg_tag_x23, TAG_I32);
        if (dut.dbg_reg_x24 === 32'hFFFFFFC8) begin
            $display("PASS: %-30s (mem word 0x%08h)", "LTAG restored tag -> ST", dut.dbg_reg_x24);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (got 0x%08h, exp 0xFFFFFFC8)", "LTAG restored tag -> ST", dut.dbg_reg_x24);
            fail_count = fail_count + 1;
        end
    end

    if (all_done) begin
        // Verify all 4 trap tests triggered traps and did not clobber x19 / x20 / x25
        if (trap_count == 4) begin
            $display("PASS: %-30s (all 4 LTAG traps fired)", "LTAG trap tests (4/4)");
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (got %0d traps, expected 4)", "LTAG trap tests (4/4)", trap_count);
            fail_count = fail_count + 1;
        end

        if (dut.dbg_reg_x19 === 32'hCAFEBABE) begin
            $display("PASS: %-30s (x19 untouched 0x%08h)", "Upper-bit trap keeps rd", dut.dbg_reg_x19);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (x19 = 0x%08h, exp 0xCAFEBABE)", "Upper-bit trap keeps rd", dut.dbg_reg_x19);
            fail_count = fail_count + 1;
        end

        if (dut.dbg_reg_x20 === 32'hCAFEBABE) begin
            $display("PASS: %-30s (x20 untouched 0x%08h)", "Reserved 011 trap keeps rd", dut.dbg_reg_x20);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (x20 = 0x%08h, exp 0xCAFEBABE)", "Reserved 011 trap keeps rd", dut.dbg_reg_x20);
            fail_count = fail_count + 1;
        end

        if (dut.dbg_reg_x25 === 32'hCAFEBABE) begin
            $display("PASS: %-30s (x25 untouched 0x%08h)", "Reserved 111 trap keeps rd", dut.dbg_reg_x25);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (x25 = 0x%08h, exp 0xCAFEBABE)", "Reserved 111 trap keeps rd", dut.dbg_reg_x25);
            fail_count = fail_count + 1;
        end

        $display("----------------------------------------------");
        $display("Total: %0d passed, %0d failed\n", pass_count, fail_count);
        $finish;
    end
end

integer cycles = 0;
always @(posedge clock) begin
    cycles <= cycles + 1;
    if (cycles > TIMEOUT) begin
        $display("ERROR: timed out after %0d cycles (phase0_done=%0d, trap_count=%0d)", TIMEOUT, phase0_done, trap_count);
        $finish;
    end
end

endmodule
