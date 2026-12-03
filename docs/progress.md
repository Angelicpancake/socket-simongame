# Progress and task list

Team conventions: `clk` at 100 MHz, synchronous active-high `rst`, 5 lights (`light_t`, index 0-4), 99-round score cap. Shared constants live in `rtl/simon_pkg.sv`. Items marked *(confirm)* are inferred from the original plan, not yet agreed by the team.

## Complete
- Repo layout: `rtl/`, `tb/`, `docs/`, `constraints/`, `.github/`.
- Owner/reviewer/status/interface/done-when header on every `rtl/` file and a short header on every `tb/` file.
- `simon_pkg.sv` with `CLK_HZ = 100_000_000`, `NUM_LIGHTS = 5`, `MAX_SCORE = 99`, `light_t`.
- README owner table and git workflow, `CODEOWNERS`, `Makefile`, `docs/interface_contract.md` starter, PR template.

## In Progress / Not started
- All module bodies and all testbench bodies are empty stubs. Status of every module is WIP.
- `press()` in `tb/tb_utils.svh`, `docs/fsm_diagram.png`, `docs/architecture.png`.
- Real GitHub handles in `CODEOWNERS`, first commit, branch protection on `main`.
- Open decisions: who owns `score_keep` (Noah or Rutam), reviewer for Rutam's files, simultaneous-press policy, real-hardware debounce time.

---

## Joshua — Input / Timing
- **Shared testbench helper (`tb/tb_utils.svh`):** Write a `press(idx, hold_cycles)` task that drives `pb[idx]` high for `hold_cycles` clock cycles and then low. Every testbench includes this file, so freeze it early (schedule: Nov 1-7) and do not change its signature afterward.
- **Button input (`btn_input`):** Convert the raw asynchronous `pb[16:0]` into clean single-cycle pulses. Chain a 2-flop synchronizer, an optional debounce (`DEBOUNCE_MS = 0` in simulation, nonzero on hardware), and a rising-edge detector. `pb[4:0]` are lights 0-4 and `pb[16]` is start. Outputs are `press[4:0]` and `start_press`, both registered 1-cycle pulses. Decide and document what happens when two buttons are pressed together (lowest index wins, or ignore all).
- **Timer (`timer`):** Count clock cycles derived from `CLK_HZ` and raise an expire flag after N cycles. The FSM uses it for light-on time, the gap between lights, and the input timeout. Support restarting mid-count. Document whether expire is a pulse or a level *(confirm)*.
- **Verification:**
  - `tb_btn_input` holds a button for 1000 cycles and checks exactly one pulse, injects a sub-cycle glitch and checks it is ignored, and presses two buttons together and checks the documented policy.
  - `tb_timer` checks expiry after exactly N cycles with no off-by-one, and checks that a restart mid-count works.
  - Both testbenches are self-checking with `$error`, and waveforms are saved to `docs/waveforms/`.

## Aaryan — Random / Memory
- **Architecture and port definition:** Use a stored sequence rather than seed replay. The `lfsr` free-runs and produces a random light index from 0 to 4. When a round adds a step, the FSM writes that index into `seq_mem`, and reads the sequence back by index for the show and check phases. Define the `lfsr` and `seq_mem` ports in `interface_contract.md` using the team conventions.
- **16-bit Galois LFSR (`lfsr`):** Taps 16, 14, 13, 11, with parameters `WIDTH` and a nonzero `SEED`. On `rst` it loads `SEED`, and it steps whenever `en` is high. It maps its state to a light index 0-4 with `state % NUM_LIGHTS` and outputs that index as a registered `light_t`. It must never lock up at all-zeros or all-ones.
- **Sequence memory (`seq_mem`):** `DEPTH = 128` entries of `light_t`, so a 7-bit address covers the 99-round score cap. It has a write port (`we`, `waddr`, `wdata`) and a registered read port (`raddr` to `rdata`) with 1-cycle read latency. Document what happens when the same address is read and written in the same cycle. On `rst`, only `rdata` is cleared.
- **Verification:**
  - `tb_lfsr` checks the design every cycle against a reference model in the testbench. It confirms the full 65,535-state period, that the LFSR never locks up, that the light index is always 0-4, and that the distribution is roughly uniform over 10,000 samples.
  - `tb_seq_mem` writes N entries, reads them back identically with exactly 1-cycle latency, checks overwrites, and checks same-cycle read/write behavior.
  - Both testbenches are self-checking with `$error`, and waveforms are saved to `docs/waveforms/`.

## Noah — Display / Score
- **Binary to BCD (`bin2bcd`):** Convert a score of 0-99 (the `MAX_SCORE` cap) into two BCD digits (tens, ones) for the display. State whether it is combinational or registered *(confirm)*.
- **Seven-segment decoder (`ssdec`):** Decode one BCD digit into the seven segment outputs, including a blank pattern. Document segment order and polarity (active-low or active-high) against the board *(confirm)*.
- **Score keeper (`score_keep`) — owner to be decided with Rutam:** Hold the current score, increment once per successful round, clear on a new game, and stop at `MAX_SCORE` (saturate rather than wrap) *(confirm)*. Synchronous active-high `rst`.
- **Verification:**
  - `tb_bin2bcd` is exhaustive over 0-99 against a reference.
  - `tb_ssdec` checks all 10 digits and blank against the expected segment patterns.
  - `tb_score_keep` checks one increment per round, clear on new game, and the max-score behavior.
  - All testbenches are self-checking with `$error`, and waveforms are saved to `docs/waveforms/`.

## Rutam — Control / Integration
- **Shared package and contract (`simon_pkg.sv`, `docs/interface_contract.md`):** Own the shared constants and keep the signal table current. Interface changes go through the contract in a PR first, then the code.
- **Game FSM (`simon_fsm`):** A Moore FSM covering: wait for start, add a step (take `lfsr` output, write to `seq_mem`), show the sequence (read `seq_mem` by index, light timed by `timer`), wait for the player's presses (from `btn_input`), compare against `seq_mem`, increment the score, and game over on a wrong press or timeout. Draw `docs/fsm_diagram.png`. Document that every state is reachable *(confirm)*.
- **Top level (`top`):** Instantiate and wire `btn_input`, `timer`, `lfsr`, `seq_mem`, `score_keep`, `bin2bcd`, `ssdec` and `simon_fsm`, with pin mapping in `constraints/pins.xdc` if the board demo is required. Draw `docs/architecture.png`.
- **Verification:**
  - `tb_simon_fsm` checks correct sequence advances the round, a wrong press ends the game, and a timeout is handled.
  - `tb_top_golden` plays N rounds correctly through `press()`, then fails on purpose and checks game over.
  - Both are self-checking with `$error`, and waveforms are saved to `docs/waveforms/`.
- **Review duty:** Rutam reviews the leaf modules because the FSM consumes them. Someone else reviews Rutam's modules *(decide who)*.

## Everyone, next step
Fill in your own rows in `docs/interface_contract.md` via PR first, then write the module on branch `module/<name>`, get its testbench passing, and open a PR with the consumer as reviewer.
