// =============================================================================
// hysteroc_bist_uart.v : Standalone PL BIST + UART telemetry wrapper for
//                        Arty A7 / Nexys A7 boards (Verilog-2001)
//
// Switches sw[3:0]:
//   sw[1:0] : traffic pattern (00=uniform, 01=transpose, 10=complement, 11=hotspot)
//   sw[3:2] : offered load    (00=0.20, 01=0.30, 10=0.45, 11=0.60 flits/node/cyc)
//
// Button btn_run (active-high, debounced):
//   Starts a fresh measurement run automatically after reset, and again on
//   each rising press of btn_run.
//
// UART output line (115200 8N1):
//   HY6 P=<p> L=<l> PKT=<w_pkts> EJ=<w_ej_flits> LT=<lat_tot_sum[31:0]>
//       LN=<lat_net_sum[31:0]> SW=<w_switches> PP=<w_pp0> BK=<w_blocked>
//       DR=<dropped_total> E=<err>\r\n
// =============================================================================
`include "hysteroc.vh"

module hysteroc_bist_uart #(
    parameter       CLK_HZ           = 80000000,
    parameter       BAUD_HZ          = 115200,
    parameter [31:0] WARMUP_CYCLES   = 32'd2000,
    parameter [31:0] MEASURE_CYCLES  = 32'd40000,
    parameter       DEBOUNCE_CYCLES  = 1600000, // ~20 ms at 80 MHz

    parameter       XY_ONLY          = 0,
    parameter       DUAL             = 1,
    parameter       USE_EWMA         = 1,
    parameter [7:0] THIGH            = `HY_THIGH_DEFAULT,
    parameter [7:0] TLOW             = `HY_TLOW_DEFAULT,
    parameter [7:0] THRESH_SINGLE    = `HY_BASE_THRESH,
    parameter       SAMPLE_PERIOD    = `HY_SAMPLE_PERIOD_DEFAULT,
    parameter       WATCHDOG_LIMIT_CYCLES   = `HY_WATCHDOG_LIMIT_DEFAULT,
    parameter       POST_RESUME_MASK_CYCLES = `HY_POST_RESUME_MASK_DEFAULT,
    parameter       ENABLE_STATS     = 0,
    parameter       DRAIN_CONFIRM    = 2,
    parameter       ADAPT_MARGIN     = 2,
    parameter       DET_VARIANT      = 2,
    parameter       SWITCH_POLICY    = 1
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [3:0] sw,
    input  wire       btn_run,
    output wire       uart_tx_out,
    output wire [3:0] led
);

    // ------------------------------------------------------------------
    // Synchronize inputs & debounce btn_run
    // ------------------------------------------------------------------
    reg [3:0] sw_sync1, sw_sync2;
    reg       btn_sync1, btn_sync2, btn_stable, btn_prev;
    reg [23:0] db_cnt;

    always @(posedge clk) begin
        if (!rst_n) begin
            sw_sync1   <= 4'd0;
            sw_sync2   <= 4'd0;
            btn_sync1  <= 1'b0;
            btn_sync2  <= 1'b0;
            btn_stable <= 1'b0;
            btn_prev   <= 1'b0;
            db_cnt     <= 24'd0;
        end else begin
            sw_sync1  <= sw;
            sw_sync2  <= sw_sync1;
            btn_sync1 <= btn_run;
            btn_sync2 <= btn_sync1;
            btn_prev  <= btn_stable;
            if (btn_sync2 == btn_stable) begin
                db_cnt <= 24'd0;
            end else if (db_cnt >= (DEBOUNCE_CYCLES - 1)) begin
                btn_stable <= btn_sync2;
                db_cnt     <= 24'd0;
            end else begin
                db_cnt <= db_cnt + 24'd1;
            end
        end
    end

    wire btn_rise = btn_stable & ~btn_prev;

    // ------------------------------------------------------------------
    // Control FSM
    // ------------------------------------------------------------------
    localparam [1:0] ST_RESET = 2'd0,
                     ST_RUN   = 2'd1,
                     ST_PRINT = 2'd2,
                     ST_IDLE  = 2'd3;

    reg [1:0]  state;
    reg [3:0]  rst_cnt;
    reg        dut_rst_n;
    reg        gen_enable;
    reg [1:0]  latched_pat;
    reg [1:0]  latched_load;
    reg [6:0]  char_idx;
    reg        tx_start;
    reg [7:0]  tx_data;

    // Pattern and rate lookup
    reg [2:0]  cfg_pattern;
    reg [15:0] cfg_rate;
    always @(*) begin
        case (latched_pat)
            2'd0: cfg_pattern = 3'd0; // uniform
            2'd1: cfg_pattern = 3'd2; // transpose
            2'd2: cfg_pattern = 3'd3; // complement
            default: cfg_pattern = 3'd1; // hotspot
        endcase
        case (latched_load)
            2'd0: cfg_rate = 16'd3277; // 0.20
            2'd1: cfg_rate = 16'd4915; // 0.30
            2'd2: cfg_rate = 16'd7373; // 0.45
            default: cfg_rate = 16'd9830; // 0.60
        endcase
    end

    // ------------------------------------------------------------------
    // DUT + 16 Sources + 16 Sinks + Monitor
    // ------------------------------------------------------------------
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
        .rst_n             (dut_rst_n),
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
                .rst_n            (dut_rst_n),
                .now              (now),
                .gen_enable       (gen_enable),
                .rate             (cfg_rate),
                .pattern          (cfg_pattern),
                .hot_node         (4'd0),
                .hot_pct          (8'd64),
                .max_packets      (32'd0),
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
                .rst_n         (dut_rst_n),
                .now           (now),
                .ready_thresh  (8'hFF),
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

    reg [31:0] dropped_total;
    integer dn;
    reg [31:0] d_sum;
    always @(*) begin
        d_sum = 32'd0;
        for (dn = 0; dn < 16; dn = dn + 1)
            d_sum = d_sum + gen_dropped[32*dn +: 32];
    end
    always @(posedge clk) begin
        if (!dut_rst_n) dropped_total <= 32'd0;
        else            dropped_total <= d_sum;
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
        .rst_n           (dut_rst_n),
        .warmup          (WARMUP_CYCLES),
        .measure         (MEASURE_CYCLES),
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

    wire any_err = drain_timeout | stall_flag | proto_err_any | alloc_err_any | sink_err_any;

    // ------------------------------------------------------------------
    // UART Transmitter & Telemetry Formatter (107 chars total)
    // ------------------------------------------------------------------
    wire tx_busy;
    uart_tx #(
        .CLK_HZ  (CLK_HZ),
        .BAUD_HZ (BAUD_HZ)
    ) u_uart (
        .clk      (clk),
        .rst_n    (rst_n),
        .tx_start (tx_start),
        .tx_data  (tx_data),
        .tx_busy  (tx_busy),
        .tx_out   (uart_tx_out)
    );

    function [7:0] hex_char;
        input [3:0] n;
        begin
            hex_char = (n < 4'd10) ? (8'd48 + {4'd0, n}) : (8'd65 + {4'd0, n - 4'd10});
        end
    endfunction

    reg [31:0] snap_pkts, snap_ej, snap_lt, snap_ln, snap_sw, snap_pp, snap_bk, snap_dr;
    reg        snap_err;

    function [7:0] msg_byte;
        input [6:0] idx;
        begin
            case (idx)
                7'd0:   msg_byte = "H";
                7'd1:   msg_byte = "Y";
                7'd2:   msg_byte = "6";
                7'd3:   msg_byte = " ";
                7'd4:   msg_byte = "P";
                7'd5:   msg_byte = "=";
                7'd6:   msg_byte = hex_char({1'b0, cfg_pattern});
                7'd7:   msg_byte = " ";
                7'd8:   msg_byte = "L";
                7'd9:   msg_byte = "=";
                7'd10:  msg_byte = hex_char({2'b00, latched_load});
                7'd11:  msg_byte = " ";
                7'd12:  msg_byte = "P";
                7'd13:  msg_byte = "K";
                7'd14:  msg_byte = "T";
                7'd15:  msg_byte = "=";
                7'd16:  msg_byte = hex_char(snap_pkts[31:28]);
                7'd17:  msg_byte = hex_char(snap_pkts[27:24]);
                7'd18:  msg_byte = hex_char(snap_pkts[23:20]);
                7'd19:  msg_byte = hex_char(snap_pkts[19:16]);
                7'd20:  msg_byte = hex_char(snap_pkts[15:12]);
                7'd21:  msg_byte = hex_char(snap_pkts[11:8]);
                7'd22:  msg_byte = hex_char(snap_pkts[7:4]);
                7'd23:  msg_byte = hex_char(snap_pkts[3:0]);
                7'd24:  msg_byte = " ";
                7'd25:  msg_byte = "E";
                7'd26:  msg_byte = "J";
                7'd27:  msg_byte = "=";
                7'd28:  msg_byte = hex_char(snap_ej[31:28]);
                7'd29:  msg_byte = hex_char(snap_ej[27:24]);
                7'd30:  msg_byte = hex_char(snap_ej[23:20]);
                7'd31:  msg_byte = hex_char(snap_ej[19:16]);
                7'd32:  msg_byte = hex_char(snap_ej[15:12]);
                7'd33:  msg_byte = hex_char(snap_ej[11:8]);
                7'd34:  msg_byte = hex_char(snap_ej[7:4]);
                7'd35:  msg_byte = hex_char(snap_ej[3:0]);
                7'd36:  msg_byte = " ";
                7'd37:  msg_byte = "L";
                7'd38:  msg_byte = "T";
                7'd39:  msg_byte = "=";
                7'd40:  msg_byte = hex_char(snap_lt[31:28]);
                7'd41:  msg_byte = hex_char(snap_lt[27:24]);
                7'd42:  msg_byte = hex_char(snap_lt[23:20]);
                7'd43:  msg_byte = hex_char(snap_lt[19:16]);
                7'd44:  msg_byte = hex_char(snap_lt[15:12]);
                7'd45:  msg_byte = hex_char(snap_lt[11:8]);
                7'd46:  msg_byte = hex_char(snap_lt[7:4]);
                7'd47:  msg_byte = hex_char(snap_lt[3:0]);
                7'd48:  msg_byte = " ";
                7'd49:  msg_byte = "L";
                7'd50:  msg_byte = "N";
                7'd51:  msg_byte = "=";
                7'd52:  msg_byte = hex_char(snap_ln[31:28]);
                7'd53:  msg_byte = hex_char(snap_ln[27:24]);
                7'd54:  msg_byte = hex_char(snap_ln[23:20]);
                7'd55:  msg_byte = hex_char(snap_ln[19:16]);
                7'd56:  msg_byte = hex_char(snap_ln[15:12]);
                7'd57:  msg_byte = hex_char(snap_ln[11:8]);
                7'd58:  msg_byte = hex_char(snap_ln[7:4]);
                7'd59:  msg_byte = hex_char(snap_ln[3:0]);
                7'd60:  msg_byte = " ";
                7'd61:  msg_byte = "S";
                7'd62:  msg_byte = "W";
                7'd63:  msg_byte = "=";
                7'd64:  msg_byte = hex_char(snap_sw[31:28]);
                7'd65:  msg_byte = hex_char(snap_sw[27:24]);
                7'd66:  msg_byte = hex_char(snap_sw[23:20]);
                7'd67:  msg_byte = hex_char(snap_sw[19:16]);
                7'd68:  msg_byte = hex_char(snap_sw[15:12]);
                7'd69:  msg_byte = hex_char(snap_sw[11:8]);
                7'd70:  msg_byte = hex_char(snap_sw[7:4]);
                7'd71:  msg_byte = hex_char(snap_sw[3:0]);
                7'd72:  msg_byte = " ";
                7'd73:  msg_byte = "P";
                7'd74:  msg_byte = "P";
                7'd75:  msg_byte = "=";
                7'd76:  msg_byte = hex_char(snap_pp[31:28]);
                7'd77:  msg_byte = hex_char(snap_pp[27:24]);
                7'd78:  msg_byte = hex_char(snap_pp[23:20]);
                7'd79:  msg_byte = hex_char(snap_pp[19:16]);
                7'd80:  msg_byte = hex_char(snap_pp[15:12]);
                7'd81:  msg_byte = hex_char(snap_pp[11:8]);
                7'd82:  msg_byte = hex_char(snap_pp[7:4]);
                7'd83:  msg_byte = hex_char(snap_pp[3:0]);
                7'd84:  msg_byte = " ";
                7'd85:  msg_byte = "B";
                7'd86:  msg_byte = "K";
                7'd87:  msg_byte = "=";
                7'd88:  msg_byte = hex_char(snap_bk[31:28]);
                7'd89:  msg_byte = hex_char(snap_bk[27:24]);
                7'd90:  msg_byte = hex_char(snap_bk[23:20]);
                7'd91:  msg_byte = hex_char(snap_bk[19:16]);
                7'd92:  msg_byte = hex_char(snap_bk[15:12]);
                7'd93:  msg_byte = hex_char(snap_bk[11:8]);
                7'd94:  msg_byte = hex_char(snap_bk[7:4]);
                7'd95:  msg_byte = hex_char(snap_bk[3:0]);
                7'd96:  msg_byte = " ";
                7'd97:  msg_byte = "D";
                7'd98:  msg_byte = "R";
                7'd99:  msg_byte = "=";
                7'd100: msg_byte = hex_char(snap_dr[31:28]);
                7'd101: msg_byte = hex_char(snap_dr[27:24]);
                7'd102: msg_byte = hex_char(snap_dr[23:20]);
                7'd103: msg_byte = hex_char(snap_dr[19:16]);
                7'd104: msg_byte = hex_char(snap_dr[15:12]);
                7'd105: msg_byte = hex_char(snap_dr[11:8]);
                7'd106: msg_byte = hex_char(snap_dr[7:4]);
                7'd107: msg_byte = hex_char(snap_dr[3:0]);
                7'd108: msg_byte = " ";
                7'd109: msg_byte = "E";
                7'd110: msg_byte = "=";
                7'd111: msg_byte = snap_err ? "1" : "0";
                7'd112: msg_byte = 8'd13; // \r
                7'd113: msg_byte = 8'd10; // \n
                default: msg_byte = 8'd0;
            endcase
        end
    endfunction

    localparam [6:0] MSG_LEN = 7'd114;

    always @(posedge clk) begin
        if (!rst_n) begin
            state        <= ST_RESET;
            rst_cnt      <= 4'd0;
            dut_rst_n    <= 1'b0;
            gen_enable   <= 1'b0;
            latched_pat  <= 2'd0;
            latched_load <= 2'd0;
            char_idx     <= 7'd0;
            tx_start     <= 1'b0;
            tx_data      <= 8'd0;
            snap_pkts    <= 32'd0;
            snap_ej      <= 32'd0;
            snap_lt      <= 32'd0;
            snap_ln      <= 32'd0;
            snap_sw      <= 32'd0;
            snap_pp      <= 32'd0;
            snap_bk      <= 32'd0;
            snap_dr      <= 32'd0;
            snap_err     <= 1'b0;
        end else begin
            tx_start <= 1'b0;
            case (state)
                ST_RESET: begin
                    dut_rst_n    <= 1'b0;
                    gen_enable   <= 1'b0;
                    latched_pat  <= sw_sync2[1:0];
                    latched_load <= sw_sync2[3:2];
                    if (rst_cnt == 4'd15) begin
                        dut_rst_n <= 1'b1;
                        state     <= ST_RUN;
                    end else begin
                        rst_cnt <= rst_cnt + 4'd1;
                    end
                end
                ST_RUN: begin
                    dut_rst_n  <= 1'b1;
                    gen_enable <= 1'b1;
                    if (meas_done) begin
                        gen_enable <= 1'b0;
                        snap_pkts  <= w_pkts;
                        snap_ej    <= w_ej_flits;
                        snap_lt    <= w_lat_total_sum[31:0];
                        snap_ln    <= w_lat_net_sum[31:0];
                        snap_sw    <= w_switches;
                        snap_pp    <= w_pp0;
                        snap_bk    <= w_blocked;
                        snap_dr    <= dropped_total;
                        snap_err   <= any_err;
                        char_idx   <= 7'd0;
                        state      <= ST_PRINT;
                    end
                end
                ST_PRINT: begin
                    if (!tx_busy && !tx_start) begin
                        if (char_idx < MSG_LEN) begin
                            tx_data  <= msg_byte(char_idx);
                            tx_start <= 1'b1;
                            char_idx <= char_idx + 7'd1;
                        end else begin
                            state <= ST_IDLE;
                        end
                    end
                end
                default: begin // ST_IDLE
                    if (btn_rise) begin
                        rst_cnt <= 4'd0;
                        state   <= ST_RESET;
                    end
                end
            endcase
        end
    end

    assign led[0] = active_mode;
    assign led[1] = meas_done;
    assign led[2] = meas_en;
    assign led[3] = any_err;

endmodule
