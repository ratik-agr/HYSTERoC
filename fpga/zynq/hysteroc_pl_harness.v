// =============================================================================
// hysteroc_pl_harness.v : Synthesizable PL traffic harness around noc_top
//
// Replaces simulation-only rtl/bench/ modules with lightweight LFSR-based
// 4-flit wormhole packet generators and packet sinks for Zynq SoC bring-up.
// Verilog-2001.
// =============================================================================
`include "hysteroc.vh"

module hysteroc_pl_harness (
    input  wire        clk,
    input  wire        rst_n,

    // Control inputs (from AXI4-Lite registers)
    input  wire        ctrl_enable,
    input  wire        ctrl_soft_rst_n,
    input  wire [3:0]  ctrl_rate,
    input  wire        ctrl_hotspot,

    // Telemetry outputs (to AXI4-Lite registers)
    output wire [31:0] status_word,
    output wire [31:0] cycle_cnt,
    output wire [31:0] transitions,
    output wire [31:0] tot_blocked,
    output wire [31:0] tot_drain,
    output reg  [31:0] pkt_rx_cnt,
    output wire [15:0] router_empty,

    // Board status LEDs
    output wire [3:0]  led
);

    wire noc_rst_n = rst_n & ctrl_soft_rst_n;

    wire [255:0] inj_data;
    wire [31:0]  inj_type;
    wire [15:0]  inj_valid;
    wire [15:0]  inj_ready;

    wire [255:0] ej_data;
    wire [31:0]  ej_type;
    wire [15:0]  ej_valid;
    wire [15:0]  ej_ready;

    wire         inject_block_req;
    wire [15:0]  inject_block_ack;
    wire [15:0]  src_empty;

    wire         active_mode;
    wire         req_mode;
    wire [7:0]   global_congestion;
    wire [7:0]   global_raw;
    wire         transition_busy;
    wire         drain_timeout;
    wire         network_drained;
    wire [2:0]   ctrl_state;
    wire [239:0] fifo_occ_all;
    wire [127:0] ewma_all;
    wire         proto_err_any;
    wire         alloc_err_any;

    wire [31:0]  tr_blocked_unused;
    wire [31:0]  tr_ackwait_unused;
    wire [31:0]  tr_drain_unused;
    wire [31:0]  tot_ackwait_unused;
    wire [31:0]  t_block_unused;
    wire [31:0]  t_ack_unused;
    wire [31:0]  t_drained_unused;
    wire [31:0]  t_switch_unused;
    wire [31:0]  t_resume_unused;

    // Synthesizable LFSR packet sources and eager sinks (one per node)
    genvar n;
    generate
        for (n = 0; n < 16; n = n + 1) begin : g_node
            localparam [1:0] SRC_X = n[1:0];
            localparam [1:0] SRC_Y = n[3:2];

            reg [15:0] lfsr;
            reg [1:0]  flit_cnt;
            reg [7:0]  pid_cnt;
            reg [1:0]  dst_x_r;
            reg [1:0]  dst_y_r;
            reg        pkt_active;

            wire [1:0] cand_x = ctrl_hotspot ? 2'd2 : lfsr[1:0];
            wire [1:0] cand_y = ctrl_hotspot ? 2'd2 : lfsr[3:2];
            wire       same_node = (cand_x == SRC_X) && (cand_y == SRC_Y);
            wire [1:0] next_dst_x = same_node ? (cand_x ^ 2'b01) : cand_x;
            wire [1:0] next_dst_y = cand_y;

            wire start_pkt = !pkt_active && ctrl_enable && !inject_block_req && (lfsr[7:4] <= ctrl_rate);

            always @(posedge clk) begin
                if (!noc_rst_n) begin
                    lfsr       <= 16'hACE1 ^ (n * 16'h1357);
                    flit_cnt   <= 2'd0;
                    pid_cnt    <= 8'd0;
                    dst_x_r    <= 2'd0;
                    dst_y_r    <= 2'd0;
                    pkt_active <= 1'b0;
                end else begin
                    lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};

                    if (!pkt_active) begin
                        if (start_pkt) begin
                            pkt_active <= 1'b1;
                            flit_cnt   <= 2'd0;
                            dst_x_r    <= next_dst_x;
                            dst_y_r    <= next_dst_y;
                        end
                    end else if (inj_ready[n]) begin
                        if (flit_cnt == 2'd3) begin
                            pkt_active <= 1'b0;
                            flit_cnt   <= 2'd0;
                            pid_cnt    <= pid_cnt + 8'd1;
                        end else begin
                            flit_cnt <= flit_cnt + 2'd1;
                        end
                    end
                end
            end

            assign inj_valid[n] = pkt_active;
            assign inj_type[2*n +: 2] = (flit_cnt == 2'd0) ? `HY_FT_HEADER :
                                        (flit_cnt == 2'd3) ? `HY_FT_TAIL   : `HY_FT_BODY;
            assign inj_data[16*n +: 16] = (flit_cnt == 2'd0) ?
                                          {dst_x_r, dst_y_r, SRC_X, SRC_Y, pid_cnt} :
                                          {12'hA50, n[3:0]};

            assign inject_block_ack[n] = inject_block_req & ~pkt_active;
            assign src_empty[n]        = ~pkt_active;
            assign ej_ready[n]         = 1'b1;
        end
    endgenerate

    // Count total ejected tail flits (packets delivered)
    reg [4:0] tail_cnt;
    integer k;
    always @(*) begin
        tail_cnt = 5'd0;
        for (k = 0; k < 16; k = k + 1) begin
            if (ej_valid[k] && ej_ready[k] && (ej_type[2*k +: 2] == `HY_FT_TAIL))
                tail_cnt = tail_cnt + 5'd1;
        end
    end

    always @(posedge clk) begin
        if (!noc_rst_n)
            pkt_rx_cnt <= 32'd0;
        else
            pkt_rx_cnt <= pkt_rx_cnt + {27'd0, tail_cnt};
    end

    noc_top #(
        .SWITCH_POLICY (0),
        .ENABLE_STATS  (1)
    ) u_noc (
        .clk               (clk),
        .rst_n             (noc_rst_n),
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
        .tr_blocked        (tr_blocked_unused),
        .tr_ackwait        (tr_ackwait_unused),
        .tr_drain          (tr_drain_unused),
        .tot_blocked       (tot_blocked),
        .tot_ackwait       (tot_ackwait_unused),
        .tot_drain         (tot_drain),
        .transitions       (transitions),
        .t_block           (t_block_unused),
        .t_ack             (t_ack_unused),
        .t_drained         (t_drained_unused),
        .t_switch          (t_switch_unused),
        .t_resume          (t_resume_unused)
    );

    assign status_word = {
        6'd0,
        alloc_err_any,
        proto_err_any,
        drain_timeout,
        network_drained,
        transition_busy,
        req_mode,
        active_mode,
        ctrl_state,
        global_raw,
        global_congestion
    };

    assign led = {
        proto_err_any | alloc_err_any,
        transition_busy,
        active_mode,
        ctrl_enable
    };

endmodule
