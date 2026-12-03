//------------------------------------------------------------------------------
// Module   : top
// Owner    : Rutam
// Reviewer : <decide: not Rutam>
// Status   : WIP   [WIP | TB passing | Integrated]
// Last edit: 2026-12-03
//
// Description:
//   Basys 3 top level: wires btn_input, timer, lfsr, seq_mem, score_keep,
//   score_display (bin2bcd + ssdec), the digit mux and simon_fsm together.
//
// Interface (see docs/interface_contract.md, "Basys 3 board I/O"):
//   clk            in   1   100 MHz (W5)
//   btnC/U/L/R/D   in   1   active high; {btnC,btnU,btnL,btnR,btnD} = lights 4:0
//   sw[15:0]       in  16   sw[0] = start, sw[15] = reset (up = reset)
//   led[15:0]      out 16   led[4:0] = lights 4:0, rest 0
//   seg[6:0]       out  7   active low cathodes {CG..CA}
//   dp             out  1   active low, held off
//   an[3:0]        out  4   active low anodes, an[0] = rightmost digit
//
// Parameters:
//   CLK_HZ from simon_pkg
//
// Behavior notes:
//   Internal reset nrst is synchronous active low: nrst = ~sw[15] after a
//   2-flop synchronizer. Pin mapping: constraints/pins.xdc.
//
// Testbench : tb/tb_top_golden.sv
// Done when : tb_top_golden plays N rounds then fails on purpose; waveforms saved in docs/waveforms/
//------------------------------------------------------------------------------

module top (
    input  logic        clk,
    input  logic        btnC, btnU, btnL, btnR, btnD,
    input  logic [15:0] sw,
    output logic [15:0] led,
    output logic [6:0]  seg,
    output logic        dp,
    output logic [3:0]  an
);
    import simon_pkg::*;

    // --- Reset: sw[15] (up = reset) -> 2-flop sync -> active-low nrst ---
    logic [1:0] rst_sync;
    logic       nrst;

    always_ff @(posedge clk) rst_sync <= {rst_sync[0], sw[15]};
    assign nrst = ~rst_sync[1];

    // --- Raw board inputs in contract order ---
    logic [NUM_LIGHTS-1:0] btn;
    logic                  start_sw;

    assign btn      = {btnC, btnU, btnL, btnR, btnD};
    assign start_sw = sw[0];

    // --- Instantiations (Rutam) ---
    // TODO(Rutam): btn_input, timer, lfsr, seq_mem, score_keep, score_display, simon_fsm

    // --- Digit mux (owner TBD; see interface contract) ---
    // TODO: scan an[3:0], one digit low at a time, ~1.3 ms per digit

    // --- Placeholder outputs until the blocks above exist ---
    assign led[15:NUM_LIGHTS]  = '0;    // unused LEDs off
    assign led[NUM_LIGHTS-1:0] = '0;    // TODO(Rutam): drive from simon_fsm
    assign seg = 7'b111_1111;           // all segments off (active low)
    assign dp  = 1'b1;                  // decimal point off (active low)
    assign an  = 4'b1111;               // all digits off (active low)

endmodule
