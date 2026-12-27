`include "hysteroc.vh"

module hy_trace_wrap #(
    parameter [31:0] SEED = 32'h1
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        gen_enable,
    input  wire [15:0] rate,
    input  wire [2:0]  pattern,
    output wire [7:0]  global_raw,
    output wire [7:0]  global_congestion,
    output wire        req_mode,
    output wire        active_mode,
    output wire [15:0] ej_xfer_vec,
    output wire [15:0] pkt_done_vec
);
    wire [255:0] inj_data, ej_data;
    wire [31:0]  inj_type, ej_type;
    wire [15:0]  inj_valid, inj_ready, ej_valid, ej_ready;
    wire         inject_block_req;
    wire [15:0]  inject_block_ack, src_empty;
    wire [31:0]  now;

    assign ej_xfer_vec = ej_valid & ej_ready;

    noc_top #(
        .XY_ONLY(0), .DUAL(1), .USE_EWMA(1),
        .THIGH(8'd160), .TLOW(8'd96),
        .SWITCH_POLICY(1), .DET_VARIANT(2), .ADAPT_MARGIN(2)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .inj_data(inj_data), .inj_type(inj_type), .inj_valid(inj_valid), .inj_ready(inj_ready),
        .ej_data(ej_data), .ej_type(ej_type), .ej_valid(ej_valid), .ej_ready(ej_ready),
        .inject_block_req(inject_block_req), .inject_block_ack(inject_block_ack), .src_empty(src_empty),
        .active_mode(active_mode), .req_mode(req_mode),
        .global_congestion(global_congestion), .global_raw(global_raw),
        .transition_busy(), .drain_timeout(), .network_drained(), .ctrl_state(),
        .router_empty(), .fifo_occ_all(), .ewma_all(), .proto_err_any(), .alloc_err_any(),
        .cycle_cnt(), .tr_blocked(), .tr_ackwait(), .tr_drain(),
        .tot_blocked(), .tot_ackwait(), .tot_drain(), .transitions(),
        .t_block(), .t_ack(), .t_drained(), .t_switch(), .t_resume()
    );

    genvar n;
    generate
        for (n = 0; n < 16; n = n + 1) begin : g_node
            traffic_generator #(.NODE(n[3:0]), .SEED(SEED), .QPTR_W(6)) tg (
                .clk(clk), .rst_n(rst_n), .now(now),
                .gen_enable(gen_enable), .rate(rate), .pattern(pattern),
                .hot_node(4'd5), .hot_pct(8'd64), .max_packets(32'd0),
                .inj_data(inj_data[16*n +: 16]), .inj_type(inj_type[2*n +: 2]),
                .inj_valid(inj_valid[n]), .inj_ready(inj_ready[n]),
                .inject_block_req(inject_block_req),
                .inject_block_ack(inject_block_ack[n]), .src_empty(src_empty[n]),
                .create_pulse(), .create_dst(), .create_seq(), .flit_accept(),
                .created(), .dropped(), .injected(), .q_count()
            );
            packet_sink #(.NODE(n[3:0]), .SEED(SEED)) sk (
                .clk(clk), .rst_n(rst_n), .now(now), .ready_thresh(8'hFF),
                .ej_data(ej_data[16*n +: 16]), .ej_type(ej_type[2*n +: 2]),
                .ej_valid(ej_valid[n]), .ej_ready(ej_ready[n]),
                .pkt_done(pkt_done_vec[n]), .pkt_src(), .pkt_pid(),
                .pkt_lat_total(), .pkt_lat_net(), .pkts_ok(), .flits(),
                .err_dest_cnt(), .err_order_cnt(), .err_integ_cnt(), .err_any()
            );
        end
    endgenerate

    performance_monitor pm (
        .clk(clk), .rst_n(rst_n), .warmup(32'd0), .measure(32'd10000),
        .active_mode(active_mode), .req_mode(req_mode), .inject_block_req(inject_block_req),
        .inj_xfer(16'd0), .ej_xfer(ej_xfer_vec), .pkt_done(pkt_done_vec),
        .lat_total(256'd0), .lat_net(256'd0),
        .now(now), .meas_en(), .meas_done(), .meas_cycles(),
        .sw_total(), .w_switches(), .w_to_adapt(), .w_to_xy(), .w_req_toggles(), .w_blk_starts(),
        .w_pp0(), .w_pp1(), .w_pp2(), .w_pp3(),
        .w_dwell_cnt(), .w_dwell_sum(), .w_dwell_min(), .w_dwell_max(), .w_adapt_cycles(),
        .w_blocked(), .drain_cnt(), .drain_sum(), .drain_min(), .drain_max(), .blk_len_now(),
        .w_pkts(), .w_lat_total_sum(), .w_lat_total_sq(), .w_lat_total_max(),
        .w_lat_net_sum(), .w_lat_net_sq(), .w_lat_net_max(), .w_inj_flits(), .w_ej_flits(),
        .pkts_total(), .inj_flits_total(), .ej_flits_total(), .inflight(),
        .stall_cnt(), .stall_max(), .stall_flag()
    );
endmodule
