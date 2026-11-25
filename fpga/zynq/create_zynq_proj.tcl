# =============================================================================
# create_zynq_proj.tcl : Create a Vivado GUI project (.xpr) for Zynq-7000 SoC
#
# Usage:
#   vivado -mode batch -nojournal -nolog -source fpga/zynq/create_zynq_proj.tcl
# Open in GUI:
#   vivado fpga/vivado_zynq/hysteroc_zynq.xpr
# =============================================================================

set script_dir [file dirname [file normalize [info script]]]
set repo_root  [file normalize [file join $script_dir ".." ".."]]
set part       "xc7z020clg400-1"
set proj_dir   [file join $repo_root "fpga" "vivado_zynq"]

create_project -force hysteroc_zynq $proj_dir -part $part

set rtl_files [list \
    [file join $repo_root "rtl/common/hysteroc.vh"] \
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

add_files -norecurse $rtl_files
set_property include_dirs [list [file join $repo_root "rtl/common"]] [current_fileset]
set_property top hysteroc_zynq_top [current_fileset]
update_compile_order -fileset sources_1

add_files -fileset constrs_1 -norecurse [file join $script_dir "zynq_pynq_z2.xdc"]

close_project
puts "Created Vivado GUI project: [file join $proj_dir hysteroc_zynq.xpr]"
