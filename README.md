# Simon (Team 20)

Simon memory game in SystemVerilog for the Digilent Basys 3 (100 MHz clock). Board I/O and pins: `docs/interface_contract.md`, `constraints/pins.xdc`. Block diagram: `docs/architecture.png` (source `docs/architecture.dot`). FSM: `docs/fsm_diagram.png` (source `docs/fsm_diagram.dot`; regenerate with `dot -Tpng -Gdpi=150 docs/fsm_diagram.dot -o docs/fsm_diagram.png`).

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

## Git workflow

- `main` is protected; it only receives PRs that pass the module's testbench.
- Branches: `module/<name>`, one owner each (e.g. `module/btn_input`).
- PRs need one review, from whoever consumes your module. Rutam reviews leaf modules; someone else reviews Rutam's.
- Interface changes go through `docs/interface_contract.md` first: update the doc in a PR, get consumers to approve, then change code.
- `simon_pkg.sv` is the source of truth for shared constants.
- Freeze `docs/interface_contract.md` and `tb/tb_utils.svh` by Nov 1-7 per the schedule.
