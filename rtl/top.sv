//------------------------------------------------------------------------------
// Module   : top
// Owner    : Rutam
// Reviewer : <decide: not Rutam>
// Status   : TB passing   [WIP | TB passing | Integrated]
// Last edit: 2026-12-03
//
// Description:
//   Basys 3 top level: wires btn_input, timer, lfsr, seq_mem, score_keep,
//   score_display (bin2bcd + ssdec), the digit mux and simon_fsm together.
//
// Interface (see docs/interface_contract.md, "Basys 3 board I/O"):
//   clk            in   1   100 MHz (W5)
//   btnC/U/L/R/D   in   1   active high; {btnC,btnU,btnL,btnR,btnD} = lights 4:0
//   sw[15:0]       in  16   sw[0] = start, sw[1] = show high score, sw[15] = reset (up = reset)
//   led[15:0]      out 16   led[4:0] = lights 4:0, rest 0
//   seg[6:0]       out  7   active low cathodes {CG..CA}
//   dp             out  1   active low, held off
//   an[3:0]        out  4   active low anodes, an[0] = rightmost digit
//
// Parameters:
//   DEBOUNCE_MS  button debounce time (10 on the board, 0 in simulation)
//   ON_CYC, GAP_CYC, PAUSE_CYC, TIMEOUT_CYC  passed to simon_fsm (defaults from CLK_HZ)
//   MUX_BITS     digit refresh: each digit is lit for 2^MUX_BITS cycles
//                (17 -> 1.3 ms per digit, 5.2 ms per full scan at 100 MHz)
//
// Behavior notes:
//   Internal reset nrst is synchronous active low: nrst = ~sw[15] after a
//   2-flop synchronizer; every module takes nrst.
//   Display: score (or high score with sw[1]) on the right digits, leading
//   zeros dark, leftmost digit always off. Pin mapping: constraints/pins.xdc.
//
// Testbench : tb/tb_top_golden.sv
// Done when : tb_top_golden plays N rounds then fails on purpose; waveforms saved in docs/waveforms/
//------------------------------------------------------------------------------

module top
    import simon_pkg::*;
#(
    parameter int DEBOUNCE_MS = 10,
    parameter int ON_CYC      = simon_pkg::CLK_HZ / 2,
    parameter int GAP_CYC     = simon_pkg::CLK_HZ / 4,
    parameter int PAUSE_CYC   = simon_pkg::CLK_HZ,
    parameter int TIMEOUT_CYC = simon_pkg::CLK_HZ * 3,
    parameter int MUX_BITS    = 17
) (
    input  logic        clk,
    input  logic        btnC, btnU, btnL, btnR, btnD,
    input  logic [15:0] sw,
    output logic [15:0] led,
    output logic [6:0]  seg,
    output logic        dp,
    output logic [3:0]  an
);

    // --- Reset: sw[15] (up = reset) -> 2-flop sync -> active-low nrst ---
    logic [1:0] rst_sync = 2'b11;   // power-up value: start in reset
    logic       nrst;

    always_ff @(posedge clk) rst_sync <= {rst_sync[0], sw[15]};
    assign nrst = ~rst_sync[1];

    // --- Buttons and start switch ---
    logic [NUM_LIGHTS-1:0] press;
    logic                  start_press;

    btn_input #(.DEBOUNCE_MS(DEBOUNCE_MS)) u_btn (
        .clk, .nrst,
        .btn({btnC, btnU, btnL, btnR, btnD}),   // btn[i] = light i
        .start_sw(sw[0]),
        .press, .start_press
    );

    // --- Random source: free-running LFSR ---
    light_t rnd_light;

    lfsr u_lfsr (.clk, .nrst, .en(1'b1), .light(rnd_light), .state());

    // --- Timer ---
    logic        tmr_start, tmr_expire;
    logic [31:0] tmr_cycles;

    timer u_timer (.clk, .nrst, .start(tmr_start), .cycles(tmr_cycles),
                   .busy(), .expire(tmr_expire));

    // --- Sequence memory ---
    logic              seq_we;
    logic [SEQ_AW-1:0] seq_waddr, seq_raddr;
    light_t            seq_wdata, seq_rdata;

    seq_mem #(.DEPTH(SEQ_DEPTH)) u_mem (
        .clk, .nrst,
        .we(seq_we), .waddr(seq_waddr), .wdata(seq_wdata),
        .re(1'b1), .raddr(seq_raddr), .rdata(seq_rdata), .rvalid()
    );

    // --- Score ---
    logic               score_clr, score_inc;
    logic [SCORE_W-1:0] score;

    score_keep u_score (.clk, .nrst, .clr(score_clr), .inc(score_inc), .score);

    // --- Game FSM ---
    logic [NUM_LIGHTS-1:0] lights;

    simon_fsm #(
        .ON_CYC(ON_CYC), .GAP_CYC(GAP_CYC), .PAUSE_CYC(PAUSE_CYC), .TIMEOUT_CYC(TIMEOUT_CYC)
    ) u_fsm (
        .clk, .nrst, .start_press, .press, .rnd_light,
        .tmr_start, .tmr_cycles, .tmr_expire,
        .seq_we, .seq_waddr, .seq_wdata, .seq_raddr, .seq_rdata,
        .score_clr, .score_inc,
        .lights, .listening(), .game_over(), .win()
    );

    assign led = {{(16-NUM_LIGHTS){1'b0}}, lights};

    // --- Score display: segments per digit (active low) ---
    logic [6:0] seg_2, seg_1, seg_0;

    score_display #(.ACTIVE_LOW(1)) u_disp (
        .clk, .nrst, .score, .show_hi(sw[1]),
        .seg_2, .seg_1, .seg_0, .hi_score()
    );

    // --- Digit mux: one anode low at a time, an[0] = rightmost digit ---
    // Digit 3 is always off. Blank digits come from score_display (all
    // segments high), so their anode can still be driven.
    logic [MUX_BITS+1:0] refresh;
    logic [1:0]          digit;

    always_ff @(posedge clk) begin
        if (!nrst) refresh <= '0;
        else       refresh <= refresh + 1'b1;
    end
    assign digit = refresh[MUX_BITS+1:MUX_BITS];

    // seg and an are registered together so they switch on the same edge
    always_ff @(posedge clk) begin
        if (!nrst) begin
            an  <= 4'b1111;
            seg <= 7'b111_1111;
        end else begin
            case (digit)
                2'd0:    begin an <= 4'b1110; seg <= seg_0;       end
                2'd1:    begin an <= 4'b1101; seg <= seg_1;       end
                2'd2:    begin an <= 4'b1011; seg <= seg_2;       end
                default: begin an <= 4'b1111; seg <= 7'b111_1111; end
            endcase
        end
    end

    assign dp = 1'b1;   // decimal point off (active low)

endmodule
