//------------------------------------------------------------------------------
// Testbench: tb_btn_input
// Owner    : Joshua
// DUT      : rtl/btn_input.sv  (DEBOUNCE_MS = 0)
// Done when: 1000-cycle hold gives exactly one pulse; sub-cycle glitch ignored;
//             two simultaneous presses follow the documented policy
//
// Tests (all self-checking via check()):
//   1. 1000-cycle hold on each light button -> exactly one pulse, on that bit only
//   2. Sub-cycle glitch (2 ns, between clock edges) -> no pulse
//   3. Simultaneous btn[1]+btn[3] -> single pulse on press[1] (lowest index wins)
//   4. Staggered presses (btn[2] then btn[0] a few cycles later) -> both reported
//   5. start_sw rising edge -> one start_press; release + re-assert -> second pulse
//   6. Pulses are 1 cycle wide and latency is 3 clock edges
//   7. nrst mid-hold clears outputs (a button still held after reset re-triggers once;
//      outputs are idle again after release)
//------------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_btn_input;
    logic       clk = 0;
    logic       nrst = 0;
    logic [4:0] btn = '0;
    logic       start_sw = 0;
    logic [4:0] press_o;      // DUT output (named press_o: `press` is the tb_utils task)
    logic       start_o;

    always #5 clk = ~clk;             // 100 MHz

    `include "tb_utils.svh"

    btn_input #(.DEBOUNCE_MS(0)) dut (
        .clk(clk), .nrst(nrst), .btn(btn), .start_sw(start_sw),
        .press(press_o), .start_press(start_o)
    );

    // ---- pulse monitors -------------------------------------------------
    int  press_count [5];             // pulses seen per light button
    int  start_count;                 // pulses seen on start_press
    int  wide_pulses;                 // cycles where a pulse was high 2+ cycles in a row
    logic [4:0] press_prev;
    logic       start_prev;

    always @(posedge clk) begin
        for (int i = 0; i < 5; i++) begin
            if (press_o[i]) press_count[i]++;
            if (press_o[i] && press_prev[i]) wide_pulses++;
        end
        if (start_o) start_count++;
        if (start_o && start_prev) wide_pulses++;
        // onehot0: never more than one press bit at a time
        if ((press_o & (press_o - 5'd1)) != 5'd0) begin
            $error("press not one-hot: %b", press_o);
            errors++;
        end
        press_prev <= press_o;
        start_prev <= start_o;
    end

    task automatic clear_counts();
        for (int i = 0; i < 5; i++) press_count[i] = 0;
        start_count = 0;
        wide_pulses = 0;
    endtask

    // watchdog
    initial begin
        #5_000_000;
        $error("tb_btn_input: timeout");
        $finish;
    end

    initial begin
        $dumpfile("tb_btn_input.vcd");
        $dumpvars(0, tb_btn_input);
        clear_counts();
        press_prev = '0;
        start_prev = 0;

        // ---- reset -------------------------------------------------------
        repeat (4) @(posedge clk);
        #1 nrst = 1;
        repeat (4) @(posedge clk);
        check(press_o == 5'd0 && !start_o, "outputs idle after reset");

        // ---- 1. long hold: exactly one pulse per button ---------------------
        for (int i = 0; i < 5; i++) begin
            clear_counts();
            press(i, 1000);
            repeat (10) @(posedge clk);
            for (int j = 0; j < 5; j++)
                check(press_count[j] == ((j == i) ? 1 : 0),
                      $sformatf("hold btn[%0d]: press_count[%0d]=%0d", i, j, press_count[j]));
            check(wide_pulses == 0, "hold: pulse wider than 1 cycle");
        end

        // ---- 2. sub-cycle glitch ignored -----------------------------------
        clear_counts();
        for (int i = 0; i < 5; i++) glitch(i, 2);
        repeat (10) @(posedge clk);
        for (int j = 0; j < 5; j++)
            check(press_count[j] == 0, $sformatf("glitch on btn[%0d] produced a pulse", j));

        // ---- 3. simultaneous presses: lowest index wins --------------------
        clear_counts();
        @(posedge clk); #1;
        btn[1] = 1; btn[3] = 1;
        repeat (20) @(posedge clk);
        #1 btn = '0;
        repeat (10) @(posedge clk);
        check(press_count[1] == 1, "simultaneous: btn[1] (lowest) should pulse once");
        check(press_count[3] == 0, "simultaneous: btn[3] should be dropped");
        check(press_count[0] + press_count[2] + press_count[4] == 0, "simultaneous: stray pulse");

        // ---- 4. staggered presses both reported ----------------------------
        clear_counts();
        @(posedge clk); #1 btn[2] = 1;
        repeat (5) @(posedge clk);
        #1 btn[0] = 1;
        repeat (10) @(posedge clk);
        #1 btn = '0;
        repeat (10) @(posedge clk);
        check(press_count[2] == 1, "staggered: btn[2] should pulse");
        check(press_count[0] == 1, "staggered: btn[0] should pulse");

        // ---- 5. start_sw rising edge ---------------------------------------
        clear_counts();
        @(posedge clk); #1 start_sw = 1;
        repeat (100) @(posedge clk);
        check(start_count == 1, $sformatf("start hold: start_count=%0d", start_count));
        #1 start_sw = 0;
        repeat (10) @(posedge clk);
        check(start_count == 1, "start release must not pulse");
        #1 start_sw = 1;
        repeat (10) @(posedge clk);
        #1 start_sw = 0;
        repeat (10) @(posedge clk);
        check(start_count == 2, $sformatf("start re-assert: start_count=%0d", start_count));
        check(wide_pulses == 0, "start: pulse wider than 1 cycle");

        // ---- 6. latency: 3 clock edges from pin change to press -------------
        clear_counts();
        @(posedge clk); #1 btn[4] = 1;          // pin changes just after edge E0
        @(posedge clk); #2 check(press_o[4] == 0, "latency: too early (E1)");
        @(posedge clk); #2 check(press_o[4] == 0, "latency: too early (E2)");
        @(posedge clk); #2 check(press_o[4] == 1, "latency: expected pulse after E3");
        @(posedge clk); #2 check(press_o[4] == 0, "latency: pulse must be 1 cycle");
        #1 btn = '0;
        repeat (10) @(posedge clk);

        // ---- 7. reset mid-hold ------------------------------------------------
        clear_counts();
        @(posedge clk); #1 btn[0] = 1;
        @(posedge clk); #1 nrst = 0;             // reset before the pulse emerges
        repeat (5) @(posedge clk);
        #1 nrst = 1;
        repeat (5) @(posedge clk);
        #1 btn = '0;
        repeat (10) @(posedge clk);
        check(press_o == 5'd0, "reset: outputs not idle");

        tb_finish("tb_btn_input");
    end
endmodule
