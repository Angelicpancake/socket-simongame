# Interface contract

Single source of truth for every signal. Change this doc (via PR, approved by consumers) before changing code.  
Shared constants live in `rtl/simon_pkg.sv`. Target board: **Digilent Basys 3** (Artix-7 XC7A35T, CPG236).

## Project-wide conventions

| Topic | Rule |
|---|---|
| Clock | One clock, `clk`, 100 MHz from the Basys 3 oscillator (pin W5, 10 ns period). `CLK_HZ = 100_000_000` in `simon_pkg`. Every flop uses `posedge clk`. |
| Reset | Inside the design: `nrst`, **active low, synchronous** (`always_ff @(posedge clk) if (!nrst) ...`). On the board: `sw[15]` (up = reset). `top` passes `sw[15]` through a 2-flop synchronizer and drives `nrst = ~sw15_sync` to every module. |
| Pulses | Every "event" signal (`press`, `start_press`, timer done, score `inc`/`clr`) is high for exactly 1 clock cycle. |
| Constants | Nobody hardcodes the light count, clock rate or score cap. Use `NUM_LIGHTS`, `CLK_HZ`, `MAX_SCORE` and `light_t` from `simon_pkg`. |
| Simulation timing | At 100 MHz one second is 10^8 cycles. Testbenches override timing parameters (e.g. `DEBOUNCE_MS = 0`, short timer counts) rather than changing `CLK_HZ`. |

## Basys 3 board I/O (`top` ports, pins in `constraints/pins.xdc`)

Port names follow the Digilent Basys 3 master XDC. All I/O is LVCMOS33.

| `top` port | Width | Dir | Active level | Pins | Use |
|---|---|---|---|---|---|
| clk | 1 | in | rising edge | W5 | 100 MHz system clock |
| btnC, btnU, btnL, btnR, btnD | 1 each | in | high (pressed = 1) | U18, T18, W19, T17, U17 | Simon buttons: `{btnC, btnU, btnL, btnR, btnD}` = lights 4:0. Bouncy: must be debounced on hardware. |
| sw[15:0] | 16 | in | high (up = 1) | V17 ... R2 | `sw[0]` = start (rising edge), `sw[1]` = show high score, `sw[15]` = reset; others unused |
| led[15:0] | 16 | out | high | U16 ... L1 | `led[4:0]` = Simon lights 4:0; `led[15:5]` driven 0 |
| seg[6:0] | 7 | out | **low** | W7, W6, U8, V8, U5, V5, U7 | cathodes `{CG..CA}` = `{g,f,e,d,c,b,a}`, shared by all 4 digits |
| dp | 1 | out | **low** | V7 | decimal point; driven 1 (off) |
| an[3:0] | 4 | out | **low** | W4, V4, U4, U2 | digit anodes, `an[0]` = rightmost digit; time-multiplexed |

The board has **4 digits sharing one set of cathodes**, so only one digit can be lit at a time. `top` must scan the digits (one `an` bit low at a time) with each digit refreshed every 1-16 ms (e.g. switch digit every ~2^17 cycles = 1.3 ms).

## Module signals

