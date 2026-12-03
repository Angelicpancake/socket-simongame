//------------------------------------------------------------------------------
// Module   : simon_fsm
// Owner    : Rutam
// Reviewer : <decide: not Rutam>
// Status   : TB passing   [WIP | TB passing | Integrated]
// Last edit: 2026-12-03
//
// Description:
//   Moore FSM controlling the game: wait for start, add a random step, show
//   the sequence, check the player's presses, score, game over / win.
//   Every output is a function of the state register (and the `cur` /
//   `len` / `idx` datapath registers), never of the inputs directly.
//
// Interface (see docs/interface_contract.md):
//   clk             in   1   100 MHz system clock
//   nrst            in   1   reset, active low, synchronous
//   start_press     in   1   1-cycle pulse (btn_input): start / restart a game
//   press[4:0]      in   5   1-cycle pulse (btn_input): light button pressed
//   rnd_light       in   3   light_t from the free-running lfsr
//   tmr_expire      in   1   1-cycle pulse from timer
//   tmr_start       out  1   1-cycle pulse: (re)start timer with tmr_cycles
//   tmr_cycles      out 32   delay in clock cycles, valid with tmr_start
//   seq_we          out  1   write rnd_light into seq_mem[seq_waddr]
//   seq_waddr       out  7   SEQ_AW bits
//   seq_wdata       out  3   light_t
//   seq_raddr       out  7   SEQ_AW bits; seq_rdata is expected 1 cycle later
//   seq_rdata       in   3   light_t from seq_mem (re tied high)
//   score_clr       out  1   1-cycle pulse: new game (score_keep clr)
//   score_inc       out  1   1-cycle pulse: round completed (score_keep inc)
//   lights[4:0]     out  5   one-hot light while showing; all on at game over
//   listening       out  1   high while waiting for the player's next press
//   game_over       out  1   high in GAME_OVER (lost or won)
//   win             out  1   high when the last game reached MAX_ROUNDS
//
// Parameters:
//   MAX_ROUNDS   rounds needed to win            (default MAX_SCORE = 99)
//   ON_CYC       light on time                   (default 500 ms)
//   GAP_CYC      dark time between lights        (default 250 ms)
//   PAUSE_CYC    pause before each round's show  (default 1 s)
//   TIMEOUT_CYC  time allowed for each press     (default 3 s)
//   Testbenches override the *_CYC values with small counts.
//
// Behavior notes:
//   State diagram: docs/fsm_diagram.png
//   - Presses are only accepted in IN_WAIT (listening = 1); presses while the
//     sequence is showing, or in any other state, are ignored.
//   - A press is correct only if press is exactly one-hot(expected light).
//     Any other non-zero press (wrong button, several buttons) ends the game.
//   - The timeout timer restarts for every expected press.
//   - start_press is ignored during a game; it starts a new game from IDLE
//     or GAME_OVER.
//   - After the round with len == MAX_ROUNDS is completed the game ends with
//     win = 1.
//
// Testbench : tb/tb_simon_fsm.sv
// Done when : correct sequence advances round; wrong press ends game; timeout handled; all states reachable
//------------------------------------------------------------------------------

module simon_fsm
    import simon_pkg::*;
