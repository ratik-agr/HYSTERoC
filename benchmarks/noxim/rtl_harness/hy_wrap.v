`include "hysteroc.vh"

module hy_wrap #(
    parameter XY_ONLY       = 0,
    parameter DUAL          = 1,
    parameter USE_EWMA      = 1,
    parameter [7:0] THIGH   = 8'd160,
    parameter [7:0] TLOW    = 8'd96,
    parameter [7:0] THRESH_SINGLE = 8'd128,
    parameter SWITCH_POLICY = 1,
    parameter DET_VARIANT   = 2,
    parameter ADAPT_MARGIN  = 2,
    parameter [31:0] SEED   = 32'h1
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        gen_enable,
    input  wire [15:0] rate,
    input  wire [2:0]  pattern,
    input  wire [3:0]  hot_node,
    input  wire [7:0]  hot_pct,
    input  wire [31:0] warmup,
    input  wire [31:0] measure,

    output wire        meas_done,
    output wire [31:0] meas_cycles,
    output wire [31:0] w_pkts,
    output wire [31:0] w_ej_flits,
    output wire [31:0] w_inj_flits,
    output wire [47:0] w_lat_total_sum,
    output wire [63:0] w_lat_total_sq,
    output wire [15:0] w_lat_total_max,
    output wire [47:0] w_lat_net_sum,
    output wire [63:0] w_lat_net_sq,
    output wire [15:0] w_lat_net_max,
    output wire [31:0] w_switches,
    output wire [31:0] w_pp0,
    output wire [31:0] w_pp1,
    output wire [31:0] w_pp2,
    output wire [31:0] w_pp3,
    output wire [31:0] w_blocked,
    output wire [31:0] w_adapt_cycles,
    output wire [31:0] drain_cnt,
    output wire [47:0] drain_sum,
    output wire [31:0] dropped_sum,
    output wire        bad_any,
    output wire        proto_err_any,
    output wire        alloc_err_any,
    output wire        drain_timeout,
    output wire [31:0] stall_max,
    output wire        stall_flag
);
    wire [255:0] inj_data, ej_data;
    wire [31:0]  inj_type, ej_type;
    wire [15:0]  inj_valid, inj_ready, ej_valid, ej_ready;
    wire         inject_block_req;
    wire [15:0]  inject_block_ack, src_empty;
    wire         active_mode, req_mode;
    wire [7:0]   global_congestion, global_raw;
    wire         transition_busy, network_drained;
    wire [2:0]   ctrl_state;
    wire [15:0]  router_empty;
    wire [239:0] fifo_occ_all;
    wire [127:0] ewma_all;
    wire [31:0]  cycle_cnt, tr_blocked, tr_ackwait, tr_drain;
    wire [31:0]  tot_blocked, tot_ackwait, tot_drain, transitions;
    wire [31:0]  t_block, t_ack, t_drained, t_switch, t_resume;

    wire [15:0]  inj_xfer, ej_xfer, pkt_done;
    wire [255:0] lat_total, lat_net;
    wire [15:0]  sink_err_any;
    wire [31:0]  tg_dropped [0:15];
    wire [31:0]  now;
    wire         meas_en;
    wire [31:0]  sw_total, w_to_adapt, w_to_xy, w_req_toggles, w_blk_starts;
    wire [31:0]  w_dwell_cnt, w_dwell_min, w_dwell_max;
    wire [47:0]  w_dwell_sum;
    wire [31:0]  drain_min, drain_max, blk_len_now;
    wire [31:0]  pkts_total, inj_flits_total, ej_flits_total, inflight;
    wire [31:0]  stall_cnt;

    assign ej_xfer = ej_valid & ej_ready;
    assign bad_any = |sink_err_any;

    reg [31:0] drop_acc;
    integer k;
    always @(*) begin
        drop_acc = 32'd0;
        for (k = 0; k < 16; k = k + 1)
            drop_acc = drop_acc + tg_dropped[k];
    end
    assign dropped_sum = drop_acc;

    noc_top #(
        .XY_ONLY(XY_ONLY),
        .DUAL(DUAL),
        .USE_EWMA(USE_EWMA),
        .THIGH(THIGH),
        .TLOW(TLOW),
        .THRESH_SINGLE(THRESH_SINGLE),
        .SWITCH_POLICY(SWITCH_POLICY),
        .DET_VARIANT(DET_VARIANT),
        .ADAPT_MARGIN(ADAPT_MARGIN)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .inj_data(inj_data), .inj_type(inj_type), .inj_valid(inj_valid), .inj_ready(inj_ready),
        .ej_data(ej_data), .ej_type(ej_type), .ej_valid(ej_valid), .ej_ready(ej_ready),
        .inject_block_req(inject_block_req), .inject_block_ack(inject_block_ack), .src_empty(src_empty),
        .active_mode(active_mode), .req_mode(req_mode),
        .global_congestion(global_congestion), .global_raw(global_raw),
        .transition_busy(transition_busy), .drain_timeout(drain_timeout),
        .network_drained(network_drained), .ctrl_state(ctrl_state),
        .router_empty(router_empty), .fifo_occ_all(fifo_occ_all), .ewma_all(ewma_all),
        .proto_err_any(proto_err_any), .alloc_err_any(alloc_err_any),
        .cycle_cnt(cycle_cnt), .tr_blocked(tr_blocked), .tr_ackwait(tr_ackwait), .tr_drain(tr_drain),
        .tot_blocked(tot_blocked), .tot_ackwait(tot_ackwait), .tot_drain(tot_drain),
        .transitions(transitions), .t_block(t_block), .t_ack(t_ack), .t_drained(t_drained),
        .t_switch(t_switch), .t_resume(t_resume)
    );

    genvar n;
    generate
        for (n = 0; n < 16; n = n + 1) begin : g_node
            traffic_generator #(
                .NODE(n[3:0]),
                .SEED(SEED),
                .QPTR_W(6)
            ) tg (
                .clk(clk), .rst_n(rst_n), .now(now),
                .gen_enable(gen_enable), .rate(rate), .pattern(pattern),
                .hot_node(hot_node), .hot_pct(hot_pct), .max_packets(32'd0),
                .inj_data(inj_data[16*n +: 16]), .inj_type(inj_type[2*n +: 2]),
                .inj_valid(inj_valid[n]), .inj_ready(inj_ready[n]),
                .inject_block_req(inject_block_req),
                .inject_block_ack(inject_block_ack[n]), .src_empty(src_empty[n]),
                .create_pulse(), .create_dst(), .create_seq(),
                .flit_accept(inj_xfer[n]),
                .created(), .dropped(tg_dropped[n]), .injected(), .q_count()
            );

            packet_sink #(
                .NODE(n[3:0]),
                .SEED(SEED)
            ) sk (
                .clk(clk), .rst_n(rst_n), .now(now),
                .ready_thresh(8'hFF),
                .ej_data(ej_data[16*n +: 16]), .ej_type(ej_type[2*n +: 2]),
                .ej_valid(ej_valid[n]), .ej_ready(ej_ready[n]),
                .pkt_done(pkt_done[n]),
                .pkt_src(), .pkt_pid(),
                .pkt_lat_total(lat_total[16*n +: 16]),
                .pkt_lat_net(lat_net[16*n +: 16]),
                .pkts_ok(), .flits(),
                .err_dest_cnt(), .err_order_cnt(), .err_integ_cnt(),
                .err_any(sink_err_any[n])
            );
        end
    endgenerate

    performance_monitor pm (
        .clk(clk), .rst_n(rst_n),
        .warmup(warmup), .measure(measure),
        .active_mode(active_mode), .req_mode(req_mode), .inject_block_req(inject_block_req),
        .inj_xfer(inj_xfer), .ej_xfer(ej_xfer), .pkt_done(pkt_done),
        .lat_total(lat_total), .lat_net(lat_net),
        .now(now), .meas_en(meas_en), .meas_done(meas_done), .meas_cycles(meas_cycles),
        .sw_total(sw_total), .w_switches(w_switches), .w_to_adapt(w_to_adapt), .w_to_xy(w_to_xy),
        .w_req_toggles(w_req_toggles), .w_blk_starts(w_blk_starts),
        .w_pp0(w_pp0), .w_pp1(w_pp1), .w_pp2(w_pp2), .w_pp3(w_pp3),
        .w_dwell_cnt(w_dwell_cnt), .w_dwell_sum(w_dwell_sum), .w_dwell_min(w_dwell_min), .w_dwell_max(w_dwell_max),
        .w_adapt_cycles(w_adapt_cycles),
        .w_blocked(w_blocked), .drain_cnt(drain_cnt), .drain_sum(drain_sum),
        .drain_min(drain_min), .drain_max(drain_max), .blk_len_now(blk_len_now),
        .w_pkts(w_pkts), .w_lat_total_sum(w_lat_total_sum), .w_lat_total_sq(w_lat_total_sq),
        .w_lat_total_max(w_lat_total_max), .w_lat_net_sum(w_lat_net_sum), .w_lat_net_sq(w_lat_net_sq),
        .w_lat_net_max(w_lat_net_max), .w_inj_flits(w_inj_flits), .w_ej_flits(w_ej_flits),
        .pkts_total(pkts_total), .inj_flits_total(inj_flits_total), .ej_flits_total(ej_flits_total),
        .inflight(inflight), .stall_cnt(stall_cnt), .stall_max(stall_max), .stall_flag(stall_flag)
    );
endmodule
