# Interface contract

Single source of truth for every signal. Change this doc (via PR, approved by consumers) before changing code.  
Shared constants live in `rtl/simon_pkg.sv`.

| Module | Signal | Width | Dir | Active level | Pulse/Level | Notes |
|---|---|---|---|---|---|---|
| all | clk | 1 | in | rising edge | level | 100 MHz system clock (Pin W5) |
| all | rst | 1 | in | high | level | sync reset; mapped to `sw[15]` (or `btnC` if using 4 lights) |
| btn_input | btn[4:0] | 5 | in | high | level | Basys 3 buttons: `{btnC, btnU, btnL, btnR, btnD}` = lights 4:0 |
| btn_input | start_sw | 1 | in | high | level | mapped to `sw[0]` (start trigger on rising edge) |
| btn_input | press[4:0] | 5 | out | high | 1-cycle pulse | debounced & synchronized; one-hot, lowest index wins on simultaneous presses; 3-clk latency (DEBOUNCE_MS=0) |
| btn_input | start_press | 1 | out | high | 1-cycle pulse | edge-detected from `start_sw` |
| top / lights | led[4:0] | 5 | out | high | level | mapped to `led[4:0]` for Simon output lights |
| timer | start | 1 | in | high | 1-cycle pulse | load `cycles` and (re)start; restart mid-count discards the old count |
| timer | cycles[31:0] | 32 | in | - | level | delay N in clocks (0 treated as 1); sampled on `start`. 100 MHz = 10 ns period, so ms = `CLK_HZ/1000*ms` |
| timer | busy | 1 | out | high | level | high while counting |
| timer | expire | 1 | out | high | 1-cycle pulse | registered; first visible N edges after the edge where `start` was sampled |
| lfsr | TBD | | | | | Aaryan |
| seq_mem | TBD (read latency) | | | | | Aaryan |
| score_keep | TBD | | | | | Noah/Rutam |
| bin2bcd | bin[7:0] | 8 | in | - | level | binary score 0-255; combinational, no clk/rst |
| bin2bcd | bcd[11:0] | 12 | out | - | level | {hundreds, tens, ones}; two-digit board uses bcd[7:0] |
| ssdec | digit[3:0] | 4 | in | - | level | BCD digit; 10-15 give a dark digit; combinational, no clk/rst |
| ssdec | blank | 1 | in | high | level | forces the digit dark |
| ssdec | seg[6:0] | 7 | out | low on Basys 3 (set ACTIVE_LOW=1) | level | {g,f,e,d,c,b,a} = cathodes {CG..CA} |
| top | an[3:0] | 4 | out | low | level | active-low digit anodes (time-multiplexed). OPEN: no mux module yet; owner TBD |
| score_display | score[7:0] | 8 | in | - | level | optional wrapper (bin2bcd + 3 ssdec + high score), see docs/display.md |
| score_display | show_hi | 1 | in | high | level | show hi_score instead of score; tie low if unused |
| score_display | seg_2, seg_1, seg_0 | 7 each | out | low on Basys 3 (set ACTIVE_LOW=1) | level | hundreds, tens, ones; leading zeros dark; feed the an[3:0] mux |
| score_display | hi_score[7:0] | 8 | out | - | level | largest score since reset. OPEN: uses async active-low nrst, contract says sync active-high rst |
| simon_fsm | TBD | | | | | Rutam |