| Module | Signal | Width | Dir | Active level | Pulse/Level | Notes |
|---|---|---|---|---|---|---|
| all clocked | clk | 1 | in | rising edge | level | 100 MHz, from `top` |
| all clocked | nrst | 1 | in | low | level | synchronous reset, from `top` (see conventions) |
| btn_input | btn[4:0] | 5 | in | high | level | raw `{btnC, btnU, btnL, btnR, btnD}` = lights 4:0, asynchronous to `clk` |
| btn_input | start_sw | 1 | in | high | level | raw `sw[0]` |
| btn_input | press[4:0] | 5 | out | high | 1-cycle pulse | synchronized, debounced (`DEBOUNCE_MS` param, 0 in sim), rising-edge detected; one-hot, lowest index wins on simultaneous presses; 3-clk latency with `DEBOUNCE_MS = 0` |
| btn_input | start_press | 1 | out | high | 1-cycle pulse | rising edge of `start_sw` (synchronized, debounced) |
| timer | start | 1 | in | high | 1-cycle pulse | load `cycles` and (re)start; a start while counting discards the old count |
| timer | cycles[31:0] | 32 | in | - | level | delay N in clocks (0 is treated as 1), sampled on `start`. Derive from `CLK_HZ`, e.g. `CLK_HZ/1000*ms` |
| timer | busy | 1 | out | high | level | high while counting |
| timer | expire | 1 | out | high | 1-cycle pulse | registered; first visible N clock edges after the edge where `start` was sampled |
| lfsr | en | 1 | in | high | level | step once per cycle while high; tie 1 to free-run |
| lfsr | light | `light_t` (3) | out | - | level | registered, always `state % NUM_LIGHTS` (0..4) |
| lfsr | state[15:0] | 16 | out | - | level | raw LFSR state, debug/testbench only |
| lfsr | (params) SEED, TAPS, WIDTH | | | | | defaults `16'hACE1`, `16'hB400`, 16 |
| seq_mem | we | 1 | in | high | level | write `wdata` to `waddr` on the rising edge |
| seq_mem | waddr[6:0], raddr[6:0] | 7 each | in | - | level | `SEQ_AW` bits; `DEPTH = SEQ_DEPTH = 128` entries (covers `MAX_SCORE` rounds) |
| seq_mem | wdata | `light_t` | in | - | level | |
| seq_mem | re | 1 | in | high | level | optional; tie 1 if unused |
| seq_mem | rdata | `light_t` | out | - | level | registered, **1-cycle read latency**; read-first on same-address write |
| seq_mem | rvalid | 1 | out | high | level | `re` delayed by 1 cycle |
| score_keep | clr | 1 | in | high | 1-cycle pulse | from `simon_fsm`: new game, score -> 0 |
| score_keep | inc | 1 | in | high | 1-cycle pulse | from `simon_fsm`: round completed, score + 1 |
| score_keep | score[7:0] | 8 | out | - | level | rounds completed, registered; **saturates** at `MAX_SCORE` (99). `clr` wins over `inc`. |
| bin2bcd | bin[7:0] | 8 | in | - | level | binary score 0-255; combinational, no clk/rst |
| bin2bcd | bcd[11:0] | 12 | out | - | level | {hundreds, tens, ones} |
| ssdec | digit[3:0] | 4 | in | - | level | BCD digit; 10-15 give a dark digit; combinational, no clk/rst |
| ssdec | blank | 1 | in | high | level | forces the digit dark |
| ssdec | seg[6:0] | 7 | out | low on Basys 3 (`ACTIVE_LOW=1`) | level | {g,f,e,d,c,b,a} = cathodes {CG..CA} |
| score_display | score[7:0] | 8 | in | - | level | from `score_keep` |
| score_display | show_hi | 1 | in | high | level | show hi_score instead of score; tie low if unused |
| score_display | seg_2, seg_1, seg_0 | 7 each | out | low on Basys 3 (`ACTIVE_LOW=1`) | level | hundreds, tens, ones; leading zeros dark. With `MAX_SCORE = 99`, `seg_2` is always dark. |
| score_display | hi_score[7:0] | 8 | out | - | level | largest score since reset |
| digit mux (in `top`, Rutam) | seg_2, seg_1, seg_0 in; seg, an out | | | low | level | `an[0..2]` show ones/tens/hundreds, `an[3]` always off; one digit per 2^`MUX_BITS` cycles (1.3 ms); `seg` and `an` registered together |
| simon_fsm | start_press, press[4:0] | 1, 5 | in | high | 1-cycle pulse | from `btn_input`; presses only accepted while `listening` |
| simon_fsm | rnd_light | `light_t` | in | - | level | from `lfsr` (`en` tied 1), sampled when a step is added |
| simon_fsm | tmr_start, tmr_cycles[31:0] | 1, 32 | out | high | 1-cycle pulse | to `timer` `start` / `cycles` |
| simon_fsm | tmr_expire | 1 | in | high | 1-cycle pulse | from `timer` `expire` |
| simon_fsm | seq_we, seq_waddr, seq_wdata | 1, 7, `light_t` | out | high | level | to `seq_mem` write port |
| simon_fsm | seq_raddr / seq_rdata | 7 / `light_t` | out / in | - | level | to / from `seq_mem` read port (`re` tied 1); FSM allows the 1-cycle latency |
| simon_fsm | score_clr, score_inc | 1 each | out | high | 1-cycle pulse | to `score_keep` `clr` / `inc` |
| simon_fsm | lights[4:0] | 5 | out | high | level | to `led[4:0]`: one-hot while showing, all on at game over |
| simon_fsm | listening, game_over, win | 1 each | out | high | level | status: waiting for a press / in game over / last game won |
| simon_fsm | (params) MAX_ROUNDS, ON_CYC, GAP_CYC, PAUSE_CYC, TIMEOUT_CYC | | | | | defaults 99, 500 ms, 250 ms, 1 s, 3 s at `CLK_HZ` |

## Open items

- **score_display reset:** uses async active-low `nrst` (`always_ff @(posedge clk, negedge nrst)`); the convention is synchronous. It works on the board because `top` releases `nrst` synchronously, but Noah should switch it to synchronous to match.
- **tb_utils.svh:** must now be `include`d inside the module after `clk` and `btn` are declared. `tb_lfsr`, `tb_seq_mem`, `tb_bin2bcd`, `tb_ssdec` and `tb_score_display` still include it at file scope and no longer compile (owners: move the include).
- **tb_lfsr / tb_seq_mem waveforms:** they `$dumpfile("docs/waveforms/...")`, but `make sim` runs from `build/`, so vvp cannot open the file and the sim stops. Use `../docs/waveforms/...` or a bare file name (Aaryan).
