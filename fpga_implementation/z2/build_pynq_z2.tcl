# =============================================================================
# build_pynq_z2.tcl : Build PYNQ-Z2 Zynq PS + AXI-Lite HYSTERoC Overlay
#
# Usage:
#   vivado -mode batch -source fpga_implementation/z2/build_pynq_z2.tcl \
#     -tclargs [config_name] [switch_policy] [dual] [use_ewma] [xy_only] [det_variant] [adapt_margin] [fclk_mhz]
#
# Default: p1p_nodrain_v6 (SWITCH_POLICY=1, DUAL=1, USE_EWMA=1, XY_ONLY=0, DET_VARIANT=2, ADAPT_MARGIN=2, 80 MHz)
# Outputs: fpga_implementation/z2/board_files/hysteroc_pynq_z2.bit
#          fpga_implementation/z2/board_files/hysteroc_pynq_z2.hwh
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
set fclk_mhz      [expr {$argc >= 8 ? [lindex $argv 7] : 80.0}]

set part     "xc7z020clg400-1"
set out_dir  [expr {$argc >= 1 ? [file join $script_dir board_files $cfg_name] : [file join $script_dir board_files]}]
set proj_dir [file join /tmp hysteroc_pynq_z2_proj $cfg_name]
file mkdir $out_dir

if {[file exists $proj_dir]} {
    file delete -force $proj_dir
}

create_project hysteroc_pynq_z2 $proj_dir -part $part -force

set rtl_files [list \
    [file join $repo_root rtl common hysteroc.vh] \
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
    [file join $script_dir hysteroc_axi_lite.v] \
]
set inc_dir [file join $repo_root rtl common]

add_files -fileset sources_1 $rtl_files
set_property include_dirs [list $inc_dir] [get_filesets sources_1]
add_files -fileset constrs_1 [file join $script_dir pynq_z2.xdc]
update_compile_order -fileset sources_1

# -----------------------------------------------------------------------------
# Create Block Design: Zynq7 PS + AXI-Lite HYSTERoC
# -----------------------------------------------------------------------------
set bd_name "hysteroc_bd"
create_bd_design $bd_name

set ps7 [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 ps7]
set_property -dict [list \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ $fclk_mhz \
    CONFIG.PCW_EN_CLK0_PORT {1} \
    CONFIG.PCW_EN_RST0_PORT {1} \
    CONFIG.PCW_USE_M_AXI_GP0 {1} \
] $ps7

apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 -config { \
    make_external "FIXED_IO, DDR" \
    Master "Disable" \
    Slave "Disable" \
} $ps7

set hy [create_bd_cell -type module -reference hysteroc_axi_lite hysteroc_0]
set_property -dict [list \
    CONFIG.XY_ONLY       $xy_only \
    CONFIG.DUAL          $dual \
    CONFIG.USE_EWMA      $use_ewma \
    CONFIG.DET_VARIANT   $det_variant \
    CONFIG.ADAPT_MARGIN  $adapt_margin \
    CONFIG.SWITCH_POLICY $switch_policy \
    CONFIG.ENABLE_STATS  {0} \
] $hy

apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config { \
    Clk_master {Auto} \
    Clk_slave  {Auto} \
    Clk_xbar   {Auto} \
    Master     {/ps7/M_AXI_GP0} \
    Slave      {/hysteroc_0/s_axi} \
    ddr_seg    {Auto} \
    intc_ip    {New AXI Interconnect} \
    master_apm {0} \
} [get_bd_intf_pins hysteroc_0/s_axi]

# Export LEDs[3:0]
create_bd_port -dir O -from 3 -to 0 led
connect_bd_net [get_bd_pins hysteroc_0/led] [get_bd_ports led]

assign_bd_address
validate_bd_design
save_bd_design

# Generate wrapper and set top (Global BD synthesis avoids OOC IP DCP handoff issues)
set bd_file [get_files "${bd_name}.bd"]
set_property synth_checkpoint_mode None $bd_file
generate_target all $bd_file
set wrapper_files [make_wrapper -files $bd_file -top]
add_files -norecurse $wrapper_files
set_property top "${bd_name}_wrapper" [current_fileset]
update_compile_order -fileset sources_1

# -----------------------------------------------------------------------------
# Run Synthesis, Implementation, and Bitstream
# -----------------------------------------------------------------------------
set jobs 4
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]
launch_runs synth_1 -jobs $jobs
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    error "Synthesis failed for $cfg_name"
}

# Enable timing-focused implementation directives
set_property STEPS.OPT_DESIGN.ARGS.DIRECTIVE Explore [get_runs impl_1]
set_property STEPS.PLACE_DESIGN.ARGS.DIRECTIVE ExtraTimingOpt [get_runs impl_1]
set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
set_property STEPS.PHYS_OPT_DESIGN.ARGS.DIRECTIVE AggressiveExplore [get_runs impl_1]
set_property STEPS.ROUTE_DESIGN.ARGS.DIRECTIVE Explore [get_runs impl_1]
set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.ARGS.DIRECTIVE AggressiveExplore [get_runs impl_1]

launch_runs impl_1 -to_step write_bitstream -jobs $jobs
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "Implementation / write_bitstream failed for $cfg_name"
}

# Collect outputs (.bit, .hwh, reports)
open_run impl_1
report_utilization -file [file join $out_dir impl_utilization.rpt]
report_timing_summary -file [file join $out_dir impl_timing.rpt]
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
puts "=== PYNQ-Z2 Implementation ($cfg_name) WNS = $wns ns ==="

set bit_src [file join $proj_dir hysteroc_pynq_z2.runs impl_1 "${bd_name}_wrapper.bit"]
file copy -force $bit_src [file join $out_dir hysteroc_pynq_z2.bit]

set hwh_candidates [concat \
    [glob -nocomplain [file join $proj_dir hysteroc_pynq_z2.gen sources_1 bd $bd_name hw_handoff "${bd_name}.hwh"]] \
    [glob -nocomplain [file join $proj_dir hysteroc_pynq_z2.srcs sources_1 bd $bd_name hw_handoff "${bd_name}.hwh"]] \
]
if {[llength $hwh_candidates] == 0} {
    error "Could not locate ${bd_name}.hwh!"
}
file copy -force [lindex $hwh_candidates 0] [file join $out_dir hysteroc_pynq_z2.hwh]

puts "=== Artifacts ready in $out_dir ==="
puts "    BIT: [file join $out_dir hysteroc_pynq_z2.bit]"
puts "    HWH: [file join $out_dir hysteroc_pynq_z2.hwh]"
close_project
