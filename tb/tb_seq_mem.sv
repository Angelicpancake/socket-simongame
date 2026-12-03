// tb_seq_mem.sv  -- self-checking testbench for seq_mem.sv
// Checks:
//   1. write N entries, read them all back identically with exactly 1-cycle latency
//   2. rvalid follows re by exactly one cycle
//   3. overwrites replace the old value
//   4. same-cycle read and write to the same address returns the OLD value (read-first),
//      and the new value on the next read
//   5. reset clears only rdata/rvalid; memory contents survive reset
// Waveform: docs/waveforms/tb_seq_mem.vcd
`timescale 1ns/1ps
module tb_seq_mem;
  import simon_pkg::*;

  localparam int DEPTH  = 128;
  localparam int ADDR_W = 7;
  localparam int N      = DEPTH;   // fill the whole memory

  logic clk = 0, nrst;
  logic we, re;
  logic [ADDR_W-1:0] waddr, raddr;
  light_t wdata, rdata;
  logic rvalid;

  always #5 clk = ~clk;   // 100 MHz

  seq_mem #(.DEPTH(DEPTH)) dut (
    .clk(clk), .nrst(nrst), .we(we), .waddr(waddr), .wdata(wdata),
    .re(re), .raddr(raddr), .rdata(rdata), .rvalid(rvalid));

  light_t golden [DEPTH];
  int errors = 0;

  // Drive inputs just after the edge, sample just before the next one.
  task automatic write(input int a, input light_t d);
    we = 1; waddr = a; wdata = d;
    @(posedge clk); #1;
    we = 0;
    golden[a] = d;
  endtask

  // Present raddr, check rdata exactly one clock later (and not before).
  task automatic read_check(input int a, input light_t exp, input string what);
    re = 1; raddr = a;
    @(posedge clk); #1;
    re = 0;
    if (rvalid !== 1'b1) begin $error("%s: rvalid not high 1 cycle after re (addr %0d)", what, a); errors++; end
    if (rdata  !== exp)  begin $error("%s: addr %0d read %0d, expected %0d", what, a, rdata, exp); errors++; end
    @(posedge clk); #1;
    if (rvalid !== 1'b0) begin $error("%s: rvalid stayed high with re low", what); errors++; end
  endtask

  initial begin
    $dumpfile("docs/waveforms/tb_seq_mem.vcd");
    $dumpvars(0, tb_seq_mem);
    nrst = 0; we = 0; re = 0; waddr = '0; raddr = '0; wdata = '0;
    @(posedge clk); @(posedge clk); #1;
    if (rdata !== '0 || rvalid !== 0) begin $error("reset did not clear rdata/rvalid"); errors++; end
    nrst = 1;

    // ---- 1. write N entries, read back ----
    for (int i = 0; i < N; i++) write(i, light_t'($urandom_range(0, NUM_LIGHTS-1)));
    for (int i = 0; i < N; i++) read_check(i, golden[i], "readback");
    $display("Wrote and read back %0d entries.", N);

    // ---- 1b. exact latency: rdata must NOT change in the same cycle raddr changes ----
    write(10, 3'd1); write(11, 3'd4);
    re = 1; raddr = 10; @(posedge clk); #1;      // rdata now = mem[10]
    raddr = 11; #2;                              // change raddr mid-cycle
    if (rdata !== 3'd1) begin $error("latency: rdata changed before the clock edge"); errors++; end
    @(posedge clk); #1;
    if (rdata !== 3'd4) begin $error("latency: rdata not updated 1 cycle later"); errors++; end
    re = 0; @(posedge clk); #1;

    // ---- 1c. streaming reads, one per cycle ----
    re = 1;
    for (int i = 0; i < N; i++) begin
      raddr = i; @(posedge clk); #1;
      if (rdata !== golden[i]) begin $error("stream: addr %0d read %0d, expected %0d", i, rdata, golden[i]); errors++; end
    end
    re = 0; @(posedge clk); #1;

    // ---- 3. overwrites ----
    write(5, 3'd0); read_check(5, 3'd0, "overwrite-a");
    write(5, 3'd4); read_check(5, 3'd4, "overwrite-b");
    write(127, 3'd2); read_check(127, 3'd2, "top address");

    // ---- 4. same-cycle read + write, same address: read-first ----
    write(20, 3'd1);
    we = 1; waddr = 20; wdata = 3'd3;
    re = 1; raddr = 20;
    @(posedge clk); #1;
    we = 0; re = 0;
    golden[20] = 3'd3;
    if (rdata !== 3'd1) begin $error("collision: expected OLD value 1, got %0d", rdata); errors++; end
    else $display("PASS: same-cycle read/write returns old data (read-first)");
    @(posedge clk); #1;
    read_check(20, 3'd3, "after collision");

    // ---- 5. reset clears rdata only, memory survives ----
    re = 1; raddr = 127; @(posedge clk); #1; re = 0;
    nrst = 0; @(posedge clk); #1;
    if (rdata !== '0 || rvalid !== 0) begin $error("reset: rdata/rvalid not cleared"); errors++; end
    nrst = 1;
    for (int i = 0; i < N; i++) read_check(i, golden[i], "post-reset");
    $display("PASS: memory contents survived reset.");

    if (errors == 0) $display("*** tb_seq_mem PASSED ***");
    else             $display("*** tb_seq_mem FAILED with %0d errors ***", errors);
    $finish;
  end
endmodule
