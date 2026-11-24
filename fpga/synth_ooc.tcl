# =============================================================================
# synth_ooc.tcl : Non-project Vivado Out-of-Context synthesis + Place & Route
#
# Usage:
#   vivado -mode batch -nojournal -nolog -source fpga/synth_ooc.tcl \
#     -tclargs -variant baseline -part xc7a100tcsg324-1 \
#              -xy_only 0 -switch_policy 0 -enable_stats 1
# =============================================================================

set script_dir [file dirname [file normalize [info script]]]
set repo_root  [file normalize [file join $script_dir ".."]]

# Defaults
set part          "xc7a100tcsg324-1"
set variant       "baseline"
set xy_only       0
set switch_policy 0
set enable_stats  1
set out_base      [file join $repo_root "fpga" "build"]
set max_threads   4

# Parse -tclargs
for {set i 0} {$i < [llength $argv]} {incr i} {
    set arg [lindex $argv $i]
    switch -- $arg {
        "-part"          { incr i; set part          [lindex $argv $i] }
        "-variant"       { incr i; set variant       [lindex $argv $i] }
        "-xy_only"       { incr i; set xy_only       [lindex $argv $i] }
        "-switch_policy" { incr i; set switch_policy [lindex $argv $i] }
        "-enable_stats"  { incr i; set enable_stats  [lindex $argv $i] }
        "-out_dir"       { incr i; set out_base      [file normalize [lindex $argv $i]] }
        "-jobs"          { incr i; set max_threads   [lindex $argv $i] }
        default {
            puts stderr "ERROR: Unknown argument '$arg'"
            exit 1
        }
    }
}

set out_dir [file join $out_base $variant]
file mkdir $out_dir

set_param general.maxThreads $max_threads
set_part $part

puts "=================================================================="
puts "HYSTERoC Vivado OOC Synthesis + Place & Route"
puts "  Variant       : $variant"
puts "  Part          : $part"
puts "  XY_ONLY       : $xy_only"
puts "  SWITCH_POLICY : $switch_policy"
puts "  ENABLE_STATS  : $enable_stats"
puts "  Output dir    : $out_dir"
puts "=================================================================="

# Synthesizable RTL list (matches sim/hysteroc.f; excludes rtl/bench/)
set rtl_files [list \
    [file join $repo_root "rtl/router/input_fifo.v"] \
    [file join $repo_root "rtl/control/ewma_filter.v"] \
    [file join $repo_root "rtl/control/congestion_estimator.v"] \
    [file join $repo_root "rtl/control/hysteresis_controller.v"] \
    [file join $repo_root "rtl/router/round_robin_arbiter.v"] \
    [file join $repo_root "rtl/router/route_compute.v"] \
    [file join $repo_root "rtl/router/route_select.v"] \
    [file join $repo_root "rtl/router/packet_tracker.v"] \
    [file join $repo_root "rtl/router/switch_allocator.v"] \
    [file join $repo_root "rtl/router/crossbar.v"] \
    [file join $repo_root "rtl/router/noc_router.v"] \
    [file join $repo_root "rtl/control/drain_detector.v"] \
    [file join $repo_root "rtl/control/transition_controller.v"] \
    [file join $repo_root "rtl/control/mode_switch_direct.v"] \
    [file join $repo_root "rtl/top/noc_top.v"] \
]

read_verilog $rtl_files
read_xdc [file join $script_dir "noc_top_ooc.xdc"]

# 1. Out-of-Context Synthesis
synth_design \
    -top noc_top \
    -part $part \
    -mode out_of_context \
    -include_dirs [list [file join $repo_root "rtl/common"]] \
    -generic "XY_ONLY=$xy_only" \
    -generic "SWITCH_POLICY=$switch_policy" \
    -generic "ENABLE_STATS=$enable_stats"

write_checkpoint -force [file join $out_dir "post_synth.dcp"]
report_utilization -file [file join $out_dir "utilization_synth.rpt"]

# 2. Optimization, Placement, Routing
opt_design
place_design
phys_opt_design
route_design

write_checkpoint -force [file join $out_dir "post_route.dcp"]

# 3. Post-Route Reports
report_utilization               -file [file join $out_dir "utilization_route.rpt"]
report_utilization -hierarchical -file [file join $out_dir "utilization_hier.rpt"]
report_timing_summary -delay_type min_max -report_unconstrained -check_timing_verbose -max_paths 10 -input_pins -routable_nets -file [file join $out_dir "timing_summary.rpt"]
report_timing -sort_by group -max_paths 5 -path_type summary -file [file join $out_dir "timing_paths.rpt"]
report_power                     -file [file join $out_dir "power.rpt"]
report_drc                       -file [file join $out_dir "drc.rpt"]

# 4. Print concise summary
set setup_paths [get_timing_paths -max_paths 1 -setup]
set hold_paths  [get_timing_paths -max_paths 1 -hold]
set wns [get_property SLACK $setup_paths]
set whs [get_property SLACK $hold_paths]
set fmax [expr {1000.0 / (10.0 - $wns)}]

puts "------------------------------------------------------------------"
puts [format "SUMMARY \[%s\]: WNS = %.3f ns | WHS = %.3f ns | Fmax = %.2f MHz" $variant $wns $whs $fmax]
puts "------------------------------------------------------------------"
