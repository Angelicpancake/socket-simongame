//------------------------------------------------------------------------------
// Testbench: tb_top_golden (golden test / demo)
// Owner    : Rutam
// DUT      : rtl/top.sv
// Done when: plays N rounds correctly, then presses wrong on purpose and game ends
//------------------------------------------------------------------------------

module tb_top_golden;
    logic       clk = 0;
    logic [4:0] btn = '0;   // drives top's buttons through press()
    always #5 clk = ~clk;

    `include "tb_utils.svh"

    // TODO(Rutam): instantiate top, play N rounds using press(), then fail on purpose
endmodule
