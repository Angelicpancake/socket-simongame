//------------------------------------------------------------------------------
// Testbench: tb_timer
// Owner    : Joshua
// DUT      : rtl/timer.sv
// Done when: expires after exactly N cycles; restart mid-count works; no off-by-one
//
// Convention under test (see rtl/timer.sv): if `start` is high at edge E0,
// `expire` is first visible after edge E0+N, lasts 1 cycle, and `busy` is high
// from after E0 until expire rises.
//
// Tests (all self-checking via check()):
//   1. N in {1,2,3,5,100}: expire after exactly N edges, 1 cycle wide, busy window
//   2. cycles = 0 behaves like 1
//   3. Restart mid-count: only one expire, N edges after the SECOND start
//   4. Restart on the final cycle: old count cancelled, no early expire
//   5. Back-to-back runs after expire
//   6. nrst mid-count cancels with no expire
//   7. Idle timer stays quiet (no expire without a start)
//------------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_timer;
    logic        clk = 0;
    logic        nrst = 0;
    logic        start = 0;
    logic [31:0] cycles = 0;
    logic        busy, expire;

    // tb_utils.svh expects a button vector even if unused here.
    logic [4:0]  btn = '0;

    always #5 clk = ~clk;             // 100 MHz

    `include "tb_utils.svh"

    timer dut (.clk(clk), .nrst(nrst), .start(start), .cycles(cycles),
               .busy(busy), .expire(expire));

    int edge_cnt;                     // clock edges since start was sampled
    int expire_cnt;                   // total expire pulses seen
    int expire_at;                    // edge_cnt value when the last expire was seen

    always @(posedge clk) begin
        if (expire) begin
            expire_cnt++;
            expire_at = edge_cnt;
        end
    end

    // Issue a 1-cycle start with N cycles. Sets edge_cnt = 0 at the start edge E0.
    task automatic do_start(input int n);
        @(posedge clk); #1;
        start = 1; cycles = n;
        @(posedge clk);               // E0: DUT samples start
        edge_cnt = 0;
        #1 start = 0;
    endtask

    // Wait for `n` further edges, sampling outputs 1 ns after each.
    task automatic tick(input int n);
        repeat (n) begin
            @(posedge clk); edge_cnt++; #1;
        end
    endtask

    // Full run check for a given N: expire first visible after edge E0+N.
    task automatic run_and_check(input int n);
        int base_cnt;
        base_cnt = expire_cnt;
        do_start(n);
        check(busy === 1'b1 || n == 0, $sformatf("N=%0d: busy not set after start", n));
        // Edges E0+1 .. E0+N-1: no expire
        for (int k = 1; k < n; k++) begin
            tick(1);
            check(expire === 1'b0, $sformatf("N=%0d: early expire at edge %0d", n, k));
            check(busy === 1'b1,   $sformatf("N=%0d: busy dropped early at edge %0d", n, k));
        end
        tick(1);                      // edge E0+N
        check(expire === 1'b1, $sformatf("N=%0d: no expire after edge E0+N", n));
        check(busy === 1'b0,   $sformatf("N=%0d: busy still high at expire", n));
        tick(1);                      // edge E0+N+1: pulse must be gone
        check(expire === 1'b0, $sformatf("N=%0d: expire wider than 1 cycle", n));
        check(expire_cnt == base_cnt + 1, $sformatf("N=%0d: expected 1 pulse, saw %0d", n, expire_cnt - base_cnt));
    endtask

    // watchdog
    initial begin
        #5_000_000;
        $error("tb_timer: timeout");
        $finish;
    end

    initial begin
        $dumpfile("tb_timer.vcd");
        $dumpvars(0, tb_timer);
        edge_cnt = 0; expire_cnt = 0; expire_at = -1;

        // ---- reset -------------------------------------------------------
        repeat (4) @(posedge clk);
        #1 nrst = 1;
        repeat (4) @(posedge clk);
        #1;
        check(expire === 1'b0 && busy === 1'b0, "idle after reset");

        // ---- 7. idle stays quiet -------------------------------------------
        repeat (20) @(posedge clk);
        check(expire_cnt == 0, "expire without start");

        // ---- 1. exact N ----------------------------------------------------
        run_and_check(1);
        run_and_check(2);
        run_and_check(3);
        run_and_check(5);
        run_and_check(100);

        // ---- 2. cycles = 0 acts like 1 ---------------------------------------
        begin
            int base_cnt;
            base_cnt = expire_cnt;
            do_start(0);
            tick(1);
            check(expire === 1'b1, "N=0: expected expire after one edge");
            tick(1);
            check(expire === 1'b0, "N=0: expire wider than 1 cycle");
            check(expire_cnt == base_cnt + 1, "N=0: expected exactly 1 pulse");
        end

        // ---- 3. restart mid-count ---------------------------------------------
        begin
            int base_cnt;
            base_cnt = expire_cnt;
            do_start(10);
            tick(4);                              // 4 edges into the first count
            check(expire === 1'b0, "restart: expire during first count");
            do_start(10);                         // restart; edge_cnt reset to 0 at new E0
            // Old count would have finished at old E0+10; ensure nothing base_cnt new E0+10
            tick(9);
            check(expire === 1'b0 && expire_cnt == base_cnt, "restart: expire before new N elapsed");
            tick(1);
            check(expire === 1'b1, "restart: no expire N edges after second start");
            tick(1);
            check(expire_cnt == base_cnt + 1, "restart: expected exactly one expire");
        end

        // ---- 4. restart on the final cycle ---------------------------------------
        begin
            int base_cnt;
            base_cnt = expire_cnt;
            do_start(5);
            tick(3);                              // edge E0+3 (state: 2 edges left)
            do_start(5);                          // new start lands on edge E0+5 region
            tick(4);
            check(expire === 1'b0 && expire_cnt == base_cnt, "late restart: spurious early expire");
            tick(1);
            check(expire === 1'b1, "late restart: expected expire after new N");
            tick(2);
            check(expire_cnt == base_cnt + 1, "late restart: expected exactly one pulse");
        end

        // ---- 5. back-to-back runs --------------------------------------------------
        run_and_check(4);
        run_and_check(4);

        // ---- 6. nrst mid-count ---------------------------------------------------------
        begin
            int base_cnt;
            base_cnt = expire_cnt;
            do_start(10);
            tick(3);
            @(posedge clk); #1 nrst = 0;
            @(posedge clk); #1 nrst = 1;
            check(busy === 1'b0 && expire === 1'b0, "nrst: timer not idle");
            repeat (20) @(posedge clk);
            check(expire_cnt == base_cnt, "nrst: cancelled count still expired");
        end

        tb_finish("tb_timer");
    end
endmodule
