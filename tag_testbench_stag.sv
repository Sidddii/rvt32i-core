// Testbench for STAG (2 cycle store of 32 bit value + 1 byte tag into 8 byte stack slot)
// Also checks padding bytes 5..7 stay untouched and misaligned addr traps properly

module tag_testbench_stag;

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

reg phase1_done = 0;
reg trap_seen   = 0;
integer post_cycles = 0;

always @(posedge clock) begin
    if (!stall && !reset && dmem_valid && wr_in_output &&
        dmem_wstrb != 0 && dmem_wdata[7:0] == 8'hAA)
    begin
        phase1_done <= 1;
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
    $readmemh("test_stag.hex", mem);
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

task check_slot;
    input [255:0] name;
    input [15:0]  base_addr;
    input [31:0]  exp_data;
    input [2:0]   exp_tag;
    reg   [31:0]  got_data;
    reg   [31:0]  got_tag_word;
    reg   [31:0]  exp_tag_word;
    begin
        got_data     = read_word(base_addr);
        got_tag_word = read_word(base_addr + 16'd4);
        // Byte 4 has {5'b0, tag}, padding bytes 5..7 must remain 0xDEADBE
        exp_tag_word = {24'hDEADBE, 5'b00000, exp_tag};

        if (got_data === exp_data && got_tag_word === exp_tag_word) begin
            $display("PASS: %-28s (data 0x%08h, tag_word 0x%08h)", name, got_data, got_tag_word);
            pass_count = pass_count + 1;
        end else begin
            $display("FAIL: %-28s (got data 0x%08h exp 0x%08h | got tag_word 0x%08h exp 0x%08h)",
                     name, got_data, exp_data, got_tag_word, exp_tag_word);
            fail_count = fail_count + 1;
        end
    end
endtask

always @(posedge clock) begin
    // Unexpected trap during phase 1
    if (!reset && !phase1_done && trap) begin
        $display("ERROR: unexpected trap during phase 1 at pc = 0x%08h", dut.pc);
        $finish;
    end

    // After phase 1, watch for expected trap on misaligned STAG (0x2044)
    if (phase1_done) begin
        if (trap)
            trap_seen <= 1;
        post_cycles <= post_cycles + 1;

        if (trap_seen || post_cycles >= 20) begin
            $display("\n--- STAG (Store Tag) verification tests ---");

            check_slot("STAG u8  slot 0 (0x2000)", 16'h2000, 32'h000000C8, TAG_U8);
            check_slot("STAG i8  slot 1 (0x2008)", 16'h2008, 32'hFFFFFFC8, TAG_I8);
            check_slot("STAG u16 slot 2 (0x2010)", 16'h2010, 32'h0000EA60, TAG_U16);
            check_slot("STAG i16 slot 3 (0x2018)", 16'h2018, 32'hFFFFEA60, TAG_I16);
            check_slot("STAG u32 slot 4 (0x2020)", 16'h2020, 32'h89ABCDEF, TAG_U32);
            check_slot("STAG i32 slot 5 (0x2028)", 16'h2028, 32'h12345678, TAG_I32);
            check_slot("STAG x0  slot 6 (0x2030)", 16'h2030, 32'h00000000, TAG_I32);
            check_slot("STAG b2b slot 7 (0x2038)", 16'h2038, 32'h12345678, TAG_I32);
            check_slot("STAG neg off -8 (0x2040)", 16'h2040, 32'hFFFFFFC8, TAG_I8);

            // Check instruction immediately after STAG executed cleanly
            if (dut.dbg_reg_x21 === 32'd77) begin
                $display("PASS: %-28s (x21 = %0d)", "Post-STAG next insn", dut.dbg_reg_x21);
                pass_count = pass_count + 1;
            end else begin
                $display("FAIL: %-28s (x21 = %0d, expected 77)", "Post-STAG next insn", dut.dbg_reg_x21);
                fail_count = fail_count + 1;
            end

            // Check misaligned STAG (0x204C) trapped and did NOT write to RAM
            if (trap_seen && read_word(16'h204C) === 32'hDEADBEEF) begin
                $display("PASS: %-28s (trap=1, mem untouched 0x%08h)", "Misaligned STAG trap", read_word(16'h204C));
                pass_count = pass_count + 1;
            end else begin
                $display("FAIL: %-28s (trap=%0d, mem 0x%08h)", "Misaligned STAG trap", trap_seen, read_word(16'h204C));
                fail_count = fail_count + 1;
            end

            $display("----------------------------------------------");
            $display("Total: %0d passed, %0d failed\n", pass_count, fail_count);
            $finish;
        end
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