#(
    parameter int MAX_ROUNDS  = simon_pkg::MAX_SCORE,
    parameter int ON_CYC      = simon_pkg::CLK_HZ / 2,
    parameter int GAP_CYC     = simon_pkg::CLK_HZ / 4,
    parameter int PAUSE_CYC   = simon_pkg::CLK_HZ,
    parameter int TIMEOUT_CYC = simon_pkg::CLK_HZ * 3
) (
    input  logic                  clk,
    input  logic                  nrst,         // synchronous, active low

    // btn_input
    input  logic                  start_press,
    input  logic [NUM_LIGHTS-1:0] press,

    // lfsr
    input  light_t                rnd_light,

    // timer
    output logic                  tmr_start,
    output logic [31:0]           tmr_cycles,
    input  logic                  tmr_expire,

    // seq_mem
    output logic                  seq_we,
    output logic [SEQ_AW-1:0]     seq_waddr,
    output light_t                seq_wdata,
    output logic [SEQ_AW-1:0]     seq_raddr,
    input  light_t                seq_rdata,

    // score_keep
    output logic                  score_clr,
    output logic                  score_inc,

    // board / status
    output logic [NUM_LIGHTS-1:0] lights,
    output logic                  listening,
    output logic                  game_over,
    output logic                  win
);

    // --- State register (Rutam) ---
    typedef enum logic [3:0] {
        IDLE,            // waiting for start_press, lights off
        NEW_GAME,        // score_clr, len <= 0
        ADD,             // seq_mem[len] <= rnd_light, len++, idx <= 0
        PAUSE_START,     // start PAUSE timer
        PAUSE,           // dark pause before the show
        SHOW_FETCH,      // seq_raddr = idx; seq_rdata valid next cycle
        SHOW_ON_START,   // cur <= seq_rdata, start ON timer
        SHOW_ON,         // light cur
        SHOW_OFF_START,  // idx++, start GAP timer
        SHOW_OFF,        // dark gap; then next light or the player's turn
        IN_START,        // idx <= 0
        IN_FETCH,        // seq_raddr = idx, start TIMEOUT timer
        IN_WAIT,         // wait for press (check vs seq_rdata) or timeout
        IN_OK,           // correct press, idx++
        ROUND_DONE,      // score_inc; next round or win
        GAME_OVER        // lights all on; wait for start_press
    } state_t;

    state_t state, next;

    always_ff @(posedge clk) begin
        if (!nrst) state <= IDLE;
        else       state <= next;
    end

    // --- Datapath registers ---
    logic [SEQ_AW-1:0] len;   // sequence length this round
    logic [SEQ_AW-1:0] idx;   // position being shown / checked
    light_t            cur;   // light currently shown

    always_ff @(posedge clk) begin
        if (!nrst) begin
            len <= '0;
            idx <= '0;
            cur <= '0;
            win <= 1'b0;
        end else begin
            case (state)
                NEW_GAME:       begin len <= '0; win <= 1'b0; end
                ADD:            begin len <= len + 1'b1; idx <= '0; end
                SHOW_ON_START:  cur <= seq_rdata;
                SHOW_OFF_START: idx <= idx + 1'b1;
                IN_START:       idx <= '0;
                IN_OK:          idx <= idx + 1'b1;
                ROUND_DONE:     if (len == SEQ_AW'(MAX_ROUNDS)) win <= 1'b1;
                default: ;
            endcase
        end
    end

    // Light the player must press next (seq_rdata is mem[idx], see IN_FETCH)
    logic [NUM_LIGHTS-1:0] expected;
    assign expected = NUM_LIGHTS'(1) << seq_rdata;

    // --- Next-state logic (Rutam) ---
    always_comb begin
        next = state;
        case (state)
            IDLE:           if (start_press) next = NEW_GAME;
            NEW_GAME:       next = ADD;
            ADD:            next = PAUSE_START;
            PAUSE_START:    next = PAUSE;
            PAUSE:          if (tmr_expire) next = SHOW_FETCH;
            SHOW_FETCH:     next = SHOW_ON_START;
            SHOW_ON_START:  next = SHOW_ON;
            SHOW_ON:        if (tmr_expire) next = SHOW_OFF_START;
            SHOW_OFF_START: next = SHOW_OFF;
            SHOW_OFF: begin
                if (tmr_expire) begin
                    if (idx == len) next = IN_START;      // whole sequence shown
                    else            next = SHOW_FETCH;
                end
            end
            IN_START:       next = IN_FETCH;
            IN_FETCH:       next = IN_WAIT;
            IN_WAIT: begin
                if (press != '0) begin
                    if (press == expected) next = IN_OK;
                    else                   next = GAME_OVER;  // wrong / several buttons
                end else if (tmr_expire) begin
                    next = GAME_OVER;                         // too slow
                end
            end
            IN_OK: begin
                if (idx == len - 1'b1) next = ROUND_DONE;     // last step of the round
                else                   next = IN_FETCH;
            end
            ROUND_DONE: begin
                if (len == SEQ_AW'(MAX_ROUNDS)) next = GAME_OVER;   // win
                else                            next = ADD;
            end
            GAME_OVER:      if (start_press) next = NEW_GAME;
            default:        next = IDLE;
        endcase
    end

    // --- Output logic (Rutam) ---
    always_comb begin
        tmr_start = 1'b0;
        tmr_cycles = '0;
        case (state)
            PAUSE_START:    begin tmr_start = 1'b1; tmr_cycles = 32'(PAUSE_CYC);   end
            SHOW_ON_START:  begin tmr_start = 1'b1; tmr_cycles = 32'(ON_CYC);      end
            SHOW_OFF_START: begin tmr_start = 1'b1; tmr_cycles = 32'(GAP_CYC);     end
            IN_FETCH:       begin tmr_start = 1'b1; tmr_cycles = 32'(TIMEOUT_CYC); end
            default: ;
        endcase
    end

    assign seq_we    = (state == ADD);
    assign seq_waddr = len;
    assign seq_wdata = rnd_light;
    assign seq_raddr = idx;

    assign score_clr = (state == NEW_GAME);
    assign score_inc = (state == ROUND_DONE);

    assign lights    = (state == SHOW_ON)   ? (NUM_LIGHTS'(1) << cur) :
                       (state == GAME_OVER) ? '1 : '0;
    assign listening = (state == IN_WAIT);
    assign game_over = (state == GAME_OVER);

endmodule
