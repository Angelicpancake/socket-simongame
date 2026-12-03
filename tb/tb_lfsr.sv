// tb_lfsr.sv  -- self-checking testbench for lfsr.sv
// Checks, every cycle, against a reference model in the testbench:
//   1. state and light match the reference model
//   2. full period of 65,535 states with no early repeat of the seed
//   3. never reaches all-zeros (no lock-up); passes through all-ones without sticking
//   4. light is always 0..4
//   5. light distribution is roughly uniform over 10,000 samples
//   6. en = 0 holds the state; nrst = 0 reloads SEED; SEED = 0 is made safe
// Waveform: docs/waveforms/tb_lfsr.vcd (reset, en hold, first 300 steps, mid-run reset)
`timescale 1ns/1ps
module tb_lfsr;
  import simon_pkg::*;

  localparam int          WIDTH  = 16;
  localparam logic [15:0] SEED   = 16'hACE1;
  localparam logic [15:0] TAPS   = 16'hB400;
  localparam int          PERIOD = 65535;
  localparam int          NSAMP  = 10000;

  logic clk = 0, nrst, en;
  light_t      light, light_z;
  logic [15:0] state, state_z;

  always #5 clk = ~clk;   // 100 MHz

  lfsr #(.WIDTH(WIDTH), .SEED(SEED), .TAPS(TAPS)) dut (
    .clk(clk), .nrst(nrst), .en(en), .light(light), .state(state));

  // Second instance with SEED = 0 to prove the lock-up guard
  lfsr #(.WIDTH(WIDTH), .SEED(16'h0000), .TAPS(TAPS)) dut_zero (
    .clk(clk), .nrst(nrst), .en(en), .light(light_z), .state(state_z));

  // ---------------- reference model ----------------
  logic [15:0] ref_state;
  function automatic logic [15:0] ref_next(input logic [15:0] s);
    logic [15:0] n;
    n = s >> 1;
    if (s[0]) n ^= TAPS;
    return n;
  endfunction

  int errors = 0;
  int cycles_checked = 0;
  bit check_en = 0;
  bit saw_all_ones = 0;

  // Per-cycle comparison against the model
  always @(negedge clk) begin
    if (check_en) begin
      cycles_checked++;
      if (state !== ref_state) begin
        $error("t=%0t state %h != model %h", $time, state, ref_state); errors++;
      end
      if (light !== light_t'(ref_state % NUM_LIGHTS)) begin
        $error("t=%0t light %0d != model %0d", $time, light, ref_state % NUM_LIGHTS); errors++;
      end
      if (light > NUM_LIGHTS-1) begin
        $error("t=%0t light out of range: %0d", $time, light); errors++;
      end
      if (state == 16'h0000) begin
        $error("t=%0t LFSR locked up at all-zeros", $time); errors++;
      end
      if (state == 16'hFFFF) saw_all_ones = 1;
    end
  end

  task automatic step_model(); ref_state = ref_next(ref_state); endtask

  int hist [NUM_LIGHTS];
  int period;
  logic [15:0] held;

  initial begin
    $dumpfile("docs/waveforms/tb_lfsr.vcd");
    $dumpvars(0, tb_lfsr);

    // ---- reset ----
    nrst = 0; en = 0;
    @(posedge clk); @(posedge clk); #1;
    if (state !== SEED)  begin $error("reset: state %h != SEED %h", state, SEED); errors++; end
    if (state_z === 16'h0000) begin $error("SEED=0 instance loaded all-zeros"); errors++; end
    ref_state = SEED;
    nrst = 1;

    // ---- en = 0 holds state ----
    held = state;
    repeat (5) @(posedge clk);
    #1 if (state !== held) begin $error("en=0 did not hold state"); errors++; end

    // ---- full period, checked every cycle ----
    check_en = 1;
    en = 1;
    period = 0;
    // Keep the waveform small: dump the first 300 cycles of stepping only.
    fork begin repeat (300) @(posedge clk); $dumpoff; end join_none
    do begin
      @(posedge clk); step_model(); period++;
      #1;
      if (state == SEED && period < PERIOD) begin
        $error("seed repeated early at step %0d", period); errors++;
      end
    end while (state != SEED && period <= PERIOD);
    if (period != PERIOD) begin
      $error("period = %0d, expected %0d", period, PERIOD); errors++;
    end else $display("PASS: full period of %0d states", period);
    if (!saw_all_ones) begin $error("never passed through all-ones"); errors++; end
    else $display("PASS: passed through 16'hFFFF without sticking");

    // ---- distribution over 10,000 samples ----
    foreach (hist[i]) hist[i] = 0;
    for (int i = 0; i < NSAMP; i++) begin
      @(posedge clk); step_model(); #1;
      hist[light]++;
    end
    $display("Distribution over %0d samples:", NSAMP);
    foreach (hist[i]) begin
      $display("  light %0d : %0d (%0.1f%%)", i, hist[i], 100.0*hist[i]/NSAMP);
      // expect 2000 each; allow +/-10%
      if (hist[i] < 1800 || hist[i] > 2200) begin
        $error("light %0d count %0d outside 1800..2200", i, hist[i]); errors++;
      end
    end

    // ---- reset mid-run reloads SEED ----
    check_en = 0;
    $dumpon;   // capture the mid-run reset in the waveform
    nrst = 0; @(posedge clk); #1;
    if (state !== SEED) begin $error("mid-run reset did not reload SEED"); errors++; end
    nrst = 1; en = 0;

    $display("Checked %0d cycles against the reference model.", cycles_checked);
    if (errors == 0) $display("*** tb_lfsr PASSED ***");
    else             $display("*** tb_lfsr FAILED with %0d errors ***", errors);
    $finish;
  end
endmodule
