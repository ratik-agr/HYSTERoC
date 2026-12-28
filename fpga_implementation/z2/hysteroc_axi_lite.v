// =============================================================================
// hysteroc_axi_lite.v : AXI4-Lite slave wrapper around HYSTERoC for PYNQ-Z2
//
// Instantiates:
//   - noc_top (4x4 mesh + hysteresis controller)
//   - 16 x traffic_generator (on-chip packet sources)
//   - 16 x packet_sink (on-chip packet sinks with integrity checking)
//   - fpga_perf_monitor (pipelined FPGA performance & switching counters)
//
// Register map (byte addresses, 32-bit aligned):
//   0x00 RW  CTRL            [0]=run_enable, [1]=soft_reset
//   0x04 RW  TRAFFIC_CFG     [15:0]=rate, [18:16]=pattern, [23:20]=hot_node, [31:24]=hot_pct
//   0x08 RW  SINK_CFG        [7:0]=ready_thresh (0xFF = always ready)
//   0x0C RW  MAX_PACKETS     [31:0]=max_packets per node (0 = unlimited)
//   0x10 RW  WARMUP          [31:0]=warmup cycles
//   0x14 RW  MEASURE         [31:0]=measure cycles
//   0x18 RO  MAGIC_VER       32'h4859_5336 ("HYS6")
//   0x1C RO  CFG_INFO        Compile-time noc_top parameter summary
//   0x20 RO  STATUS          meas_done, meas_en, modes, errors, global congestion
//   0x24 RO  NOW             now[31:0]
//   0x28 RO  MEAS_CYCLES     meas_cycles[31:0]
//   0x2C RO  SW_TOTAL        sw_total[31:0]
//   0x30 RO  W_SWITCHES      w_switches[31:0]
//   0x34 RO  W_TO_ADAPT      w_to_adapt[31:0]
//   0x38 RO  W_TO_XY         w_to_xy[31:0]
//   0x3C RO  W_REQ_TOGGLES   w_req_toggles[31:0]
//   0x40 RO  W_BLK_STARTS    w_blk_starts[31:0]
//   0x44 RO  W_PP0           w_pp0[31:0] (<=50)
//   0x48 RO  W_PP1           w_pp1[31:0] (<=100)
//   0x4C RO  W_PP2           w_pp2[31:0] (<=200)
//   0x50 RO  W_PP3           w_pp3[31:0] (<=400)
//   0x54 RO  W_DWELL_CNT     w_dwell_cnt[31:0]
//   0x58 RO  W_DWELL_SUM_LO  w_dwell_sum[31:0]
//   0x5C RO  W_DWELL_SUM_HI  {16'd0, w_dwell_sum[47:32]}
//   0x60 RO  W_DWELL_MIN     w_dwell_min[31:0]
//   0x64 RO  W_DWELL_MAX     w_dwell_max[31:0]
//   0x68 RO  W_ADAPT_CYCLES  w_adapt_cycles[31:0]
//   0x6C RO  W_BLOCKED       w_blocked[31:0]
//   0x70 RO  DRAIN_CNT       drain_cnt[31:0]
//   0x74 RO  DRAIN_SUM_LO    drain_sum[31:0]
//   0x78 RO  DRAIN_SUM_HI    {16'd0, drain_sum[47:32]}
//   0x7C RO  DRAIN_MIN       drain_min[31:0]
//   0x80 RO  DRAIN_MAX       drain_max[31:0]
//   0x84 RO  W_PKTS          w_pkts[31:0]
//   0x88 RO  W_LAT_TOT_LO    w_lat_total_sum[31:0]
//   0x8C RO  W_LAT_TOT_HI    {16'd0, w_lat_total_sum[47:32]}
//   0x90 RO  W_LAT_NET_LO    w_lat_net_sum[31:0]
//   0x94 RO  W_LAT_NET_HI    {16'd0, w_lat_net_sum[47:32]}
//   0x98 RO  W_LAT_MAX       {w_lat_net_max[15:0], w_lat_total_max[15:0]}
//   0x9C RO  W_INJ_FLITS     w_inj_flits[31:0]
//   0xA0 RO  W_EJ_FLITS      w_ej_flits[31:0]
//   0xA4 RO  PKTS_TOTAL      pkts_total[31:0]
//   0xA8 RO  INFLIGHT        inflight[31:0]
//   0xAC RO  STALL_MAX       stall_max[31:0]
//   0xB0 RO  DROPPED_TOTAL   sum of dropped packets across all 16 generators
//   0xB4 RO  THRESH_INFO     {8'd0, THIGH[7:0], TLOW[7:0], THRESH_SINGLE[7:0]}
//   0xB8 RW  BTN_STATUS      [3:0]=debounced btn level (RO), [11:8]=press sticky latch (W1C)
//
// Verilog-2001.
// =============================================================================
`include "hysteroc.vh"

module hysteroc_axi_lite #(
    parameter       XY_ONLY                  = 0,
    parameter       DUAL                     = 1,
    parameter       USE_EWMA                 = 1,
    parameter [7:0] THIGH                    = `HY_THIGH_DEFAULT,
    parameter [7:0] TLOW                     = `HY_TLOW_DEFAULT,
    parameter [7:0] THRESH_SINGLE            = `HY_BASE_THRESH,
    parameter       SAMPLE_PERIOD            = `HY_SAMPLE_PERIOD_DEFAULT,
    parameter       WATCHDOG_LIMIT_CYCLES    = `HY_WATCHDOG_LIMIT_DEFAULT,
    parameter       POST_RESUME_MASK_CYCLES  = `HY_POST_RESUME_MASK_DEFAULT,
    parameter       ENABLE_STATS             = 1,
    parameter       DRAIN_CONFIRM            = 2,
    parameter       ADAPT_MARGIN             = 2,
    parameter       DET_VARIANT              = 2,
    parameter       SWITCH_POLICY            = 1,
    parameter       DEBOUNCE_BITS            = 20
) (
    // AXI4-Lite Slave interface
    input  wire        s_axi_aclk,
    input  wire        s_axi_aresetn,

    input  wire [7:0]  s_axi_awaddr,
    input  wire [2:0]  s_axi_awprot,
    input  wire        s_axi_awvalid,
    output wire        s_axi_awready,

    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output wire        s_axi_wready,

    output wire [1:0]  s_axi_bresp,
    output wire        s_axi_bvalid,
    input  wire        s_axi_bready,

    input  wire [7:0]  s_axi_araddr,
    input  wire [2:0]  s_axi_arprot,
    input  wire        s_axi_arvalid,
    output wire        s_axi_arready,

    output wire [31:0] s_axi_rdata,
    output wire [1:0]  s_axi_rresp,
    output wire        s_axi_rvalid,
    input  wire        s_axi_rready,

    // Board pushbuttons (active-high) and status LEDs
    input  wire [3:0]  btn,
    output wire [3:0]  led
);

    // ------------------------------------------------------------------
    // AXI4-Lite protocol handling
    // ------------------------------------------------------------------
    reg        axi_awready;
    reg [7:0]  axi_awaddr;
    reg        axi_wready;
    reg        axi_bvalid;
    reg        axi_arready;
    reg [7:0]  axi_araddr;
    reg        axi_rvalid;
    reg [31:0] axi_rdata;
    reg        aw_en;

    assign s_axi_awready = axi_awready;
    assign s_axi_wready  = axi_wready;
    assign s_axi_bresp   = 2'b00;
    assign s_axi_bvalid  = axi_bvalid;
    assign s_axi_arready = axi_arready;
    assign s_axi_rdata   = axi_rdata;
    assign s_axi_rresp   = 2'b00;
    assign s_axi_rvalid  = axi_rvalid;

    // Control registers
    reg        reg_run_enable;
    reg        reg_soft_reset;
    reg [15:0] reg_rate;
    reg [2:0]  reg_pattern;
    reg [3:0]  reg_hot_node;
    reg [7:0]  reg_hot_pct;
    reg [7:0]  reg_ready_thresh;
    reg [31:0] reg_max_packets;
    reg [31:0] reg_warmup;
    reg [31:0] reg_measure;

    wire slv_reg_wren = axi_wready && s_axi_wvalid && axi_awready && s_axi_awvalid;
    wire slv_reg_rden = axi_arready && s_axi_arvalid && ~axi_rvalid;

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            axi_awready <= 1'b0;
            axi_awaddr  <= 8'd0;
            axi_wready  <= 1'b0;
            axi_bvalid  <= 1'b0;
            axi_arready <= 1'b0;
            axi_araddr  <= 8'd0;
            axi_rvalid  <= 1'b0;
            aw_en       <= 1'b1;
        end else begin
            // Write address handshake
            if (~axi_awready && s_axi_awvalid && s_axi_wvalid && aw_en) begin
                axi_awready <= 1'b1;
                axi_awaddr  <= s_axi_awaddr;
                aw_en       <= 1'b0;
            end else if (s_axi_bready && axi_bvalid) begin
                aw_en       <= 1'b1;
                axi_awready <= 1'b0;
            end else begin
                axi_awready <= 1'b0;
            end

            // Write data handshake
            if (~axi_wready && s_axi_wvalid && s_axi_awvalid && aw_en) begin
                axi_wready <= 1'b1;
            end else begin
                axi_wready <= 1'b0;
            end

            // Write response
            if (slv_reg_wren && ~axi_bvalid) begin
                axi_bvalid <= 1'b1;
            end else if (s_axi_bready && axi_bvalid) begin
                axi_bvalid <= 1'b0;
            end

            // Read address handshake
            if (~axi_arready && s_axi_arvalid) begin
                axi_arready <= 1'b1;
                axi_araddr  <= s_axi_araddr;
            end else begin
                axi_arready <= 1'b0;
            end

            // Read valid
            if (slv_reg_rden) begin
                axi_rvalid <= 1'b1;
            end else if (axi_rvalid && s_axi_rready) begin
                axi_rvalid <= 1'b0;
            end
        end
    end

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            reg_run_enable   <= 1'b0;
            reg_soft_reset   <= 1'b0;
            reg_rate         <= 16'd4096;  // 0.25 flits/node/cycle
            reg_pattern      <= 3'd0;      // UNIFORM
            reg_hot_node     <= 4'd0;
            reg_hot_pct      <= 8'd64;     // 25%
            reg_ready_thresh <= 8'hFF;     // always ready
            reg_max_packets  <= 32'd0;     // unlimited
            reg_warmup       <= 32'd1000;
            reg_measure      <= 32'd20000;
        end else if (slv_reg_wren) begin
            case (axi_awaddr[7:2])
                6'h00: begin
                    if (s_axi_wstrb[0]) begin
                        reg_run_enable <= s_axi_wdata[0];
                        reg_soft_reset <= s_axi_wdata[1];
                    end
                end
                6'h01: begin
                    if (s_axi_wstrb[0]) reg_rate[7:0]   <= s_axi_wdata[7:0];
                    if (s_axi_wstrb[1]) reg_rate[15:8]  <= s_axi_wdata[15:8];
                    if (s_axi_wstrb[2]) begin
                        reg_pattern  <= s_axi_wdata[18:16];
                        reg_hot_node <= s_axi_wdata[23:20];
                    end
                    if (s_axi_wstrb[3]) reg_hot_pct <= s_axi_wdata[31:24];
                end
                6'h02: begin
                    if (s_axi_wstrb[0]) reg_ready_thresh <= s_axi_wdata[7:0];
                end
                6'h03: begin
                    if (s_axi_wstrb[0]) reg_max_packets[7:0]   <= s_axi_wdata[7:0];
                    if (s_axi_wstrb[1]) reg_max_packets[15:8]  <= s_axi_wdata[15:8];
                    if (s_axi_wstrb[2]) reg_max_packets[23:16] <= s_axi_wdata[23:16];
                    if (s_axi_wstrb[3]) reg_max_packets[31:24] <= s_axi_wdata[31:24];
                end
                6'h04: begin
                    if (s_axi_wstrb[0]) reg_warmup[7:0]   <= s_axi_wdata[7:0];
                    if (s_axi_wstrb[1]) reg_warmup[15:8]  <= s_axi_wdata[15:8];
                    if (s_axi_wstrb[2]) reg_warmup[23:16] <= s_axi_wdata[23:16];
                    if (s_axi_wstrb[3]) reg_warmup[31:24] <= s_axi_wdata[31:24];
                end
                6'h05: begin
                    if (s_axi_wstrb[0]) reg_measure[7:0]   <= s_axi_wdata[7:0];
                    if (s_axi_wstrb[1]) reg_measure[15:8]  <= s_axi_wdata[15:8];
                    if (s_axi_wstrb[2]) reg_measure[23:16] <= s_axi_wdata[23:16];
                    if (s_axi_wstrb[3]) reg_measure[31:24] <= s_axi_wdata[31:24];
                end
                default: ;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // Pushbutton synchronizer, debounce, and rising-edge sticky latch
    // Clocked on s_axi_aresetn so soft_reset never drops a button press.
    // ------------------------------------------------------------------
    reg [3:0] btn_sync0, btn_sync1;
    reg [3:0] btn_deb, btn_deb_q;
    reg [3:0] btn_latched;
    reg [DEBOUNCE_BITS-1:0] btn_cnt [0:3];
    integer bi;

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            btn_sync0   <= 4'b0000;
            btn_sync1   <= 4'b0000;
            btn_deb     <= 4'b0000;
            btn_deb_q   <= 4'b0000;
            btn_latched <= 4'b0000;
            for (bi = 0; bi < 4; bi = bi + 1) begin
                btn_cnt[bi] <= {DEBOUNCE_BITS{1'b0}};
            end
        end else begin
            btn_sync0 <= btn;
            btn_sync1 <= btn_sync0;
            btn_deb_q <= btn_deb;
            for (bi = 0; bi < 4; bi = bi + 1) begin
                if (btn_sync1[bi] == btn_deb[bi]) begin
                    btn_cnt[bi] <= {DEBOUNCE_BITS{1'b0}};
                end else if (&btn_cnt[bi]) begin
                    btn_deb[bi] <= btn_sync1[bi];
                    btn_cnt[bi] <= {DEBOUNCE_BITS{1'b0}};
                end else begin
                    btn_cnt[bi] <= btn_cnt[bi] + 1'b1;
                end

                if (btn_deb[bi] && !btn_deb_q[bi]) begin
                    btn_latched[bi] <= 1'b1;
                end else if (slv_reg_wren && (axi_awaddr[7:2] == 6'h2E) && s_axi_wstrb[1] && s_axi_wdata[8 + bi]) begin
                    btn_latched[bi] <= 1'b0;
                end
            end
        end
    end

    // ------------------------------------------------------------------
    // DUT + Traffic Generators + Packet Sinks + FPGA Monitor
    // ------------------------------------------------------------------
    wire clk   = s_axi_aclk;
    wire rst_n = s_axi_aresetn & ~reg_soft_reset;

    wire [255:0] inj_data, ej_data;
    wire [31:0]  inj_type, ej_type;
    wire [15:0]  inj_valid, inj_ready, ej_valid, ej_ready;
    wire         inject_block_req;
    wire [15:0]  inject_block_ack, src_empty;

    wire         active_mode, req_mode;
    wire [7:0]   global_congestion, global_raw;
    wire         transition_busy, drain_timeout, network_drained;
    wire [2:0]   ctrl_state;
    wire [15:0]  router_empty;
    wire [239:0] fifo_occ_all;
    wire [127:0] ewma_all;
    wire         proto_err_any, alloc_err_any;

    wire [31:0]  cycle_cnt, tr_blocked, tr_ackwait, tr_drain;
    wire [31:0]  tot_blocked, tot_ackwait, tot_drain, transitions;
    wire [31:0]  t_block, t_ack, t_drained, t_switch, t_resume;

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
    ) u_noc (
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
        .active_mode       (active_mode),
        .req_mode          (req_mode),
        .global_congestion (global_congestion),
        .global_raw        (global_raw),
        .transition_busy   (transition_busy),
        .drain_timeout     (drain_timeout),
        .network_drained   (network_drained),
        .ctrl_state        (ctrl_state),
        .router_empty      (router_empty),
        .fifo_occ_all      (fifo_occ_all),
        .ewma_all          (ewma_all),
        .proto_err_any     (proto_err_any),
        .alloc_err_any     (alloc_err_any),
        .cycle_cnt         (cycle_cnt),
        .tr_blocked        (tr_blocked),
        .tr_ackwait        (tr_ackwait),
        .tr_drain          (tr_drain),
        .tot_blocked       (tot_blocked),
        .tot_ackwait       (tot_ackwait),
        .tot_drain         (tot_drain),
        .transitions       (transitions),
        .t_block           (t_block),
        .t_ack             (t_ack),
        .t_drained         (t_drained),
        .t_switch          (t_switch),
        .t_resume          (t_resume)
    );

    wire [31:0]  now;
    wire [15:0]  flit_accept;
    wire [15:0]  pkt_done;
    wire [255:0] lat_total, lat_net;
    wire [15:0]  sink_err;
    wire [16*32-1:0] gen_dropped;

    genvar gn;
    generate
        for (gn = 0; gn < 16; gn = gn + 1) begin : g_node
            wire        unused_create_pulse;
            wire [3:0]  unused_create_dst;
            wire [7:0]  unused_create_seq;
            wire [31:0] unused_created, unused_injected;
            wire [2:0]  unused_q_count;

            traffic_generator #(
                .NODE (gn[3:0]),
                .SEED (32'h1357_2468 + gn)
            ) u_gen (
                .clk              (clk),
                .rst_n            (rst_n),
                .now              (now),
                .gen_enable       (reg_run_enable),
                .rate             (reg_rate),
                .pattern          (reg_pattern),
                .hot_node         (reg_hot_node),
                .hot_pct          (reg_hot_pct),
                .max_packets      (reg_max_packets),
                .inj_data         (inj_data[16*gn +: 16]),
                .inj_type         (inj_type[2*gn +: 2]),
                .inj_valid        (inj_valid[gn]),
                .inj_ready        (inj_ready[gn]),
                .inject_block_req (inject_block_req),
                .inject_block_ack (inject_block_ack[gn]),
                .src_empty        (src_empty[gn]),
                .create_pulse     (unused_create_pulse),
                .create_dst       (unused_create_dst),
                .create_seq       (unused_create_seq),
                .flit_accept      (flit_accept[gn]),
                .created          (unused_created),
                .dropped          (gen_dropped[32*gn +: 32]),
                .injected         (unused_injected),
                .q_count          (unused_q_count)
            );

            wire [3:0]  unused_pkt_src;
            wire [7:0]  unused_pkt_pid;
            wire [31:0] unused_pkts_ok, unused_flits;
            wire [15:0] unused_ed, unused_eo, unused_ei;

            packet_sink #(
                .NODE (gn[3:0]),
                .SEED (32'h2468_1357 + gn)
            ) u_sink (
                .clk           (clk),
                .rst_n         (rst_n),
                .now           (now),
                .ready_thresh  (reg_ready_thresh),
                .ej_data       (ej_data[16*gn +: 16]),
                .ej_type       (ej_type[2*gn +: 2]),
                .ej_valid      (ej_valid[gn]),
                .ej_ready      (ej_ready[gn]),
                .pkt_done      (pkt_done[gn]),
                .pkt_src       (unused_pkt_src),
                .pkt_pid       (unused_pkt_pid),
                .pkt_lat_total (lat_total[16*gn +: 16]),
                .pkt_lat_net   (lat_net[16*gn +: 16]),
                .pkts_ok       (unused_pkts_ok),
                .flits         (unused_flits),
                .err_dest_cnt  (unused_ed),
                .err_order_cnt (unused_eo),
                .err_integ_cnt (unused_ei),
                .err_any       (sink_err[gn])
            );
        end
    endgenerate

    wire [15:0] ej_xfer = ej_valid & ej_ready;
    wire        sink_err_any = |sink_err;

    // Registered sum of dropped packets across 16 generators
    reg [31:0] dropped_total;
    integer dn;
    reg [31:0] d_sum;
    always @(*) begin
        d_sum = 32'd0;
        for (dn = 0; dn < 16; dn = dn + 1)
            d_sum = d_sum + gen_dropped[32*dn +: 32];
    end
    always @(posedge clk) begin
        if (!rst_n) dropped_total <= 32'd0;
        else        dropped_total <= d_sum;
    end

    wire        meas_en, meas_done, stall_flag;
    wire [31:0] meas_cycles, sw_total, w_switches, w_to_adapt, w_to_xy;
    wire [31:0] w_req_toggles, w_blk_starts, w_pp0, w_pp1, w_pp2, w_pp3;
    wire [31:0] w_dwell_cnt, w_dwell_min, w_dwell_max, w_adapt_cycles;
    wire [47:0] w_dwell_sum;
    wire [31:0] w_blocked, drain_cnt, drain_min, drain_max, blk_len_now;
    wire [47:0] drain_sum;
    wire [31:0] w_pkts, w_inj_flits, w_ej_flits, pkts_total, inflight;
    wire [31:0] inj_flits_total, ej_flits_total, stall_cnt, stall_max;
    wire [47:0] w_lat_total_sum, w_lat_net_sum;
    wire [15:0] w_lat_total_max, w_lat_net_max;

    fpga_perf_monitor u_mon (
        .clk             (clk),
        .rst_n           (rst_n),
        .warmup          (reg_warmup),
        .measure         (reg_measure),
        .active_mode     (active_mode),
        .req_mode        (req_mode),
        .inject_block_req(inject_block_req),
        .inj_xfer        (flit_accept),
        .ej_xfer         (ej_xfer),
        .pkt_done        (pkt_done),
        .lat_total       (lat_total),
        .lat_net         (lat_net),
        .now             (now),
        .meas_en         (meas_en),
        .meas_done       (meas_done),
        .meas_cycles     (meas_cycles),
        .sw_total        (sw_total),
        .w_switches      (w_switches),
        .w_to_adapt      (w_to_adapt),
        .w_to_xy         (w_to_xy),
        .w_req_toggles   (w_req_toggles),
        .w_blk_starts    (w_blk_starts),
        .w_pp0           (w_pp0),
        .w_pp1           (w_pp1),
        .w_pp2           (w_pp2),
        .w_pp3           (w_pp3),
        .w_dwell_cnt     (w_dwell_cnt),
        .w_dwell_sum     (w_dwell_sum),
        .w_dwell_min     (w_dwell_min),
        .w_dwell_max     (w_dwell_max),
        .w_adapt_cycles  (w_adapt_cycles),
        .w_blocked       (w_blocked),
        .drain_cnt       (drain_cnt),
        .drain_sum       (drain_sum),
        .drain_min       (drain_min),
        .drain_max       (drain_max),
        .blk_len_now     (blk_len_now),
        .w_pkts          (w_pkts),
        .w_lat_total_sum (w_lat_total_sum),
        .w_lat_total_max (w_lat_total_max),
        .w_lat_net_sum   (w_lat_net_sum),
        .w_lat_net_max   (w_lat_net_max),
        .w_inj_flits     (w_inj_flits),
        .w_ej_flits      (w_ej_flits),
        .pkts_total      (pkts_total),
        .inj_flits_total (inj_flits_total),
        .ej_flits_total  (ej_flits_total),
        .inflight        (inflight),
        .stall_cnt       (stall_cnt),
        .stall_max       (stall_max),
        .stall_flag      (stall_flag)
    );

    // ------------------------------------------------------------------
    // AXI4-Lite Read Mux
    // ------------------------------------------------------------------
    wire [31:0] cfg_info = {
        23'd0,
        ENABLE_STATS[0],
        ADAPT_MARGIN[1:0],
        DET_VARIANT[1:0],
        SWITCH_POLICY[0],
        USE_EWMA[0],
        DUAL[0],
        XY_ONLY[0]
    };

    wire [31:0] thresh_info = {
        8'd0,
        THIGH[7:0],
        TLOW[7:0],
        THRESH_SINGLE[7:0]
    };

    // Register global_congestion / global_raw for AXI status readout so the
    // AXI read mux never extends the noc_top max16 combinational path.
    reg [7:0] global_congestion_q, global_raw_q;
    always @(posedge clk) begin
        if (!rst_n) begin
            global_congestion_q <= 8'd0;
            global_raw_q        <= 8'd0;
        end else begin
            global_congestion_q <= global_congestion;
            global_raw_q        <= global_raw;
        end
    end

    wire [31:0] status_word = {
        global_raw_q,
        global_congestion_q,
        2'b00,
        ctrl_state,
        sink_err_any,
        alloc_err_any,
        proto_err_any,
        stall_flag,
        network_drained,
        drain_timeout,
        transition_busy,
        req_mode,
        active_mode,
        meas_en,
        meas_done
    };

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            axi_rdata <= 32'd0;
        end else if (slv_reg_rden) begin
            case (axi_araddr[7:2])
                6'h00: axi_rdata <= {30'd0, reg_soft_reset, reg_run_enable};
                6'h01: axi_rdata <= {reg_hot_pct, reg_hot_node, 1'b0, reg_pattern, reg_rate};
                6'h02: axi_rdata <= {24'd0, reg_ready_thresh};
                6'h03: axi_rdata <= reg_max_packets;
                6'h04: axi_rdata <= reg_warmup;
                6'h05: axi_rdata <= reg_measure;
                6'h06: axi_rdata <= 32'h4859_5336;
                6'h07: axi_rdata <= cfg_info;
                6'h08: axi_rdata <= status_word;
                6'h09: axi_rdata <= now;
                6'h0A: axi_rdata <= meas_cycles;
                6'h0B: axi_rdata <= sw_total;
                6'h0C: axi_rdata <= w_switches;
                6'h0D: axi_rdata <= w_to_adapt;
                6'h0E: axi_rdata <= w_to_xy;
                6'h0F: axi_rdata <= w_req_toggles;
                6'h10: axi_rdata <= w_blk_starts;
                6'h11: axi_rdata <= w_pp0;
                6'h12: axi_rdata <= w_pp1;
                6'h13: axi_rdata <= w_pp2;
                6'h14: axi_rdata <= w_pp3;
                6'h15: axi_rdata <= w_dwell_cnt;
                6'h16: axi_rdata <= w_dwell_sum[31:0];
                6'h17: axi_rdata <= {16'd0, w_dwell_sum[47:32]};
                6'h18: axi_rdata <= w_dwell_min;
                6'h19: axi_rdata <= w_dwell_max;
                6'h1A: axi_rdata <= w_adapt_cycles;
                6'h1B: axi_rdata <= w_blocked;
                6'h1C: axi_rdata <= drain_cnt;
                6'h1D: axi_rdata <= drain_sum[31:0];
                6'h1E: axi_rdata <= {16'd0, drain_sum[47:32]};
                6'h1F: axi_rdata <= drain_min;
                6'h20: axi_rdata <= drain_max;
                6'h21: axi_rdata <= w_pkts;
                6'h22: axi_rdata <= w_lat_total_sum[31:0];
                6'h23: axi_rdata <= {16'd0, w_lat_total_sum[47:32]};
                6'h24: axi_rdata <= w_lat_net_sum[31:0];
                6'h25: axi_rdata <= {16'd0, w_lat_net_sum[47:32]};
                6'h26: axi_rdata <= {w_lat_net_max, w_lat_total_max};
                6'h27: axi_rdata <= w_inj_flits;
                6'h28: axi_rdata <= w_ej_flits;
                6'h29: axi_rdata <= pkts_total;
                6'h2A: axi_rdata <= inflight;
                6'h2B: axi_rdata <= stall_max;
                6'h2C: axi_rdata <= dropped_total;
                6'h2D: axi_rdata <= thresh_info;
                6'h2E: axi_rdata <= {20'd0, btn_latched, 4'd0, btn_deb};
                default: axi_rdata <= 32'd0;
            endcase
        end
    end

    // LEDs: [0]=active_mode, [1]=meas_done, [2]=meas_en, [3]=any error
    assign led[0] = active_mode;
    assign led[1] = meas_done;
    assign led[2] = meas_en;
    assign led[3] = drain_timeout | stall_flag | proto_err_any | alloc_err_any | sink_err_any;

endmodule
