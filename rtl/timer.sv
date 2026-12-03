//------------------------------------------------------------------------------
// Module   : timer
// Owner    : Joshua
// Reviewer : Rutam
// Status   : TB passing   [WIP | TB passing | Integrated]
// Last edit: 2026-12-03
//
// Description:
//   Programmable down-counting delay timer used by the FSM (light-on time,
//   gap between lights, input timeout). The FSM loads a cycle count with a
//   one-cycle `start` pulse and the timer answers with a one-cycle `expire`
//   pulse exactly that many clock cycles later.
//
// Interface (see docs/interface_contract.md):
//   clk          in   1   system clock (rising edge)
//   nrst         in   1   synchronous, active-low reset (clears everything)
//   start        in   1   load `cycles` and (re)start counting; sampled on clk
//   cycles[31:0] in  32   delay in clock cycles; only sampled when start = 1
//   busy         out  1   high while a count is in progress
//   expire       out  1   registered 1-cycle pulse when the count completes
//
// Parameters:
//   (none). Convert time to cycles in the caller with simon_pkg::CLK_HZ, e.g.
//   cycles = CLK_HZ / 1000 * ms  (CLK_HZ = 100 MHz -> 100_000 cycles per ms).
//
// Timing convention (this is the "no off-by-one" definition the TB checks):
//   If `start` is high at clock edge E0, then `expire` is high in the cycle
//   that begins at edge E0+N (i.e. it is first visible N edges after the start
//   edge), where N = `cycles`. It is high for exactly one cycle.
//     start  : _|-|______________
//     expire : ___________|-|____   (N = 4: E0 is the start edge, pulse after E0+4)
//   `busy` is high from the cycle after E0 until the cycle in which `expire`
//   is first visible (busy falls at the same edge expire rises).
//
// Behavior notes:
//   - expire is a PULSE (1 cycle), not a level.
//   - Restart: `start` while busy discards the old count and reloads `cycles`;
//     the old count never produces an expire. `start` on the same edge the
//     count would have finished also wins (no expire from the old count).
//   - cycles = 0 is treated as cycles = 1 (expire after one edge).
//   - nrst low clears busy/expire/count; no expire pulse comes from a cancelled count.
//
// Testbench : tb/tb_timer.sv
// Done when : expires after exactly N cycles; restart mid-count works; no off-by-one
//------------------------------------------------------------------------------

module timer (
    input  logic        clk,
    input  logic        nrst,      // synchronous, active-low
    input  logic        start,    // 1-cycle load/restart request
    input  logic [31:0] cycles,   // delay length in clock cycles
    output logic        busy,     // count in progress
    output logic        expire    // 1-cycle completion pulse (registered)
);

    // --- Counter (Joshua) ---
    // Holds the number of edges still to wait. Loaded with N on `start`;
    // when it reaches 1 the next edge is the Nth edge after the start edge.
    logic [31:0] count;

    // --- Expire flag (Joshua) ---
    // `expire` and `busy` are registered, so they are glitch-free and can be
    // consumed directly by the FSM without extra pipeline stages.
    always_ff @(posedge clk) begin
        if (!nrst) begin
            count  <= '0;
            busy   <= 1'b0;
            expire <= 1'b0;
        end else begin
            expire <= 1'b0;                         // default: pulse lasts 1 cycle

            if (start) begin
                // (Re)load. Highest priority so a restart on the final cycle
                // cancels the old count. cycles = 0 is clamped to 1.
                count <= (cycles == 32'd0) ? 32'd1 : cycles;
                busy  <= 1'b1;
            end else if (busy) begin
                if (count == 32'd1) begin
                    // This edge is the Nth edge after start: finish.
                    count  <= '0;
                    busy   <= 1'b0;
                    expire <= 1'b1;
                end else begin
                    count <= count - 32'd1;
                end
            end
        end
    end

endmodule
