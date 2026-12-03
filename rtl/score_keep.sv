//------------------------------------------------------------------------------
// Module   : score_keep
// Owner    : Rutam
// Reviewer : Noah
// Status   : WIP   [WIP | TB passing | Integrated]
// Last edit: 2026-12-03
//
// Description:
//   Tracks the current score / round count.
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

module score_keep (
    input logic clk,
    input logic nrst
    // TODO(Rutam): add ports per docs/interface_contract.md
);
    import simon_pkg::*;

    // --- Counter (Rutam) ---

    // --- Saturation (Rutam) ---

    // TODO(Rutam): implement

endmodule
