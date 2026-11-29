// seq_mem.sv  (Owner: Aaryan, Random/Memory)
//
// Stored-sequence memory for the Simon game.
// DEPTH = 128 entries of light_t, so a 7-bit address covers the 99-round
// score cap with room to spare.
//
// Write port : we, waddr, wdata  (written on the rising edge when we = 1)
// Read port  : raddr -> rdata, registered, exactly 1 cycle of latency.
//              re -> rvalid is an optional handshake: rvalid goes high the
//              cycle rdata holds the word asked for with re. The FSM can wait
//              on rvalid, or tie re = 1 and ignore rvalid.
//
// Same-cycle read and write to the same address: READ-FIRST.
//   rdata returns the OLD contents; the new value is visible from the next
//   read onward. (Matches block-RAM default behavior; the FSM never reads an
//   entry in the same cycle it appends it, so this is safe.)
//
// Reset (nrst = 0, synchronous, active-low): only rdata and rvalid are cleared.
//   Memory contents are NOT reset; the FSM always writes entry i before it
//   reads entry i, so stale contents are never used.

module seq_mem
  import simon_pkg::*;
#(
  // initialize constants as parameters
  parameter int DEPTH  = 128,
  parameter int ADDR_W = $clog2(DEPTH)   // ceiling of log base 2 (# of bits needed to represent x values)
) (                                      // 7 for DEPTH = 128
  // initialize input and output signals
  input  logic              clk,
  input  logic              nrst,    // synchronous, active-low (reset when 0)
  // write port
  input  logic              we,
  input  logic [ADDR_W-1:0] waddr,
  input  light_t            wdata,
  // read port
  input  logic              re,      // optional: tie to 1 if unused
  input  logic [ADDR_W-1:0] raddr,
  output light_t            rdata,
  output logic              rvalid
);

  light_t mem [DEPTH]; // array of 128 values

  // write port (no reset on the array)
  always_ff @(posedge clk) begin
    // every tick, if write enable is on, put wdata into slot waddr
    if (we) mem[waddr] <= wdata;
  end

  // registered read port, read-first on a same-address collision
  always_ff @(posedge clk) begin
    // if reset is on, clear outputs
    if (!nrst) begin
      rdata  <= '0; // all zeros
      rvalid <= 1'b0;
    
    // copy slot raddr into rdata and copy re into rvalid
    end else begin
      rdata  <= mem[raddr];
      rvalid <= re; // ready flag 
    end
  end

endmodule
