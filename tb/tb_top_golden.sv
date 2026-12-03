//------------------------------------------------------------------------------
// Testbench: tb_top_golden (golden test / demo)
// Owner    : Rutam
// DUT      : rtl/top.sv (every module, real btn_input / timer / display)
// Done when: plays N rounds correctly, then presses wrong on purpose and game ends
//
// Drives top only through its Basys 3 pins, like a player at the board:
// flips sw[15] (reset), sw[0] (start) and sw[1] (high score), watches
// led[4:0] to learn the sequence, presses it back with press() from
// tb_utils.svh, and reads the score off the multiplexed 7-segment display.
//
// Checks:
//   - after reset: LEDs off, display shows "0" (leading digits dark)
//   - N_ROUNDS correct rounds: round k shows k lights, earlier lights
//     unchanged, display shows k after the round
//   - wrong press in round N_ROUNDS+1: all LEDs on (game over), stays over,
//     score stays N_ROUNDS
//   - sw[1] shows the high score; restart (sw[0] off/on) clears the score
//     but keeps the high score; sw[15] reset clears the high score
//   - every display scan has at most one anode low, dp off, led[15:5] off
// Waveform: build/top_golden.vcd (make waves MOD=top_golden)
//------------------------------------------------------------------------------

module tb_top_golden;
    import simon_pkg::*;

    // Short timings for simulation
    localparam int ON       = 8;
    localparam int GAP      = 4;
    localparam int PAU      = 60;    // long enough to read the display between rounds
    localparam int TO       = 300;
    localparam int MUXB     = 2;     // 4 cycles per digit
    localparam int HOLD     = 6;     // cycles a button is held
    localparam int N_ROUNDS = 5;

    logic       clk = 0;
    logic [4:0] btn = '0;            // btn[i] = light i, driven by press()
    always #5 clk = ~clk;

    `include "tb_utils.svh"

    logic [15:0] sw = 16'h8000;      // reset switch up at power-on
    logic [15:0] led;
    logic [6:0]  seg;
    logic        dp;
    logic [3:0]  an;

    top #(
        .DEBOUNCE_MS(0), .ON_CYC(ON), .GAP_CYC(GAP), .PAUSE_CYC(PAU),
        .TIMEOUT_CYC(TO), .MUX_BITS(MUXB)
    ) dut (
        .clk,
        .btnC(btn[4]), .btnU(btn[3]), .btnL(btn[2]), .btnR(btn[1]), .btnD(btn[0]),
        .sw, .led, .seg, .dp, .an
    );

    initial begin
        $dumpfile("top_golden.vcd");
        $dumpvars(0, tb_top_golden);
    end

    initial begin
        #20_000_000;
        $fatal(1, "tb_top_golden: global timeout");
    end

    // Count set bits. (Icarus 13's $countones gives wrong results on DUT output nets.)
    function automatic int ones(input logic [31:0] v);
        int c = 0;
        for (int i = 0; i < 32; i++) c += v[i];
        return c;
    endfunction

    // Pins that must always hold, once out of reset
    always @(negedge clk) if (!sw[15]) begin
        check(dp === 1'b1, "dp should be off");
        check(led[15:5] === '0, "unused LEDs should be off");
        check(ones(32'(~an & 4'hF)) <= 1, $sformatf("more than one digit on: an=%b", an));
    end

    // --- Helpers ---
    light_t shown [SEQ_DEPTH];
    light_t prev  [SEQ_DEPTH];

    task automatic cycles(input int n);
        repeat (n) @(posedge clk);
        #1;
    endtask

    // Active-low segments {g..a} to a digit; -1 = dark, -2 = garbage
    function automatic int seg2dig(input logic [6:0] s);
        case (~s)
            7'h3F: return 0;  7'h06: return 1;  7'h5B: return 2;  7'h4F: return 3;
            7'h66: return 4;  7'h6D: return 5;  7'h7D: return 6;  7'h07: return 7;
            7'h7F: return 8;  7'h6F: return 9;  7'h00: return -1;
            default: return -2;
        endcase
    endfunction

    // Watch one full display scan and return the number shown.
    task automatic read_display(output int value);
        int d [3] = '{-3, -3, -3};    // -3 = digit never selected
        repeat (4 * (1 << MUXB) + 2) begin
            @(posedge clk); #1;
            case (an)
                4'b1110: d[0] = seg2dig(seg);
                4'b1101: d[1] = seg2dig(seg);
                4'b1011: d[2] = seg2dig(seg);
                default: ;
            endcase
        end
        check(d[0] >= 0, $sformatf("ones digit not a number (%0d)", d[0]));
        check(d[1] >= -1 && d[2] >= -1, "tens/hundreds digit garbage or never scanned");
        check(!(d[2] == -1 && d[1] == 0) && !(d[2] >= 0 && d[2] == 0), "leading zero not dark");
        value = (d[2] > 0 ? d[2] : 0) * 100 + (d[1] > 0 ? d[1] : 0) * 10 + d[0];
    endtask

    task automatic expect_display(input int want, input string what);
        int got;
        read_display(got);
        check(got == want, $sformatf("%s: display shows %0d, expected %0d", what, got, want));
    endtask

    // Record round k's show from led[4:0]; return once it is the player's turn.
    task automatic watch_show(input int k);
        int seen = 0, guard = 0;
        logic [4:0] last = '0;
        while (seen < k || led[4:0] != '0) begin
            @(posedge clk); #1;
            if (led[4:0] == 5'b11111) $fatal(1, "game over during round %0d show", k);
            if (led[4:0] != '0 && last == '0) begin
                check(ones(32'(led[4:0])) == 1, "show: more than one LED on");
                for (int i = 0; i < NUM_LIGHTS; i++) if (led[i]) shown[seen] = light_t'(i);
                seen++;
            end
            last = led[4:0];
            if (++guard > 100_000) $fatal(1, "round %0d show never finished", k);
        end
        // the show is over: no further light may appear
        repeat (GAP + 10) begin
            @(posedge clk); #1;
            check(led[4:0] == '0, $sformatf("round %0d showed more than %0d lights", k, k));
        end
        for (int i = 0; i < k - 1; i++)
            check(shown[i] == prev[i], $sformatf("round %0d step %0d changed", k, i));
        for (int i = 0; i < k; i++) prev[i] = shown[i];
    endtask

    task automatic press_light(input light_t l);
        press(int'(l), HOLD);
        cycles(4);                       // release time between presses
    endtask

    // --- Golden test ---
    initial begin
        int hi;
        light_t wrong;

        // Reset with sw[15], then release it
        cycles(10);
        sw[15] = 0;
        cycles(10);
        check(led[4:0] == '0, "LEDs not off after reset");
        expect_display(0, "after reset");

        // Start: sw[0] up
        sw[0] = 1;

        // Play N_ROUNDS rounds correctly
        for (int k = 1; k <= N_ROUNDS; k++) begin
            watch_show(k);
            for (int i = 0; i < k; i++) press_light(shown[i]);
            cycles(4);
            check(led[4:0] != 5'b11111, $sformatf("game over after correct round %0d", k));
            expect_display(k, $sformatf("after round %0d", k));
        end

        // Fail on purpose in the next round: first step right, second wrong
        watch_show(N_ROUNDS + 1);
        press_light(shown[0]);
        wrong = light_t'((shown[1] + 2) % NUM_LIGHTS);
        press_light(wrong);
        cycles(2);
        check(led[4:0] == 5'b11111, "wrong press did not end the game (LEDs not all on)");
        expect_display(N_ROUNDS, "after game over");
        cycles(TO * 2);
        check(led[4:0] == 5'b11111, "left game over without a start");

        // High score with sw[1]
        sw[1] = 1;
        cycles(2);
        expect_display(N_ROUNDS, "high score");
        sw[1] = 0;

        // Restart: sw[0] down then up. Score clears, high score is kept.
        sw[0] = 0;
        cycles(5);
        sw[0] = 1;
        cycles(8);
        check(led[4:0] != 5'b11111, "restart did not leave game over");
        expect_display(0, "after restart");
        sw[1] = 1;
        cycles(2);
        expect_display(N_ROUNDS, "high score after restart");
        sw[1] = 0;

        // Reset clears the high score
        sw[15] = 1;
        cycles(5);
        sw[15] = 0;
        sw[1]  = 1;
        cycles(5);
        expect_display(0, "high score after reset");
        check(led[4:0] == '0, "LEDs not off after reset");

        tb_finish("tb_top_golden");
    end
endmodule
