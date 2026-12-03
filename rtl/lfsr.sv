// lfsr.sv  (Owner: Aaryan, Random/Memory)
//
// 16-bit Galois LFSR, polynomial x^16 + x^14 + x^13 + x^11 + 1 (taps 16,14,13,11),
// maximal length: 2^16 - 1 = 65,535 states.
//
// Right-shifting Galois form:
//   next = (state >> 1) ^ (state[0] ? TAPS : 0),  TAPS = 16'hB400
//
// - On reset (nrst = 0, synchronous, active-low) the state loads SEED.
// - The state steps on every clock where en is high (tie en to 1 to free-run).
// - light is a registered light index 0..NUM_LIGHTS-1, always equal to
//   state % NUM_LIGHTS for the current state.
//
// Lock-up: with XOR feedback the only stuck state is all-zeros, which is
// unreachable from any nonzero state. SEED is forced nonzero below
// (SEED = 0 is replaced by 1), so the LFSR can never lock up. All-ones is an
// ordinary state in the cycle here (it is only a lock-up state for XNOR LFSRs),
// and tb_lfsr checks that the LFSR passes through it without sticking.

module lfsr
  import simon_pkg::*;
#(
  // initialize constants as parameters
  parameter int              WIDTH = 16,
  parameter logic [WIDTH-1:0] SEED = 16'hACE1,
  parameter logic [WIDTH-1:0] TAPS = 16'hB400   // taps 16,14,13,11
) (
  // initialize input/output signals 
  input  logic             clk,
  input  logic             nrst,    // synchronous, active-low (reset when 0)
  input  logic             en,      // step when high
  output light_t           light,   // registered, 0..NUM_LIGHTS-1
  output logic [WIDTH-1:0] state    // raw LFSR state (for debug / testbench)
);

  // never allow an all-zeros seed
  localparam logic [WIDTH-1:0] SAFE_SEED = (SEED == '0) ? {{(WIDTH-1){1'b0}}, 1'b1} : SEED;

  logic [WIDTH-1:0] next_state; // declares a WIDTH bit signal (defaults to 16)

  always_comb begin
    // combinational logic which bitwise shifts to the next state and XOR's it w/ list of bits to be flipped
    next_state = state >> 1;
    if (state[0]) next_state = next_state ^ TAPS;
  end

  always_ff @(posedge clk) begin
    // flip flop which goes back to starting value if reset is triggered
    if (!nrst) begin
      state <= SAFE_SEED;
      light <= light_t'(SAFE_SEED % NUM_LIGHTS);

    // or jumps to next state worked out above and sets the light to match the new value
    end else if (en) begin
      state <= next_state;
      light <= light_t'(next_state % NUM_LIGHTS);
    end
    // keeps old values if en = 0 and nrst = 1
  end

endmodule
