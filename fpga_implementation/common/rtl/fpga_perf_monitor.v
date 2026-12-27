// =============================================================================
// fpga_perf_monitor.v : FPGA-friendly performance monitor for HYSTERoC
//
// Same measurement semantics as rtl/bench/performance_monitor.v, except:
//   - Removes the 16x combinational 16-bit squaring multipliers (w_lat_*_sq)
//     so there are zero DSP/multiplier bottlenecks on the 100+ MHz FPGA path.
//   - Pipelines the 16-node flit/packet/latency reduction in 2 registered stages
//     (4 groups of 4 -> final sum/max) to keep timing slack positive.
//   - Delays meas_en_d1 by 1 cycle for packet/throughput accumulators and gates
//     meas_done until the pipeline drains, so zero final-cycle packets are lost.
//
// Verilog-2001, synchronous active-low reset.
// =============================================================================
module fpga_perf_monitor #(
    parameter PP0         = 50,
    parameter PP1         = 100,
    parameter PP2         = 200,
    parameter PP3         = 400,
    parameter STALL_LIMIT = 2000
) (
    input  wire         clk,
    input  wire         rst_n,

    input  wire [31:0]  warmup,
    input  wire [31:0]  measure,

    // observed network signals
    input  wire         active_mode,
    input  wire         req_mode,
    input  wire         inject_block_req,
    input  wire [15:0]  inj_xfer,
    input  wire [15:0]  ej_xfer,
    input  wire [15:0]  pkt_done,
    input  wire [255:0] lat_total,
    input  wire [255:0] lat_net,

    // time base and window
    output reg  [31:0]  now,
    output wire         meas_en,
    output reg          meas_done,
    output reg  [31:0]  meas_cycles,

    // switching
    output reg  [31:0]  sw_total,
    output reg  [31:0]  w_switches,
    output reg  [31:0]  w_to_adapt,
    output reg  [31:0]  w_to_xy,
    output reg  [31:0]  w_req_toggles,
    output reg  [31:0]  w_blk_starts,
    output reg  [31:0]  w_pp0,
    output reg  [31:0]  w_pp1,
    output reg  [31:0]  w_pp2,
    output reg  [31:0]  w_pp3,
    output reg  [31:0]  w_dwell_cnt,
    output reg  [47:0]  w_dwell_sum,
    output reg  [31:0]  w_dwell_min,
    output reg  [31:0]  w_dwell_max,
    output reg  [31:0]  w_adapt_cycles,

    // transition cost
    output reg  [31:0]  w_blocked,
    output reg  [31:0]  drain_cnt,
    output reg  [47:0]  drain_sum,
    output reg  [31:0]  drain_min,
    output reg  [31:0]  drain_max,
    output reg  [31:0]  blk_len_now,

    // packets / throughput (no squaring)
    output reg  [31:0]  w_pkts,
    output reg  [47:0]  w_lat_total_sum,
    output reg  [15:0]  w_lat_total_max,
    output reg  [47:0]  w_lat_net_sum,
    output reg  [15:0]  w_lat_net_max,
    output reg  [31:0]  w_inj_flits,
    output reg  [31:0]  w_ej_flits,
    output reg  [31:0]  pkts_total,
    output reg  [31:0]  inj_flits_total,
    output reg  [31:0]  ej_flits_total,
    output wire [31:0]  inflight,

    // watchdog
    output reg  [31:0]  stall_cnt,
    output reg  [31:0]  stall_max,
    output reg          stall_flag
);

    // ------------------------------------------------------------------
    // Window control
    // ------------------------------------------------------------------
    assign meas_en = (now >= warmup) && (meas_cycles < measure);
    reg meas_en_d1;
    reg meas_last_d1;

    // ------------------------------------------------------------------
    // Stage 1: 4 groups of 4 nodes (registered partial sums/maxes)
    // ------------------------------------------------------------------
    reg [2:0]  g_inj   [0:3];
    reg [2:0]  g_ej    [0:3];
    reg [2:0]  g_pk    [0:3];
    reg [17:0] g_stot  [0:3];
    reg [17:0] g_snet  [0:3];
    reg [15:0] g_mtot  [0:3];
    reg [15:0] g_mnet  [0:3];

    integer g, k, idx;
    reg [2:0]  v_inj, v_ej, v_pk;
    reg [17:0] v_stot, v_snet;
    reg [15:0] v_mtot, v_mnet;
    reg [15:0] lt, ln;

    always @(posedge clk) begin
        if (!rst_n) begin
            meas_en_d1   <= 1'b0;
            meas_last_d1 <= 1'b0;
            for (g = 0; g < 4; g = g + 1) begin
                g_inj[g]  <= 3'd0;
                g_ej[g]   <= 3'd0;
                g_pk[g]   <= 3'd0;
                g_stot[g] <= 18'd0;
                g_snet[g] <= 18'd0;
                g_mtot[g] <= 16'd0;
                g_mnet[g] <= 16'd0;
            end
        end else begin
            meas_en_d1   <= meas_en;
            meas_last_d1 <= meas_en && ((meas_cycles + 32'd1) >= measure);
            for (g = 0; g < 4; g = g + 1) begin
                v_inj  = 3'd0;
                v_ej   = 3'd0;
                v_pk   = 3'd0;
                v_stot = 18'd0;
                v_snet = 18'd0;
                v_mtot = 16'd0;
                v_mnet = 16'd0;
                for (k = 0; k < 4; k = k + 1) begin
                    idx = 4*g + k;
                    lt  = lat_total[16*idx +: 16];
                    ln  = lat_net[16*idx +: 16];
                    if (inj_xfer[idx]) v_inj = v_inj + 3'd1;
                    if (ej_xfer[idx])  v_ej  = v_ej  + 3'd1;
                    if (pkt_done[idx]) begin
                        v_pk   = v_pk + 3'd1;
                        v_stot = v_stot + {2'd0, lt};
                        v_snet = v_snet + {2'd0, ln};
                        if (lt > v_mtot) v_mtot = lt;
                        if (ln > v_mnet) v_mnet = ln;
                    end
                end
                g_inj[g]  <= v_inj;
                g_ej[g]   <= v_ej;
                g_pk[g]   <= v_pk;
                g_stot[g] <= v_stot;
                g_snet[g] <= v_snet;
                g_mtot[g] <= v_mtot;
                g_mnet[g] <= v_mnet;
            end
        end
    end

    // Stage 2 combinational combine across the 4 groups
    wire [4:0]  c_inj = {2'd0, g_inj[0]} + {2'd0, g_inj[1]} + {2'd0, g_inj[2]} + {2'd0, g_inj[3]};
    wire [4:0]  c_ej  = {2'd0, g_ej[0]}  + {2'd0, g_ej[1]}  + {2'd0, g_ej[2]}  + {2'd0, g_ej[3]};
    wire [4:0]  c_pk  = {2'd0, g_pk[0]}  + {2'd0, g_pk[1]}  + {2'd0, g_pk[2]}  + {2'd0, g_pk[3]};
    wire [19:0] s_tot = {2'd0, g_stot[0]} + {2'd0, g_stot[1]} + {2'd0, g_stot[2]} + {2'd0, g_stot[3]};
    wire [19:0] s_net = {2'd0, g_snet[0]} + {2'd0, g_snet[1]} + {2'd0, g_snet[2]} + {2'd0, g_snet[3]};

    wire [15:0] mt01 = (g_mtot[0] > g_mtot[1]) ? g_mtot[0] : g_mtot[1];
    wire [15:0] mt23 = (g_mtot[2] > g_mtot[3]) ? g_mtot[2] : g_mtot[3];
    wire [15:0] m_tot = (mt01 > mt23) ? mt01 : mt23;

    wire [15:0] mn01 = (g_mnet[0] > g_mnet[1]) ? g_mnet[0] : g_mnet[1];
    wire [15:0] mn23 = (g_mnet[2] > g_mnet[3]) ? g_mnet[2] : g_mnet[3];
    wire [15:0] m_net = (mn01 > mn23) ? mn01 : mn23;

    assign inflight = inj_flits_total - ej_flits_total;

    // ------------------------------------------------------------------
    // Switching, drain, and accumulation
    // ------------------------------------------------------------------
    reg        mode_prev, req_prev, blk_prev;
    reg        last_sw_valid;
    reg [31:0] last_sw_time;
    reg        blk_in_window;

    wire sw_now        = (active_mode != mode_prev);
    wire blk_rise      = inject_block_req & ~blk_prev;
    wire blk_fall      = ~inject_block_req & blk_prev;
    wire [31:0] gap    = now - last_sw_time;
    wire [31:0] len_final = blk_len_now;

    always @(posedge clk) begin
        if (!rst_n) begin
            now <= 32'd0; meas_done <= 1'b0; meas_cycles <= 32'd0;
            sw_total <= 32'd0; w_switches <= 32'd0; w_to_adapt <= 32'd0; w_to_xy <= 32'd0;
            w_req_toggles <= 32'd0; w_blk_starts <= 32'd0;
            w_pp0 <= 32'd0; w_pp1 <= 32'd0; w_pp2 <= 32'd0; w_pp3 <= 32'd0;
            w_dwell_cnt <= 32'd0; w_dwell_sum <= 48'd0;
            w_dwell_min <= 32'hFFFFFFFF; w_dwell_max <= 32'd0; w_adapt_cycles <= 32'd0;
            w_blocked <= 32'd0; drain_cnt <= 32'd0; drain_sum <= 48'd0;
            drain_min <= 32'hFFFFFFFF; drain_max <= 32'd0; blk_len_now <= 32'd0;
            w_pkts <= 32'd0; w_lat_total_sum <= 48'd0; w_lat_total_max <= 16'd0;
            w_lat_net_sum <= 48'd0; w_lat_net_max <= 16'd0;
            w_inj_flits <= 32'd0; w_ej_flits <= 32'd0;
            pkts_total <= 32'd0; inj_flits_total <= 32'd0; ej_flits_total <= 32'd0;
            stall_cnt <= 32'd0; stall_max <= 32'd0; stall_flag <= 1'b0;
            mode_prev <= 1'b0; req_prev <= 1'b0; blk_prev <= 1'b0;
            last_sw_valid <= 1'b0; last_sw_time <= 32'd0; blk_in_window <= 1'b0;
        end else begin
            now       <= now + 32'd1;
            mode_prev <= active_mode;
            req_prev  <= req_mode;
            blk_prev  <= inject_block_req;

            // ---- window bookkeeping ----
            if (meas_en) meas_cycles <= meas_cycles + 32'd1;
            if (meas_last_d1) meas_done <= 1'b1;

            // ---- whole-run totals (stage 2) ----
            inj_flits_total <= inj_flits_total + {27'd0, c_inj};
            ej_flits_total  <= ej_flits_total  + {27'd0, c_ej};
            pkts_total      <= pkts_total      + {27'd0, c_pk};
            if (sw_now) sw_total <= sw_total + 32'd1;

            // ---- progress watchdog (stage 2) ----
            if (inflight != 32'd0 && c_ej == 5'd0) begin
                stall_cnt <= stall_cnt + 32'd1;
                if (stall_cnt + 32'd1 > stall_max) stall_max <= stall_cnt + 32'd1;
                if (stall_cnt + 32'd1 >= STALL_LIMIT) stall_flag <= 1'b1;
            end else begin
                stall_cnt <= 32'd0;
            end

            // ---- completed switches, dwell, ping-pong (stage 1 timing) ----
            if (sw_now) begin
                if (meas_en) begin
                    w_switches <= w_switches + 32'd1;
                    if (active_mode) w_to_adapt <= w_to_adapt + 32'd1;
                    else             w_to_xy    <= w_to_xy + 32'd1;
                    if (last_sw_valid) begin
                        w_dwell_cnt <= w_dwell_cnt + 32'd1;
                        w_dwell_sum <= w_dwell_sum + {16'd0, gap};
                        if (gap < w_dwell_min) w_dwell_min <= gap;
                        if (gap > w_dwell_max) w_dwell_max <= gap;
                        if (gap <= PP0) w_pp0 <= w_pp0 + 32'd1;
                        if (gap <= PP1) w_pp1 <= w_pp1 + 32'd1;
                        if (gap <= PP2) w_pp2 <= w_pp2 + 32'd1;
                        if (gap <= PP3) w_pp3 <= w_pp3 + 32'd1;
                    end
                    last_sw_valid <= 1'b1;
                end else begin
                    last_sw_valid <= 1'b0;
                end
                last_sw_time <= now;
            end

            if (meas_en) begin
                if (req_mode != req_prev) w_req_toggles  <= w_req_toggles + 32'd1;
                if (blk_rise)             w_blk_starts   <= w_blk_starts + 32'd1;
                if (inject_block_req)     w_blocked      <= w_blocked + 32'd1;
                if (active_mode)          w_adapt_cycles <= w_adapt_cycles + 32'd1;
            end

            // ---- pipelined packet / throughput stats (stage 2) ----
            if (meas_en_d1) begin
                w_inj_flits <= w_inj_flits + {27'd0, c_inj};
                w_ej_flits  <= w_ej_flits  + {27'd0, c_ej};
                if (c_pk != 5'd0) begin
                    w_pkts          <= w_pkts + {27'd0, c_pk};
                    w_lat_total_sum <= w_lat_total_sum + {28'd0, s_tot};
                    w_lat_net_sum   <= w_lat_net_sum   + {28'd0, s_net};
                    if (m_tot > w_lat_total_max) w_lat_total_max <= m_tot;
                    if (m_net > w_lat_net_max)   w_lat_net_max   <= m_net;
                end
            end

            // ---- blocked periods ----
            if (inject_block_req) begin
                blk_len_now <= blk_len_now + 32'd1;
                if (blk_rise) blk_in_window <= meas_en;
            end
            if (blk_fall) begin
                if (blk_in_window) begin
                    drain_cnt <= drain_cnt + 32'd1;
                    drain_sum <= drain_sum + {16'd0, len_final};
                    if (len_final < drain_min) drain_min <= len_final;
                    if (len_final > drain_max) drain_max <= len_final;
                end
                blk_len_now <= 32'd0;
            end
        end
    end

endmodule
