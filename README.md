# Simon (Team 20)

Simon memory game in SystemVerilog for the Digilent Basys 3 (100 MHz clock). Board I/O and pins: `docs/interface_contract.md`, `constraints/pins.xdc`. Block diagram: `docs/architecture.png`. FSM: `docs/fsm_diagram.png`.

## Modules and owners

| Module | Owner | Testbench | Status |
|---|---|---|---|
| timer, btn_input, tb_utils.svh | Joshua | tb_timer, tb_btn_input | WIP |
| lfsr, seq_mem | Aaryan | tb_lfsr, tb_seq_mem | WIP |
| bin2bcd, ssdec, score_display | Noah | tb_bin2bcd, tb_ssdec, tb_score_display | TB passing |
| score_keep | Rutam | tb_score_keep | TB passing |
| simon_fsm, top (incl. digit mux), golden test, pins.xdc | Rutam | tb_simon_fsm, tb_top_golden | TB passing |

Every `.sv` file starts with a header block (owner, reviewer, status, interface, done-when). Keep `Status` current.

## Running sims

    make sim MOD=timer     # one module
    make sim_all           # every testbench
    make sim_top           # golden test (top + tb_top_golden)
    make waves MOD=timer   # open waveform

Requires Icarus Verilog (`iverilog`) and GTKWave.

## Running it on the Basys 3

Needs Vivado (any recent version; the design uses Artix-7 part `xc7a35tcpg236-1`) with `vivado` on your PATH.

    make bit        # synthesize, place, route -> build/vivado/simon.bit
    make program    # load it onto a connected, powered-on Basys 3 over USB

`make bit` stops with an error if timing is not met; the reports are in `build/vivado/` (`timing.rpt`, `utilization.rpt`, `drc.rpt`). To program from the Vivado GUI instead: Open Hardware Manager, Open Target, Auto Connect, Program Device, pick `build/vivado/simon.bit`.

### Controls

![Which button repeats which LED](docs/controls.png)

| Board | Does |
|---|---|
| `sw[15]` up | Reset (hold everything). Put it down to run. |
| `sw[0]` down then up | Start a game (also restarts after game over) |
| `btnC btnU btnL btnR btnD` | Lights 4 3 2 1 0, shown on `led[4]`..`led[0]` |
| `sw[1]` up | Show the high score instead of the current score |
| 7-segment display | Current score (rounds completed), up to 99 |

### How to play

1. With `sw[0]` down, flip `sw[15]` up, then down. All LEDs are off. (If `sw[0]` is already up when reset ends, a game starts straight away.)
2. Flip `sw[0]` up to start. After a 1 s pause the sequence plays: each light is on for 0.5 s with 0.25 s gaps.
3. Press the buttons for the lights in the same order. You have 3 s for each press.
4. Get the whole sequence right and the score goes up by one, then the sequence plays again with one more light.
5. A wrong button, two buttons at once, or a 3 s timeout ends the game: all five LEDs light up. The score stays on the display.
6. Flip `sw[0]` down and up to play again. Reaching 99 rounds also ends the game (a win).

Timings are parameters of `top` (`ON_CYC`, `GAP_CYC`, `PAUSE_CYC`, `TIMEOUT_CYC`); button debounce is `DEBOUNCE_MS = 10`.

## Git workflow

- `main` is protected; it only receives PRs that pass the module's testbench.
- Branches: `module/<name>`, one owner each (e.g. `module/btn_input`).
- PRs need one review, from whoever consumes your module. Rutam reviews leaf modules; someone else reviews Rutam's.
- Interface changes go through `docs/interface_contract.md` first: update the doc in a PR, get consumers to approve, then change code.
- `simon_pkg.sv` is the source of truth for shared constants.
- Freeze `docs/interface_contract.md` and `tb/tb_utils.svh` by Nov 1-7 per the schedule.
