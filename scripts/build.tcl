# Build the Basys 3 bitstream (Vivado non-project mode).
#   make bit        or        vivado -mode batch -source scripts/build.tcl
# Output: build/vivado/simon.bit, plus timing and utilization reports.

set part  xc7a35tcpg236-1                      ;# Basys 3: Artix-7 35T, CPG236, speed -1
set root  [file normalize [file join [file dirname [info script]] ..]]
set out   [file join $root build vivado]
file mkdir $out

# Package first: every module imports simon_pkg.
set srcs {
    rtl/simon_pkg.sv
    rtl/btn_input.sv
    rtl/lfsr.sv
    rtl/timer.sv
    rtl/seq_mem.sv
    rtl/score_keep.sv
    rtl/bin2bcd.sv
    rtl/ssdec.sv
    rtl/score_display.sv
    rtl/simon_fsm.sv
    rtl/top.sv
}
foreach f $srcs { read_verilog -sv [file join $root $f] }
read_xdc [file join $root constraints pins.xdc]

synth_design -top top -part $part
opt_design
place_design
route_design

report_utilization      -file [file join $out utilization.rpt]
report_timing_summary   -file [file join $out timing.rpt]
report_drc              -file [file join $out drc.rpt]

# Stop if timing is not met: a bitstream that fails timing may misbehave.
set wns [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set whs [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
puts "Timing: WNS = $wns ns, WHS = $whs ns (both must be >= 0)"
if {$wns < 0 || $whs < 0} {
    error "Timing not met. See [file join $out timing.rpt]"
}

write_bitstream -force [file join $out simon.bit]
puts "Bitstream: [file join $out simon.bit]"
