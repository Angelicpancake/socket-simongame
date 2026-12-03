//------------------------------------------------------------------------------
// Module   : btn_input
// Owner    : Joshua
// Reviewer : Rutam
// Status   : TB passing   [WIP | TB passing | Integrated]
// Last edit: 2026-12-03
//
// Description:
//   Converts raw asynchronous pushbuttons / start switch into clean
//   single-cycle pulses.
//     2-flop synchronizer -> optional debounce -> rising-edge detect
//     -> priority select (light buttons only) -> output register
//
// Interface (see docs/interface_contract.md):
//   clk          in   1   system clock (rising edge)
//   nrst         in   1   synchronous, active-low reset
//   btn[4:0]     in   5   raw async buttons, active high; btn[i] = light i
//   start_sw     in   1   raw async start switch (sw[0]); rising edge = start
//   press[4:0]   out  5   1-cycle registered pulse per light button (one-hot)
//   start_press  out  1   1-cycle registered pulse on start_sw rising edge
//
// Parameters:
//   DEBOUNCE_MS = 0 in sim (debounce bypassed); set nonzero on real hardware
//                 (e.g. 10). An input change is accepted only after it has been
//                 stable for DEBOUNCE_MS milliseconds (simon_pkg::CLK_HZ based).
//
// Behavior notes:
//   - Pulses fire on the RISING edge only; holding a button gives exactly one
//     pulse, releasing gives none, and a re-press gives a new pulse.
//   - Simultaneous presses (more than one light button rising in the same
//     cycle): LOWEST INDEX WINS - only that press bit pulses, the others are
//     dropped. A button that rises later (a different cycle) is still reported.
//     start_press is independent of the light-button policy.
//   - Latency: with DEBOUNCE_MS = 0, a press at the pin is visible on `press`
//     3 clock edges later (2 synchronizer + 1 output register).
//   - Glitches shorter than a clock period that do not straddle a clk edge are
//     never seen. A glitch that does hit an edge is a metastability/noise case
//     that only DEBOUNCE_MS > 0 filters; with DEBOUNCE_MS = 0 it may produce a pulse.
//
// Testbench : tb/tb_btn_input.sv
// Done when : 1000-cycle hold gives exactly one pulse; sub-cycle glitch ignored;
//             two simultaneous presses follow the documented policy
//------------------------------------------------------------------------------

module btn_input
    import simon_pkg::*;
#(
    parameter int DEBOUNCE_MS = 0
) (
    input  logic       clk,
    input  logic       nrst,           // synchronous, active-low
    input  logic [4:0] btn,           // raw async light buttons
    input  logic       start_sw,      // raw async start switch
    output logic [4:0] press,         // 1-cycle pulse, lowest index wins
    output logic       start_press    // 1-cycle pulse on start_sw rising edge
);

    // Bit 5 is the start switch, bits 4:0 are the light buttons.
    localparam int N_IN = 6;

    // Number of clocks an input must be stable before it is accepted.
    localparam int DEB_CYCLES = (CLK_HZ / 1000) * DEBOUNCE_MS;

    // --- Sync stage (Joshua) ---
    // Two back-to-back flops resolve metastability from the async pins.
    logic [N_IN-1:0] raw, sync_q1, sync_q2;
    assign raw = {start_sw, btn};

    always_ff @(posedge clk) begin
        if (!nrst) begin
            sync_q1 <= '0;
            sync_q2 <= '0;
        end else begin
            sync_q1 <= raw;
            sync_q2 <= sync_q1;
        end
    end

    // --- Debounce (Joshua) ---
    // `clean` is the synchronized level, optionally filtered. With
    // DEB_CYCLES = 0 it is a plain wire from the synchronizer.
    logic [N_IN-1:0] clean;

    generate
        if (DEB_CYCLES == 0) begin : g_no_debounce
            assign clean = sync_q2;
        end else begin : g_debounce
            localparam int CNT_W = $clog2(DEB_CYCLES + 1);
            logic [N_IN-1:0] stable;                 // last accepted level
            logic [N_IN-1:0][CNT_W-1:0] cnt;        // per-input stability counter

            for (genvar i = 0; i < N_IN; i++) begin : g_ch
                always_ff @(posedge clk) begin
                    if (!nrst) begin
                        stable[i] <= 1'b0;
                        cnt[i]    <= '0;
                    end else if (sync_q2[i] == stable[i]) begin
                        cnt[i] <= '0;                // no pending change
                    end else if (cnt[i] == (DEB_CYCLES - 1)) begin
                        stable[i] <= sync_q2[i];     // stable long enough: accept
                        cnt[i]    <= '0;
                    end else begin
                        cnt[i] <= cnt[i] + 1'b1;     // still waiting
                    end
                end
            end

            assign clean = stable;
        end
    endgenerate

    // --- Edge detect (Joshua) ---
    // rise = level now AND NOT level last cycle.
    logic [N_IN-1:0] clean_prev, rise;

    always_ff @(posedge clk) begin
        if (!nrst) clean_prev <= '0;
        else     clean_prev <= clean;
    end

    assign rise = clean & ~clean_prev;

    // --- Priority + output register (Joshua) ---
    // Lowest-index-wins: x & -x isolates the lowest set bit (one-hot).
    logic [4:0] rise_btn;
    assign rise_btn = rise[4:0];

    always_ff @(posedge clk) begin
        if (!nrst) begin
            press       <= '0;
            start_press <= 1'b0;
        end else begin
            press       <= rise_btn & (~rise_btn + 5'd1);
            start_press <= rise[5];
        end
    end

endmodule
