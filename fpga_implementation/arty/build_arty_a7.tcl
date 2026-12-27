# =============================================================================
# build_arty_a7.tcl : Build Digilent Arty A7-100T (or A7-35T) bitstream
#
# Usage:
#   vivado -mode batch -source fpga_implementation/arty/build_arty_a7.tcl \
#     -tclargs [cfg_name] [switch_policy] [dual] [use_ewma] [xy_only] [det_variant] [adapt_margin] [part]
#
# Default: p1p_nodrain_v6 on xc7a100tcsg324-1 (Arty A7-100T) at 80 MHz
# Outputs: fpga_implementation/arty/board_files/hysteroc_arty_a7.bit
# =============================================================================

set script_dir [file dirname [file normalize [info script]]]
set repo_root  [file normalize [file join $script_dir .. ..]]

set cfg_name      [expr {$argc >= 1 ? [lindex $argv 0] : "p1p_nodrain_v6"}]
set switch_policy [expr {$argc >= 2 ? [lindex $argv 1] : 1}]
set dual          [expr {$argc >= 3 ? [lindex $argv 2] : 1}]
set use_ewma      [expr {$argc >= 4 ? [lindex $argv 3] : 1}]
set xy_only       [expr {$argc >= 5 ? [lindex $argv 4] : 0}]
set det_variant   [expr {$argc >= 6 ? [lindex $argv 5] : 2}]
set adapt_margin  [expr {$argc >= 7 ? [lindex $argv 6] : 2}]
set part          [expr {$argc >= 8 ? [lindex $argv 7] : "xc7a100tcsg324-1"}]

set out_dir [expr {$argc >= 1 ? [file join $script_dir board_files $cfg_name] : [file join $script_dir board_files]}]
file mkdir $out_dir

set rtl_files [list \
    [file join $repo_root rtl router input_fifo.v] \
    [file join $repo_root rtl control ewma_filter.v] \
    [file join $repo_root rtl control congestion_estimator.v] \
    [file join $repo_root rtl control hysteresis_controller.v] \
    [file join $repo_root rtl router round_robin_arbiter.v] \
    [file join $repo_root rtl router route_compute.v] \
    [file join $repo_root rtl router route_select.v] \
    [file join $repo_root rtl router packet_tracker.v] \
    [file join $repo_root rtl router switch_allocator.v] \
    [file join $repo_root rtl router crossbar.v] \
    [file join $repo_root rtl router noc_router.v] \
    [file join $repo_root rtl control drain_detector.v] \
    [file join $repo_root rtl control transition_controller.v] \
    [file join $repo_root rtl control mode_switch_direct.v] \
    [file join $repo_root rtl top noc_top.v] \
    [file join $repo_root rtl bench traffic_generator.v] \
    [file join $repo_root rtl bench packet_sink.v] \
    [file join $repo_root fpga_implementation common rtl fpga_perf_monitor.v] \
    [file join $repo_root fpga_implementation common rtl uart_tx.v] \
    [file join $repo_root fpga_implementation common rtl hysteroc_bist_uart.v] \
    [file join $script_dir fpga_top_arty.v] \
]
set inc_dir [file join $repo_root rtl common]

create_project -in_memory -part $part
read_verilog $rtl_files
read_xdc [file join $script_dir arty_a7_100t.xdc]

puts "=== Synthesizing Arty A7 ($part): $cfg_name ==="
synth_design -top fpga_top_arty -part $part -include_dirs $inc_dir \
    -directive PerformanceOptimized \
    -generic XY_ONLY=$xy_only \
    -generic DUAL=$dual \
    -generic USE_EWMA=$use_ewma \
    -generic DET_VARIANT=$det_variant \
    -generic ADAPT_MARGIN=$adapt_margin \
    -generic SWITCH_POLICY=$switch_policy \
    -generic ENABLE_STATS=0

opt_design -directive Explore
place_design -directive ExtraTimingOpt
phys_opt_design -directive AggressiveExplore
route_design -directive Explore
phys_opt_design -directive AggressiveExplore

report_utilization -file [file join $out_dir impl_utilization.rpt]
report_timing_summary -file [file join $out_dir impl_timing.rpt]
report_power -file [file join $out_dir impl_power.rpt]

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
puts "=== Arty A7 Implementation ($cfg_name) WNS = $wns ns ==="

set bit_out [file join $out_dir hysteroc_arty_a7.bit]
write_bitstream -force $bit_out
puts "=== Bitstream written to $bit_out ==="
close_project
