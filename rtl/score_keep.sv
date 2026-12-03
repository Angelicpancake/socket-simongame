//------------------------------------------------------------------------------
// Module   : score_keep
// Owner    : Rutam
// Reviewer : Noah
// Status   : TB passing   [WIP | TB passing | Integrated]
// Last edit: 2026-12-03
//
// Description:
//   Tracks the current score: rounds completed in this game.
//
// Interface (see docs/interface_contract.md):
//   clk          in   1   system clock
//   nrst         in   1   reset, active low, synchronous
//   clr          in   1   1-cycle pulse from simon_fsm: new game, score -> 0
//   inc          in   1   1-cycle pulse from simon_fsm: round completed
//   score        out  8   rounds completed (SCORE_W bits), registered
//
// Parameters:
//   MAX_SCORE from simon_pkg (99)
//
// Behavior notes:
//   Saturates at MAX_SCORE. clr wins over inc in the same cycle.
//
// Testbench : tb/tb_score_keep.sv
// Done when : increments once per successful round; clears on new game; max behavior as documented
//------------------------------------------------------------------------------

module score_keep
    import simon_pkg::*;
#(
    parameter int MAX = simon_pkg::MAX_SCORE
) (
    input  logic               clk,
    input  logic               nrst,    // synchronous, active low
    input  logic               clr,     // 1-cycle pulse: new game
    input  logic               inc,     // 1-cycle pulse: round completed
    output logic [SCORE_W-1:0] score
);

    // --- Counter with saturation (Rutam) ---
    // clr has priority over inc; inc at MAX leaves the score at MAX.
    always_ff @(posedge clk) begin
        if (!nrst || clr)
            score <= '0;
        else if (inc && score != SCORE_W'(MAX))
            score <= score + 1'b1;
    end

endmodule
