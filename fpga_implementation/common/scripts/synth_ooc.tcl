# =============================================================================
# synth_ooc.tcl : Out-of-Context Vivado synthesis sweep for HYSTERoC noc_top
#
# Usage:
#   vivado -mode batch -source fpga_implementation/common/scripts/synth_ooc.tcl \
#     -tclargs [part] [clk_period_ns] [only_cfg]
# Defaults: part = xc7z020clg400-1 (PYNQ-Z2), clk_period_ns = 10.000 (100 MHz)
# =============================================================================

set script_dir [file dirname [file normalize [info script]]]
set repo_root  [file normalize [file join $script_dir .. .. ..]]

set part     [expr {$argc >= 1 ? [lindex $argv 0] : "xc7z020clg400-1"}]
set clk_ns   [expr {$argc >= 2 ? [lindex $argv 1] : 10.000}]
set only_cfg [expr {$argc >= 3 ? [lindex $argv 2] : ""}]

set out_dir [file join $repo_root fpga_implementation common ooc_reports $part]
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
]
set inc_dir [file join $repo_root rtl common]

# Ablation configurations (all with ENABLE_STATS=0 for core hardware overhead)
set configs [list \
    [list "p0_xy_only"      "XY_ONLY=1 DUAL=1 USE_EWMA=1 SWITCH_POLICY=0 DET_VARIANT=0 ADAPT_MARGIN=0 ENABLE_STATS=0"] \
    [list "p4_conv_hybrid"  "XY_ONLY=0 DUAL=0 USE_EWMA=0 SWITCH_POLICY=0 DET_VARIANT=0 ADAPT_MARGIN=0 ENABLE_STATS=0"] \
    [list "p1_hysteroc"     "XY_ONLY=0 DUAL=1 USE_EWMA=1 SWITCH_POLICY=0 DET_VARIANT=0 ADAPT_MARGIN=0 ENABLE_STATS=0"] \
    [list "p1p_nodrain_v6"  "XY_ONLY=0 DUAL=1 USE_EWMA=1 SWITCH_POLICY=1 DET_VARIANT=2 ADAPT_MARGIN=2 ENABLE_STATS=0"] \
]

set summary_path [file join $out_dir summary.txt]
set sum_fh [open $summary_path w]
puts $sum_fh "HYSTERoC OOC Synthesis Summary | Part: $part | Target Period: ${clk_ns} ns"
puts $sum_fh [format "%-16s | %-8s | %-8s | %-8s | %-8s | %-8s | %-9s | %-9s" \
    "Config" "LUTs" "LUTRAM" "FFs" "BRAM" "DSP" "WNS(ns)" "Fmax(MHz)"]
puts $sum_fh [string repeat "-" 95]

foreach cfg $configs {
    set name    [lindex $cfg 0]
    set gen_str [lindex $cfg 1]
    if {$only_cfg ne "" && $name ne $only_cfg} {
        continue
    }

    create_project -in_memory -part $part
    read_verilog $rtl_files
    set_property include_dirs [list $inc_dir] [current_fileset]

    # Build -generic flags
    set synth_cmd [list synth_design -top noc_top -part $part -mode out_of_context -include_dirs $inc_dir]
    foreach g [split $gen_str " "] {
        if {$g ne ""} {
            lappend synth_cmd -generic $g
        }
    }
    puts "=== Running OOC synthesis: $name ($gen_str) ==="
    eval $synth_cmd

    create_clock -period $clk_ns -name sysclk [get_ports clk]

    set util_rpt [file join $out_dir "${name}_util.rpt"]
    set time_rpt [file join $out_dir "${name}_timing.rpt"]
    report_utilization -file $util_rpt
    report_timing_summary -file $time_rpt

    # Parse key utilization & WNS
    set luts 0; set lutram 0; set ffs 0; set bram 0; set dsp 0
    set fh [open $util_rpt r]
    while {[gets $fh line] >= 0} {
        if {[regexp {\|\s*Slice LUTs\*\s*\|\s*([0-9]+)} $line -> v]} { set luts $v }
        if {[regexp {\|\s*LUT as Memory\s*\|\s*([0-9]+)} $line -> v]} { set lutram $v }
        if {[regexp {\|\s*Slice Registers\s*\|\s*([0-9]+)} $line -> v]} { set ffs $v }
        if {[regexp {\|\s*Block RAM Tile\s*\|\s*([0-9.]+)} $line -> v]} { set bram $v }
        if {[regexp {\|\s*DSPs\s*\|\s*([0-9]+)} $line -> v]} { set dsp $v }
    }
    close $fh

    set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
    if {$wns eq ""} { set wns 0.0 }
    set eff_period [expr {$clk_ns - $wns}]
    set fmax [expr {$eff_period > 0 ? (1000.0 / $eff_period) : 0.0}]

    puts $sum_fh [format "%-16s | %-8s | %-8s | %-8s | %-8s | %-8s | %-9.3f | %-9.2f" \
        $name $luts $lutram $ffs $bram $dsp $wns $fmax]

    close_project
}

close $sum_fh
puts "=== Summary written to $summary_path ==="
set fh [open $summary_path r]
puts [read $fh]
close $fh
