//------------------------------------------------------------------------------
// Testbench: tb_simon_fsm
// Owner    : Rutam
// DUT      : rtl/simon_fsm.sv, with the real lfsr, seq_mem and timer
// Done when: correct sequence advances round; wrong press ends game; timeout handled; all states reachable
//
// The testbench plays the game the way a person would: it watches `lights`
// during the show, then presses the same lights back. score_keep is modelled
// here (saturating counter) until rtl/score_keep.sv exists.
//
// Checks:
//   T1  reset -> idle, lights off
//   T2  presses in IDLE are ignored
//   T3  5 correct rounds: show grows by one, old steps unchanged, matches
//       what was written to seq_mem, score +1 per round; presses and
//       start_press during a round are ignored
//   T4  wrong button ends the game, score kept, all lights on
//   T5  restart from game over clears score; timeout ends the game after
//       exactly TIMEOUT_CYC (+1 cycle to leave IN_WAIT)
//   T6  two buttons at once count as wrong
//   T7  full game to MAX_ROUNDS -> win
//   T8  new game clears win; reset mid-game returns to IDLE
//   T9  all 16 states visited
//------------------------------------------------------------------------------

module tb_simon_fsm;
    import simon_pkg::*;

    // Short timings for simulation
    localparam int ON  = 4;
    localparam int GAP = 3;
    localparam int PAU = 6;
    localparam int TO  = 40;

    logic clk = 0, nrst = 0;
    always #5 clk = ~clk;

    logic [4:0] btn = '0;   // required by tb_utils.svh (unused here)

    `include "tb_utils.svh"

    // --- DUT and real neighbours ---
    logic                  start_press = 0;
    logic [NUM_LIGHTS-1:0] btn_press   = '0;
    light_t                rnd_light, seq_wdata, seq_rdata;
    logic [15:0]           lfsr_state;
    logic                  tmr_start, tmr_expire, seq_we, rvalid;
    logic [31:0]           tmr_cycles;
    logic [SEQ_AW-1:0]     seq_waddr, seq_raddr;
    logic                  score_clr, score_inc, listening, game_over, win;
    logic [NUM_LIGHTS-1:0] lights;

    simon_fsm #(.ON_CYC(ON), .GAP_CYC(GAP), .PAUSE_CYC(PAU), .TIMEOUT_CYC(TO)) dut (
        .clk, .nrst, .start_press, .press(btn_press), .rnd_light,
        .tmr_start, .tmr_cycles, .tmr_expire,
        .seq_we, .seq_waddr, .seq_wdata, .seq_raddr, .seq_rdata,
        .score_clr, .score_inc, .lights, .listening, .game_over, .win
    );

    lfsr    rng (.clk, .nrst, .en(1'b1), .light(rnd_light), .state(lfsr_state));
    seq_mem mem (.clk, .nrst, .we(seq_we), .waddr(seq_waddr), .wdata(seq_wdata),
                 .re(1'b1), .raddr(seq_raddr), .rdata(seq_rdata), .rvalid(rvalid));
    timer   tmr (.clk, .nrst, .start(tmr_start), .cycles(tmr_cycles),
                 .busy(), .expire(tmr_expire));

    // --- Models / monitors ---
    int score = 0, clr_count = 0;
    always @(posedge clk) begin
        if (!nrst)          score <= 0;
        else if (score_clr) score <= 0;
        else if (score_inc && score < MAX_SCORE) score <= score + 1;
        if (nrst && score_clr) clr_count <= clr_count + 1;
    end

    light_t written [SEQ_DEPTH];
    always @(posedge clk) if (seq_we) written[seq_waddr] <= seq_wdata;

    logic [15:0] visited = '0;
    always @(posedge clk) if (nrst) visited[dut.state] <= 1'b1;

    initial begin
        $dumpfile("simon_fsm.vcd");
        $dumpvars(0, tb_simon_fsm);
    end

    initial begin
        #50_000_000;
        $fatal(1, "tb_simon_fsm: global timeout");
    end

    // --- Helpers ---
    // Count set bits. (Icarus 13's $countones gives wrong results on DUT output nets.)
    function automatic int ones(input logic [31:0] v);
        int c = 0;
        for (int i = 0; i < 32; i++) c += v[i];
        return c;
    endfunction

    light_t shown [SEQ_DEPTH];      // lights seen in the latest show
    light_t prev  [SEQ_DEPTH];      // lights seen in the previous round

    task automatic tick();
        @(posedge clk); #1;
    endtask

    task automatic do_start();
        start_press = 1; tick(); start_press = 0;
    endtask

    task automatic pulse_press(input logic [NUM_LIGHTS-1:0] p);
        btn_press = p; tick(); btn_press = '0;
    endtask

    function automatic logic [NUM_LIGHTS-1:0] onehot(input light_t l);
        return NUM_LIGHTS'(1) << l;
    endfunction

    function automatic light_t idx_of(input logic [NUM_LIGHTS-1:0] v);
        for (int i = 0; i < NUM_LIGHTS; i++) if (v[i]) return light_t'(i);
        return '0;
    endfunction

    task automatic wait_listening();
        int guard = 0;
        while (!listening) begin
            tick();
            if (++guard > 10_000) $fatal(1, "stuck waiting for listening");
        end
    endtask

    // Record the show until the FSM starts listening; expect n lights.
    task automatic watch_show(input int n);
        int seen = 0, guard = 0;
        logic [NUM_LIGHTS-1:0] last = '0;
        while (!listening) begin
            tick();
            if (lights != '0 && last == '0) begin
                check(ones(32'(lights)) == 1, "show: lights not one-hot");
                if (seen < SEQ_DEPTH) shown[seen] = idx_of(lights);
                seen++;
            end
            last = lights;
            if (game_over)          $fatal(1, "game over during show (round %0d)", n);
            if (++guard > 100_000)  $fatal(1, "show never finished (round %0d)", n);
        end
        check(seen == n, $sformatf("round %0d: showed %0d lights", n, seen));
        for (int i = 0; i < n; i++)
            check(shown[i] == written[i], $sformatf("round %0d step %0d: shown != seq_mem", n, i));
        for (int i = 0; i < n - 1; i++)
            check(shown[i] == prev[i], $sformatf("round %0d step %0d changed from last round", n, i));
        for (int i = 0; i < n; i++) prev[i] = shown[i];
    endtask

    // Watch round k and press it back correctly.
    task automatic play_round(input int k);
        watch_show(k);
        for (int i = 0; i < k; i++) begin
            wait_listening();
            pulse_press(onehot(shown[i]));
        end
        tick(); tick();   // IN_OK -> ROUND_DONE -> score updated
        check(score == k, $sformatf("after round %0d score = %0d", k, score));
    endtask

    // --- Tests ---
    initial begin
        int n;
        light_t wrong;

        repeat (5) tick();
        nrst = 1;
        tick();

        // T1: idle after reset
        check(lights == '0 && !listening && !game_over && !win, "T1: not idle after reset");

        // T2: presses in IDLE ignored
        pulse_press(5'b00001);
        pulse_press(5'b10000);
        repeat (5) tick();
        check(clr_count == 0 && lights == '0 && !listening && !game_over, "T2: IDLE reacted to a press");

        // T3: five correct rounds
        do_start();
        for (int k = 1; k <= 5; k++) begin
            if (k == 2) begin
                // during the pause before round 2's show: must be ignored
                pulse_press('1);
                do_start();
            end
            play_round(k);
            check(!game_over, $sformatf("T3: game over after correct round %0d", k));
        end
        check(clr_count == 1, "T3: start_press during a game restarted it");

        // T4: wrong press in round 6 (first step right, second wrong)
        watch_show(6);
        wait_listening();
        pulse_press(onehot(shown[0]));
        wait_listening();
        wrong = light_t'((shown[1] + 1) % NUM_LIGHTS);
        pulse_press(onehot(wrong));
        tick();
        check(game_over && !win, "T4: wrong press did not end the game");
        check(lights == '1, "T4: lights not all on at game over");
        check(score == 5, "T4: score changed on a wrong press");
        repeat (10) tick();
        check(game_over, "T4: left GAME_OVER without start");

        // T5: restart clears score; timeout in round 3
        do_start();
        tick();
        check(score == 0 && clr_count == 2 && !game_over, "T5: restart did not clear");
        play_round(1);
        play_round(2);
        watch_show(3);
        n = 0;
        while (!game_over) begin
            tick();
            if (++n > 10 * TO) $fatal(1, "T5: timeout never fired");
        end
        check(n == TO + 1, $sformatf("T5: timeout after %0d cycles, expected %0d", n, TO + 1));
        check(score == 2, "T5: score changed on timeout");

        // T6: two buttons at once
        do_start();
        watch_show(1);
        wait_listening();
        pulse_press(onehot(shown[0]) | onehot(light_t'((shown[0] + 1) % NUM_LIGHTS)));
        tick();
        check(game_over && score == 0, "T6: two buttons accepted");

        // T7: full game -> win
        do_start();
        for (int k = 1; k <= MAX_SCORE; k++) play_round(k);
        tick();
        check(game_over && win, "T7: no win after MAX_ROUNDS");
        check(score == MAX_SCORE, $sformatf("T7: final score %0d", score));
        check(lights == '1, "T7: lights not all on after win");

        // T8: new game clears win; reset mid-game returns to idle
        do_start();
        repeat (3) tick();
        check(!win && !game_over, "T8: win not cleared by new game");
        watch_show(1);
        nrst = 0; tick(); nrst = 1; tick();
        check(!listening && !game_over && lights == '0 && score == 0, "T8: reset mid-game");
        repeat (PAU + 10) tick();
        check(lights == '0, "T8: game resumed after reset");

        // T9: coverage
        tick();
        check(visited == 16'hFFFF, $sformatf("T9: states not visited: %b", ~visited));

        tb_finish("tb_simon_fsm");
    end
endmodule
