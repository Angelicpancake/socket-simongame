//------------------------------------------------------------------------------
// File     : tb_utils.svh
// Owner    : Joshua   (FREEZE by Nov 1-7 per schedule)
// Reviewer : Rutam
// Status   : WIP
// Last edit: 2026-12-03
//
// Description:
//   Shared testbench helpers. Every tb includes this file.
//
//   IMPORTANT: `include this file INSIDE the testbench module, after declaring
//   the signals it uses, because the tasks reference them by name:
//       logic       clk;     // free-running testbench clock (rising edge used)
//       logic [4:0] btn;     // only needed if press()/glitch() is called
//   Testbenches that do not drive buttons may skip `btn`; define it as a dummy
//   (logic [4:0] btn = '0;) or just not call press()/glitch() - but the
//   declaration must still exist because the file is compiled as written.
//
// Provided (signatures are FROZEN - do not change):
//   int errors                    running error count
//   task press(idx, hold_cycles)  drive btn[idx] high for hold_cycles rising
//                                 edges of clk, then low. Changes happen just
//                                 after an edge (#1) so the DUT samples clean.
//   task glitch(idx, width_ns)    drive btn[idx] high for width_ns, between clock
//                                 edges (starts at a clock midpoint), then low.
//   task check(cond, msg)         if !cond: $error + errors++
//   task tb_finish(name)          print "<name>: PASS" or "<name>: FAIL (n errors)"
//                                 and $finish
//
// Done when : press() drives a clean pulse of N cycles on a given button index
//------------------------------------------------------------------------------

`ifndef TB_UTILS_SVH
`define TB_UTILS_SVH

int errors = 0;

// Drive btn[idx] high for hold_cycles clock cycles, then low.
// Starts and ends 1 time unit after a rising edge to avoid sampling races.
task automatic press(input int idx, input int hold_cycles);
    @(posedge clk); #1;
    btn[idx] = 1'b1;
    repeat (hold_cycles) @(posedge clk);
    #1;
    btn[idx] = 1'b0;
endtask

// Pulse btn[idx] for width_ns nanoseconds entirely inside one clock period
// (it never straddles a rising edge if width_ns is less than the half period).
task automatic glitch(input int idx, input int width_ns);
    @(negedge clk);
    btn[idx] = 1'b1;
    #(width_ns);
    btn[idx] = 1'b0;
endtask

// Self-check helper.
task automatic check(input bit cond, input string msg);
    if (!cond) begin
        $error("CHECK FAILED @%0t: %s", $time, msg);
        errors++;
    end
endtask

// Print the verdict and end the simulation.
task automatic tb_finish(input string name);
    if (errors == 0) $display("%s: PASS", name);
    else             $display("%s: FAIL (%0d errors)", name, errors);
    $finish;
endtask

`endif
