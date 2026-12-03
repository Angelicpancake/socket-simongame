//------------------------------------------------------------------------------
// Testbench: tb_score_keep
// Owner    : Rutam
// DUT      : rtl/score_keep.sv
// Done when: increments once per successful round; clears on new game; max behavior as documented
//
// Checks against a reference model every cycle, plus directed cases:
//   reset clears; one inc pulse = +1; idle cycles hold; clr clears;
//   clr wins over inc; saturates at MAX_SCORE (99) and stays there;
//   clr from MAX; random clr/inc/reset traffic.
//------------------------------------------------------------------------------

module tb_score_keep;
    import simon_pkg::*;

    logic clk = 0, nrst = 0;
    always #5 clk = ~clk;
    logic [4:0] btn = '0;   // required by tb_utils.svh

    `include "tb_utils.svh"

    logic               clr = 0, inc = 0;
    logic [SCORE_W-1:0] score;

    score_keep dut (.clk, .nrst, .clr, .inc, .score);

    // Reference model, compared every cycle
    int model = 0;
    always @(posedge clk) begin
        if (!nrst || clr)                 model <= 0;
        else if (inc && model < MAX_SCORE) model <= model + 1;
    end
    always @(negedge clk) if (nrst) check(score == model, $sformatf("score %0d, model %0d", score, model));

    task automatic tick(); @(posedge clk); #1; endtask
    task automatic pulse_inc(); inc = 1; tick(); inc = 0; endtask
    task automatic pulse_clr(); clr = 1; tick(); clr = 0; endtask

    initial begin
        $dumpfile("score_keep.vcd");
        $dumpvars(0, tb_score_keep);

        repeat (3) tick();
        nrst = 1; tick();
        check(score == 0, "reset: score not 0");

        // one pulse = +1, idle cycles hold
        pulse_inc();
        check(score == 1, "inc: expected 1");
        repeat (10) tick();
        check(score == 1, "idle: score changed");
        repeat (4) pulse_inc();
        check(score == 5, "inc x5: expected 5");

        // clr clears; clr wins over inc
        pulse_clr();
        check(score == 0, "clr: expected 0");
        repeat (3) pulse_inc();
        clr = 1; inc = 1; tick(); clr = 0; inc = 0;
        check(score == 0, "clr+inc: clr must win");

        // inc held high for several cycles counts every cycle (pulses are the FSM's job)
        inc = 1; repeat (3) tick(); inc = 0;
        check(score == 3, "inc held 3 cycles: expected 3");

        // saturate at MAX_SCORE
        pulse_clr();
        repeat (MAX_SCORE) pulse_inc();
        check(score == MAX_SCORE, "expected MAX_SCORE");
        repeat (5) pulse_inc();
        check(score == MAX_SCORE, "did not saturate at MAX_SCORE");
        pulse_clr();
        check(score == 0, "clr from MAX");

        // reset mid-count
        repeat (7) pulse_inc();
        nrst = 0; tick(); nrst = 1;
        check(score == 0, "reset mid-count");

        // random traffic against the model
        repeat (5000) begin
            clr  = ($urandom_range(0, 19) == 0);
            inc  = ($urandom_range(0, 1) == 0);
            nrst = ($urandom_range(0, 499) != 0);
            tick();
        end
        clr = 0; inc = 0; nrst = 1;
        tick();

        tb_finish("tb_score_keep");
    end
endmodule
