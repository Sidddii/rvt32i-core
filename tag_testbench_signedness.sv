// Testbench for signed/unsigned comparisons (SLT, SLTI) and polymorphic branches (BLT, BGE)
// Checks that only u32 triggers unsigned comparison and smaller unsigned tags (u8, u16) work properly with signed values

module tag_testbench_signedness;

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

reg done = 0;
always @(posedge clock) begin
    if (!stall && !reset && dmem_valid && wr_in_output &&
        dmem_wstrb != 0 && dmem_wdata[7:0] == 8'hAA)
    begin
        done <= 1;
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
    $readmemh("test_signedness.hex", mem);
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

function [31:0] read_word;
    input [15:0] addr;
    begin
        read_word = {mem[addr+3], mem[addr+2], mem[addr+1], mem[addr]};
    end
endfunction

integer pass_count = 0;
integer fail_count = 0;

task check_result;
    input [255:0] name;
    input [15:0]  addr;
    input [31:0]  expected;
    reg   [31:0]  actual;
    begin
        actual = read_word(addr);
        if (actual === expected) begin
            $display("PASS: %-30s (got %0d)", name, actual);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (got %0d, expected %0d)", name, actual, expected);
            fail_count = fail_count + 1;
        end
    end
endtask

task check_tag;
    input [255:0] name;
    input [2:0]   actual_tag;
    input [2:0]   expected_tag;
    begin
        if (actual_tag === expected_tag) begin
            $display("PASS: %-30s (tag %3b)", name, actual_tag);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-30s (tag %3b, expected %3b)", name, actual_tag, expected_tag);
            fail_count = fail_count + 1;
        end
    end
endtask

always @(posedge clock) begin
    if (!reset && trap) begin
        $display("ERROR: unexpected trap at pc = 0x%08h", dut.pc);
        $finish;
    end
    if (done) begin
        $display("\n--- Signedness comparison and branch tests ---");

        // SLT tests
        check_result("SLT u8(200) < i32(-1)",       16'h2000, 32'd0);
        check_result("SLT i32(-1) < u8(200)",       16'h2004, 32'd1);
        check_result("SLT u16(60000) < i16(-5536)", 16'h2008, 32'd0);
        check_result("SLT i8(-56) < u8(200)",       16'h200C, 32'd1);
        check_result("SLT u8(200) < u8(10)",        16'h2010, 32'd0);
        check_result("SLT u8(10) < u8(200)",        16'h2014, 32'd1);
        check_result("SLT i32(-1) < i32(2)",        16'h2018, 32'd1);
        check_result("SLT u32(4.29B) < i32(2)",     16'h201C, 32'd0);
        check_result("SLT u32(4B) < i32(-1)",       16'h2020, 32'd1);
        check_result("SLT u32(200) < i16(-5536)",   16'h2024, 32'd1);

        // SLTI tests
        check_result("SLTI u8(200) < -1",           16'h2028, 32'd0);
        check_result("SLTI u16(60000) < -5",        16'h202C, 32'd0);
        check_result("SLTI i8(-56) < 10",           16'h2030, 32'd1);
        check_result("SLTI u32(4.29B) < 2",         16'h2034, 32'd0);
        check_result("SLTI u32(200) < -1",          16'h2038, 32'd1);

        // BLT tests
        check_result("BLT u8(200) < i32(-1)",       16'h203C, 32'd0);
        check_result("BLT i32(-1) < u8(200)",       16'h2040, 32'd1);
        check_result("BLT u32(4.29B) < i32(2)",     16'h2044, 32'd0);
        check_result("BLT u32(4B) < i32(-1)",       16'h2048, 32'd1);
        check_result("BLT i8(-56) < i16(-5536)",    16'h204C, 32'd0);

        // BGE tests
        check_result("BGE u8(200) >= i32(-1)",      16'h2050, 32'd1);
        check_result("BGE i32(-1) >= u8(200)",      16'h2054, 32'd0);
        check_result("BGE u32(4.29B) >= i32(2)",    16'h2058, 32'd1);
        check_result("BGE u32(4B) >= i32(-1)",      16'h205C, 32'd0);
        check_result("BGE u8(200) >= u8(200)",      16'h2060, 32'd1);

        // Boundary edge cases
        check_result("SLT i32(INT_MIN) < i32(MAX)", 16'h2064, 32'd1);
        check_result("SLT u32(0x80000000) < MAX",   16'h2068, 32'd0);
        check_result("SLT x0 < u32(0x80000000)",    16'h206C, 32'd1);
        check_result("SLT u32(0x80000000) < x0",    16'h2070, 32'd0);
        check_result("SLT i8(-128) < u8(128)",      16'h2074, 32'd1);
        check_result("SLT i16(-32768) < u16(32768)",16'h2078, 32'd1);
        check_result("SLT u8(200) < u32(200)",      16'h207C, 32'd0);
        check_result("BGE u8(200) >= u32(200)",     16'h2080, 32'd1);

        // Tag checks
        check_tag("SLT result tag (x28)",  dut.dbg_tag_x28, TAG_I32);
        check_tag("SLTI result tag (x29)", dut.dbg_tag_x29, TAG_I32);
        check_tag("LWU input tag (x15)",   dut.dbg_tag_x15, TAG_U32);

        $display("----------------------------------------------");
        $display("Total: %0d passed, %0d failed\n", pass_count, fail_count);
        $finish;
    end
end

integer cycles = 0;
always @(posedge clock) begin
    cycles <= cycles + 1;
    if (cycles > TIMEOUT) begin
        $display("ERROR: timed out after %0d cycles", TIMEOUT);
        $finish;
    end
end

endmodule
