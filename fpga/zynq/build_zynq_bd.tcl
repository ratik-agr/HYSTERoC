# =============================================================================
# build_zynq_bd.tcl : Non-project Vivado Zynq-7000 SoC + Bitstream build
#
# Synthesizes hysteroc_zynq_top (PS7 hard macro + AXI GP0 + hysteroc_axi_lite
# + hysteroc_pl_harness + noc_top), runs Place & Route, generates reports,
# and writes the bitstream (fpga/build/zynq_soc/hysteroc_zynq.bit).
#
# Usage:
#   vivado -mode batch -log fpga/build/zynq_soc_vivado.log -nojournal \
#          -source fpga/zynq/build_zynq_bd.tcl
# =============================================================================

set script_dir [file dirname [file normalize [info script]]]
set repo_root  [file normalize [file join $script_dir ".." ".."]]
set part       "xc7z020clg400-1"
set out_dir    [file join $repo_root "fpga" "build" "zynq_soc"]

file mkdir $out_dir
set_param general.maxThreads 4
set_part $part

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
    [file join $script_dir "hysteroc_pl_harness.v"] \
    [file join $script_dir "hysteroc_axi_lite.v"] \
    [file join $script_dir "hysteroc_zynq_top.v"] \
]

read_verilog $rtl_files
read_xdc [file join $script_dir "zynq_pynq_z2.xdc"]

synth_design \
    -top hysteroc_zynq_top \
    -part $part \
    -include_dirs [list [file join $repo_root "rtl/common"]]

write_checkpoint -force [file join $out_dir "post_synth.dcp"]
report_utilization -file [file join $out_dir "utilization_synth.rpt"]

opt_design
place_design
phys_opt_design
route_design

write_checkpoint -force [file join $out_dir "post_route.dcp"]

report_utilization               -file [file join $out_dir "utilization_route.rpt"]
report_utilization -hierarchical -file [file join $out_dir "utilization_hier.rpt"]
report_timing_summary -delay_type min_max -max_paths 10 -file [file join $out_dir "timing_summary.rpt"]
report_power                     -file [file join $out_dir "power.rpt"]
report_drc                       -file [file join $out_dir "drc.rpt"]

write_bitstream -force [file join $out_dir "hysteroc_zynq.bit"]

set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -hold]]
puts "------------------------------------------------------------------"
puts [format "ZYNQ SOC SUMMARY: WNS = %.3f ns | WHS = %.3f ns | Bitstream = %s" $wns $whs [file join $out_dir "hysteroc_zynq.bit"]]
puts "------------------------------------------------------------------"
