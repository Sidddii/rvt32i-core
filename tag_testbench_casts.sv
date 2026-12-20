// Testbench for RVT32I Cast Instructions (CTUB, CTUH, CTUW, CTSB, CTSH, CTSW)
// Checks all 6 casts, widening/narrowing conversions, shift/store tag behavior, x0, and traps

module tag_testbench_casts;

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
    $readmemh("test_casts.hex", mem);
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

    if (phase0_done && !phase0_checked) begin
        phase0_checked <= 1;
        $display("\n--- Cast instruction (CT*) verification tests ---");
        check_reg("CTUB 0x123456FE -> u8  (x10)", dut.dbg_reg_x10, 32'h000000FE, dut.dbg_tag_x10, TAG_U8);
        check_reg("CTUH 0x12348001 -> u16 (x11)", dut.dbg_reg_x11, 32'h00008001, dut.dbg_tag_x11, TAG_U16);
        check_reg("CTUW 0x89ABCDEF -> u32 (x12)", dut.dbg_reg_x12, 32'h89ABCDEF, dut.dbg_tag_x12, TAG_U32);
        check_reg("CTSB 0x123456FE -> i8  (x13)", dut.dbg_reg_x13, 32'hFFFFFFFE, dut.dbg_tag_x13, TAG_I8);
        check_reg("CTSH 0x12348001 -> i16 (x14)", dut.dbg_reg_x14, 32'hFFFF8001, dut.dbg_tag_x14, TAG_I16);
        check_reg("CTSW u32 -> i32        (x15)", dut.dbg_reg_x15, 32'h89ABCDEF, dut.dbg_tag_x15, TAG_I32);
        check_reg("CTSB -> CTSW (-2)      (x16)", dut.dbg_reg_x16, 32'hFFFFFFFE, dut.dbg_tag_x16, TAG_I32);
        check_reg("CTUB -> CTSW (+254)    (x17)", dut.dbg_reg_x17, 32'h000000FE, dut.dbg_tag_x17, TAG_I32);
        check_reg("CTUW -> SRI logical    (x18)", dut.dbg_reg_x18, 32'h08000000, dut.dbg_tag_x18, TAG_U32);
        check_reg("CTSW -> SRI arithmetic (x19)", dut.dbg_reg_x19, 32'hF8000000, dut.dbg_tag_x19, TAG_I32);
        check_reg("CTUB -> ST 1-byte      (x21)", dut.dbg_reg_x21, 32'hFFFFFFAB, dut.dbg_tag_x21, TAG_I32);
        check_reg("CTUB x0 protection     (x0)",  dut.dbg_reg_x0,  32'h00000000, dut.dbg_tag_x0,  TAG_I32);
    end

    if (all_done) begin
        if (trap_count == 4) begin
            $display("PASS: %-30s (all 4 cast traps fired)", "Cast trap tests (4/4)");
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (got %0d traps, expected 4)", "Cast trap tests (4/4)", trap_count);
            fail_count = fail_count + 1;
        end

        if (dut.dbg_reg_x22 === 32'hCAFEBABE && dut.dbg_reg_x23 === 32'hCAFEBABE &&
            dut.dbg_reg_x24 === 32'hCAFEBABE && dut.dbg_reg_x25 === 32'hCAFEBABE) begin
            $display("PASS: %-30s (x22..x25 untouched)", "Trapped casts keep rd");
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (one of x22..x25 modified)", "Trapped casts keep rd");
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
