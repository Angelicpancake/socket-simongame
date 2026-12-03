//------------------------------------------------------------------------------
// Package  : simon_pkg
// Owner    : Rutam (shared; changes go through docs/interface_contract.md first)
// Reviewer : all
// Status   : WIP
// Last edit: 2026-12-03
//
// Description:
//   Source of truth for shared constants. Nobody hardcodes 5 or 16 in a module.
//   Target board: Digilent Basys 3 (100 MHz oscillator on pin W5).
//------------------------------------------------------------------------------

package simon_pkg;
    // Board
    localparam int CLK_HZ     = 100_000_000;            // Basys 3 oscillator, 10 ns period

    // Lights / buttons: {btnC, btnU, btnL, btnR, btnD} = lights 4:0, shown on led[4:0]
    localparam int NUM_LIGHTS = 5;
    localparam int LIGHT_W    = $clog2(NUM_LIGHTS);
    typedef logic [2:0] light_t;                // light index 0..NUM_LIGHTS-1
    // changed to prevent errors with icarus v12, is identical for 5 leds anyways - Aaryan

    // Score: rounds completed, saturates at MAX_SCORE (fits two display digits)
    localparam int MAX_SCORE  = 99;
    localparam int SCORE_W    = 8;                      // width of score / bin2bcd input

    // Sequence memory (seq_mem default DEPTH): one entry per round
    localparam int SEQ_DEPTH  = 128;
    localparam int SEQ_AW     = $clog2(SEQ_DEPTH);      // 7-bit seq_mem address
endpackage
