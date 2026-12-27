// =============================================================================
// noc_top_ooc_wrap.v : Synthesis-only isolated OOC wrapper for noc_top
//
// Purpose:
//   Disconnects all status/debug output ports (ewma_all, global_congestion,
//   global_raw, network_drained, fifo_occ_all, router_empty, ctrl_state,
//   proto_err_any, alloc_err_any, and transition statistics) so Vivado can
//   prune unused control-plane logic per configuration during Out-of-Context
//   synthesis:
//     - p0_xy_only     : prunes all 16 EWMA filters, both max trees, hysteresis,
//                        drain detector, transition controller, and OE logic
//     - p4_conv_hybrid : prunes all 16 EWMA filters and EWMA max tree
//     - p1_hysteroc    : prunes raw max tree
//     - p1p_nodrain_v6 : prunes raw max tree, drain detector, and drain FSM
//
// Does NOT modify rtl/top/noc_top.v.
// Verilog-2001.
// =============================================================================
`include "hysteroc.vh"

module noc_top_ooc_wrap #(
    parameter       XY_ONLY                  = 0,
    parameter       DUAL                     = 1,
    parameter       USE_EWMA                 = 1,
    parameter [7:0] THIGH                    = `HY_THIGH_DEFAULT,
    parameter [7:0] TLOW                     = `HY_TLOW_DEFAULT,
    parameter [7:0] THRESH_SINGLE            = `HY_BASE_THRESH,
    parameter       SAMPLE_PERIOD            = `HY_SAMPLE_PERIOD_DEFAULT,
    parameter       WATCHDOG_LIMIT_CYCLES    = `HY_WATCHDOG_LIMIT_DEFAULT,
    parameter       POST_RESUME_MASK_CYCLES  = `HY_POST_RESUME_MASK_DEFAULT,
    parameter       ENABLE_STATS             = 0,
    parameter       DRAIN_CONFIRM            = 2,
    parameter       ADAPT_MARGIN             = 2,
    parameter       DET_VARIANT              = 2,
    parameter       SWITCH_POLICY            = 1
) (
    input  wire          clk,
    input  wire          rst_n,

    // local injection (source -> router)
    input  wire [255:0]  inj_data,
    input  wire [31:0]   inj_type,
    input  wire [15:0]   inj_valid,
    output wire [15:0]   inj_ready,

    // local ejection (router -> sink)
    output wire [255:0]  ej_data,
    output wire [31:0]   ej_type,
    output wire [15:0]   ej_valid,
    input  wire [15:0]   ej_ready,

    // transition protocol with the sources (pruned when SWITCH_POLICY=1 or XY_ONLY=1)
    output wire          inject_block_req,
    input  wire [15:0]   inject_block_ack,
    input  wire [15:0]   src_empty
);

    noc_top #(
        .XY_ONLY                 (XY_ONLY),
        .DUAL                    (DUAL),
        .USE_EWMA                (USE_EWMA),
        .THIGH                   (THIGH),
        .TLOW                    (TLOW),
        .THRESH_SINGLE           (THRESH_SINGLE),
        .SAMPLE_PERIOD           (SAMPLE_PERIOD),
        .WATCHDOG_LIMIT_CYCLES   (WATCHDOG_LIMIT_CYCLES),
        .POST_RESUME_MASK_CYCLES (POST_RESUME_MASK_CYCLES),
        .ENABLE_STATS            (ENABLE_STATS),
        .DRAIN_CONFIRM           (DRAIN_CONFIRM),
        .ADAPT_MARGIN            (ADAPT_MARGIN),
        .DET_VARIANT             (DET_VARIANT),
        .SWITCH_POLICY           (SWITCH_POLICY)
    ) u_dut (
        .clk               (clk),
        .rst_n             (rst_n),
        .inj_data          (inj_data),
        .inj_type          (inj_type),
        .inj_valid         (inj_valid),
        .inj_ready         (inj_ready),
        .ej_data           (ej_data),
        .ej_type           (ej_type),
        .ej_valid          (ej_valid),
        .ej_ready          (ej_ready),
        .inject_block_req  (inject_block_req),
        .inject_block_ack  (inject_block_ack),
        .src_empty         (src_empty),
        // Debug / status / statistics outputs intentionally left unconnected
        // so Vivado removes unused logic during isolated OOC synthesis.
        .active_mode       (),
        .req_mode          (),
        .global_congestion (),
        .global_raw        (),
        .transition_busy   (),
        .drain_timeout     (),
        .network_drained   (),
        .ctrl_state        (),
        .router_empty      (),
        .fifo_occ_all      (),
        .ewma_all          (),
        .proto_err_any     (),
        .alloc_err_any     (),
        .cycle_cnt         (),
        .tr_blocked        (),
        .tr_ackwait        (),
        .tr_drain          (),
        .tot_blocked       (),
        .tot_ackwait       (),
        .tot_drain         (),
        .transitions       (),
        .t_block           (),
        .t_ack             (),
        .t_drained         (),
        .t_switch          (),
        .t_resume          ()
    );

endmodule
