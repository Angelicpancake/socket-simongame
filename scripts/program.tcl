# Program a connected Basys 3 over USB (JTAG) with build/vivado/simon.bit.
#   make program    or    vivado -mode batch -source scripts/program.tcl
# The board must be plugged in and switched on (power switch at the top left),
# with jumper JP1 set to JTAG. Programming over JTAG is lost at power-off.

set root [file normalize [file join [file dirname [info script]] ..]]
set bit  [file join $root build vivado simon.bit]
if {![file exists $bit]} { error "No bitstream at $bit. Run 'make bit' first." }

open_hw_manager
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices xc7a35t*] 0]
if {$dev eq ""} { error "No xc7a35t found. Is the Basys 3 connected and powered on?" }
current_hw_device $dev
set_property PROGRAM.FILE $bit $dev
program_hw_devices $dev
puts "Programmed $dev with $bit"
close_hw_manager
