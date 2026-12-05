# Run: vivado -mode batch -source basys3/build.tcl
set root [file dirname [file dirname [file normalize [info script]]]]
set out [file join $root build-basys3]
if {![file isdirectory $out]} { file mkdir $out }
cd $root
set part xc7a35tcpg236-1
read_verilog -sv [list mycpu/alu.sv mycpu/regfile.sv mycpu/mycpu_top.sv basys3/basys3_calendar.sv]
read_xdc basys3/basys3_calendar.xdc
synth_design -top basys3_calendar -part $part
opt_design
place_design
phys_opt_design
route_design
report_route_status -file [file join $out route.rpt]
report_timing_summary -delay_type min_max -report_unconstrained -check_timing_verbose -file [file join $out timing.rpt]
report_utilization -file [file join $out utilization.rpt]
report_drc -file [file join $out drc.rpt]
set setup [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set hold  [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
puts "Post-route 100 MHz: setup slack $setup ns, hold slack $hold ns"
set timing [file join $out timing.rpt]
set fp [open $timing r]
set summary [read $fp]
close $fp
if {$setup eq "" || $hold eq "" || $setup < 0 || $hold < 0 ||
    [string first "All user specified timing constraints are met." $summary] < 0 ||
    ![regexp {checking unconstrained_internal_endpoints \(0\)} $summary] ||
    ![regexp {checking no_clock \(0\)} $summary]} {
    error "100 MHz timing failed. See $timing"
}
write_bitstream -force [file join $out basys3_calendar.bit]
puts "Bitstream: [file join $out basys3_calendar.bit]"
