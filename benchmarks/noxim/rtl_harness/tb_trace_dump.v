// =============================================================================
// tb_trace_dump.v : cycle-by-cycle congestion & mode trace dumper (Icarus/Verilator)
//
// Instantiates benchmarks/noxim/rtl_harness/hy_wrap.v with HYSTERoC v6 defaults
// and prints one CSV line per cycle inside [WARMUP, TRACE_END]:
//   cycle,raw_max,ewma_max,hyst_dual_mode
//
// Reads u_wrap.global_raw, u_wrap.global_congestion, u_wrap.active_mode, and
// u_wrap.now hierarchically so hy_wrap.v and rtl/ remain untouched.
// Pure Verilog-2001. Simulation only.
// =============================================================================
`timescale 1ns/1ps
`include "hysteroc.vh"

module tb_trace_dump;
    parameter integer RATE      = 3277;   // Uniform rho = 0.20 (round(0.20 * 65536 / 4))
    parameter integer PAT       = 0;      // 0 = Uniform, 2 = Transpose, 3 = Complement
    parameter integer HOT_NODE  = 5;
    parameter integer HOT_PCT   = 64;
    parameter integer WARMUP    = 2000;
    parameter integer TRACE_END = 2600;
    parameter [31:0]  SEED      = 32'h1;

    reg        clk;
    reg        rst_n;
    reg        gen_enable;
    reg [15:0] rate;
    reg [2:0]  pattern;
    reg [3:0]  hot_node;
    reg [7:0]  hot_pct;
    reg [31:0] warmup;
    reg [31:0] measure;

    wire        meas_done;
    wire [31:0] meas_cycles;
    wire [31:0] w_pkts, w_ej_flits, w_inj_flits;
    wire [47:0] w_lat_total_sum, w_lat_net_sum, drain_sum;
    wire [63:0] w_lat_total_sq, w_lat_net_sq;
    wire [15:0] w_lat_total_max, w_lat_net_max;
    wire [31:0] w_switches, w_pp0, w_pp1, w_pp2, w_pp3;
    wire [31:0] w_blocked, w_adapt_cycles, drain_cnt, dropped_sum, stall_max;
    wire        bad_any, proto_err_any, alloc_err_any, drain_timeout, stall_flag;

    integer p_rate, p_pat, p_warmup, p_end;

    hy_wrap #(
        .XY_ONLY       (0),
        .DUAL          (1),
        .USE_EWMA      (1),
        .THIGH         (8'd160),
        .TLOW          (8'd96),
        .THRESH_SINGLE (8'd128),
        .SWITCH_POLICY (1),
        .DET_VARIANT   (2),
        .ADAPT_MARGIN  (2),
        .SEED          (SEED)
    ) u_wrap (
        .clk             (clk),
        .rst_n           (rst_n),
        .gen_enable      (gen_enable),
        .rate            (rate),
        .pattern         (pattern),
        .hot_node        (hot_node),
        .hot_pct         (hot_pct),
        .warmup          (warmup),
        .measure         (measure),
        .meas_done       (meas_done),
        .meas_cycles     (meas_cycles),
        .w_pkts          (w_pkts),
        .w_ej_flits      (w_ej_flits),
        .w_inj_flits     (w_inj_flits),
        .w_lat_total_sum (w_lat_total_sum),
        .w_lat_total_sq  (w_lat_total_sq),
        .w_lat_total_max (w_lat_total_max),
        .w_lat_net_sum   (w_lat_net_sum),
        .w_lat_net_sq    (w_lat_net_sq),
        .w_lat_net_max   (w_lat_net_max),
        .w_switches      (w_switches),
        .w_pp0           (w_pp0),
        .w_pp1           (w_pp1),
        .w_pp2           (w_pp2),
        .w_pp3           (w_pp3),
        .w_blocked       (w_blocked),
        .w_adapt_cycles  (w_adapt_cycles),
        .drain_cnt       (drain_cnt),
        .drain_sum       (drain_sum),
        .dropped_sum     (dropped_sum),
        .bad_any         (bad_any),
        .proto_err_any   (proto_err_any),
        .alloc_err_any   (alloc_err_any),
        .drain_timeout   (drain_timeout),
        .stall_max       (stall_max),
        .stall_flag      (stall_flag)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        p_rate   = RATE;
        p_pat    = PAT;
        p_warmup = WARMUP;
        p_end    = TRACE_END;
        if ($value$plusargs("RATE=%d", p_rate))     ;
        if ($value$plusargs("PAT=%d", p_pat))       ;
        if ($value$plusargs("WARMUP=%d", p_warmup)) ;
        if ($value$plusargs("END=%d", p_end))       ;

        rst_n      = 1'b0;
        gen_enable = 1'b0;
        rate       = p_rate[15:0];
        pattern    = p_pat[2:0];
        hot_node   = HOT_NODE[3:0];
        hot_pct    = HOT_PCT[7:0];
        warmup     = p_warmup[31:0];
        measure    = (p_end - p_warmup + 16);

        repeat (5) @(posedge clk);
        rst_n      <= 1'b1;
        gen_enable <= 1'b1;
        $display("cycle,raw_max,ewma_max,hyst_dual_mode");
    end

    always @(posedge clk) begin
        if (rst_n) begin
            if (u_wrap.now >= p_warmup[31:0] && u_wrap.now <= p_end[31:0]) begin
                $display("%0d,%0d,%0d,%0d",
                         u_wrap.now - p_warmup[31:0],
                         u_wrap.global_raw,
                         u_wrap.global_congestion,
                         u_wrap.active_mode);
            end
            if (u_wrap.now > p_end[31:0]) begin
                $finish;
            end
        end
    end
endmodule
